import CryptoKit
import Foundation

/// Core non-destructive Vinyasa organizer engine.
///
/// Runs off the main actor, recursively discovers files and preserved folders, extracts EXIF/video/filesystem
/// dates, builds dated folder hierarchies, applies conflict resolution policies, and produces a detailed report.
public actor OrganizerEngine {
    private let dateExtractor: FileDateExtractor
    private let pathFormatter: DatePathFormatter

    private enum WorkItem: Sendable {
        case file(URL)
        case preservedFolder(URL)

        var url: URL {
            switch self {
            case .file(let url), .preservedFolder(let url):
                url
            }
        }

        var isDirectory: Bool {
            switch self {
            case .file: false
            case .preservedFolder: true
            }
        }
    }

    public init(
        dateExtractor: FileDateExtractor = FileDateExtractor(),
        pathFormatter: DatePathFormatter = DatePathFormatter()
    ) {
        self.dateExtractor = dateExtractor
        self.pathFormatter = pathFormatter
    }

    /// Copies eligible items from `sources` into dated subfolders under `destinationRoot`.
    public func organize(
        sources: [URL],
        destinationRoot: URL,
        options: OrganizerOptions = OrganizerOptions(),
        onProgress: (@Sendable (CopyProgress) -> Void)? = nil
    ) async -> CopyReport {
        let startedAt = Date()
        let fileManager = FileManager.default
        let standardizedDestination = destinationRoot.standardizedFileURL

        var copied: [CopiedItem] = []
        var skipped: [SkippedItem] = []
        var errors: [ErrorItem] = []
        var wasCancelled = false

        // Validate destination root exists and is a directory (or create it).
        var isDestDir: ObjCBool = false
        if fileManager.fileExists(atPath: standardizedDestination.path, isDirectory: &isDestDir) {
            if !isDestDir.boolValue {
                errors.append(
                    ErrorItem(
                        sourceURL: standardizedDestination,
                        destinationURL: standardizedDestination,
                        reason: .ioError("Destination path exists and is not a folder.")
                    )
                )
                return CopyReport(
                    destinationRootURL: standardizedDestination,
                    copied: copied,
                    skipped: skipped,
                    errors: errors,
                    startedAt: startedAt,
                    finishedAt: Date(),
                    wasCancelled: false
                )
            }
        } else {
            do {
                try fileManager.createDirectory(at: standardizedDestination, withIntermediateDirectories: true)
            } catch {
                errors.append(
                    ErrorItem(
                        sourceURL: standardizedDestination,
                        destinationURL: standardizedDestination,
                        reason: .ioError(error.localizedDescription)
                    )
                )
                return CopyReport(
                    destinationRootURL: standardizedDestination,
                    copied: copied,
                    skipped: skipped,
                    errors: errors,
                    startedAt: startedAt,
                    finishedAt: Date(),
                    wasCancelled: false
                )
            }
        }

        // Compile filter patterns once for the entire run.
        let filePatternSet = PatternSet(patterns: options.filterRules.filePatterns)
        let folderPatternSet = PatternSet(patterns: options.filterRules.folderPatterns)

        for invalid in filePatternSet.invalidPatterns + folderPatternSet.invalidPatterns {
            errors.append(
                ErrorItem(
                    sourceURL: standardizedDestination,
                    reason: .invalidPattern("\(invalid.rawPattern): \(invalid.reason)")
                )
            )
        }

        // Phase 1: Discover all candidate files and preserved folders.
        let discovery = discoverWorkItems(
            sources: sources,
            destinationRoot: standardizedDestination,
            filterRules: options.filterRules,
            filePatternSet: filePatternSet,
            folderPatternSet: folderPatternSet
        )
        skipped.append(contentsOf: discovery.skipped)
        errors.append(contentsOf: discovery.errors)
        wasCancelled = discovery.wasCancelled

        let workItems = discovery.workItems
        let totalItems = workItems.count

        // Phase 2: Extract dates, create dated folders, and copy with conflict handling.
        var completedCount = 0
        for item in workItems {
            if Task.isCancelled {
                wasCancelled = true
                break
            }

            onProgress?(
                CopyProgress(
                    completedItems: completedCount,
                    totalItems: totalItems,
                    currentItemName: item.url.lastPathComponent
                )
            )

            await processWorkItem(
                item,
                destinationRoot: standardizedDestination,
                options: options,
                copied: &copied,
                skipped: &skipped,
                errors: &errors
            )

            completedCount += 1
        }

        onProgress?(
            CopyProgress(
                completedItems: completedCount,
                totalItems: totalItems,
                currentItemName: ""
            )
        )

        return CopyReport(
            destinationRootURL: standardizedDestination,
            copied: copied,
            skipped: skipped,
            errors: errors,
            startedAt: startedAt,
            finishedAt: Date(),
            wasCancelled: wasCancelled
        )
    }

    // MARK: - Discovery Phase

    private struct DiscoveryResult {
        var workItems: [WorkItem] = []
        var skipped: [SkippedItem] = []
        var errors: [ErrorItem] = []
        var wasCancelled = false
    }

    private func discoverWorkItems(
        sources: [URL],
        destinationRoot: URL,
        filterRules: FilterRules,
        filePatternSet: PatternSet,
        folderPatternSet: PatternSet
    ) -> DiscoveryResult {
        let fileManager = FileManager.default
        let resourceKeys: Set<URLResourceKey> = [
            .isDirectoryKey,
            .isHiddenKey,
            .isAliasFileKey,
            .isSymbolicLinkKey
        ]

        var result = DiscoveryResult()
        var visitedPaths: Set<String> = []

        for rawSource in sources {
            if Task.isCancelled {
                result.wasCancelled = true
                return result
            }

            let sourceURL = rawSource.standardizedFileURL
            guard visitedPaths.insert(sourceURL.path).inserted else { continue }

            guard fileManager.fileExists(atPath: sourceURL.path) else {
                result.errors.append(
                    ErrorItem(
                        sourceURL: sourceURL,
                        reason: .unreadableSource("Item does not exist.")
                    )
                )
                continue
            }

            guard let values = try? sourceURL.resourceValues(forKeys: resourceKeys) else {
                result.errors.append(
                    ErrorItem(
                        sourceURL: sourceURL,
                        reason: .unreadableSource("Could not read file attributes.")
                    )
                )
                continue
            }

            if isAliasOrSymlink(values) {
                result.skipped.append(SkippedItem(sourceURL: sourceURL, reason: .aliasOrSymlink))
                continue
            }

            if isHidden(url: sourceURL, values: values), !filterRules.includeHiddenItems {
                result.skipped.append(SkippedItem(sourceURL: sourceURL, reason: .hiddenItem))
                continue
            }

            let isDirectory = values.isDirectory ?? false
            if !isDirectory {
                if shouldCopyFile(named: sourceURL.lastPathComponent, rules: filterRules, patterns: filePatternSet) {
                    result.workItems.append(.file(sourceURL))
                } else {
                    result.skipped.append(SkippedItem(sourceURL: sourceURL, reason: .excludedByPattern))
                }
                continue
            }

            // Avoid copying the destination root into itself.
            if sourceURL == destinationRoot {
                continue
            }

            // If the selected top-level folder itself matches a preserved-folder pattern, copy it intact.
            if folderPatternSet.matchesAny(sourceURL.lastPathComponent) {
                result.workItems.append(.preservedFolder(sourceURL))
                continue
            }

            // Recursively scan folder contents.
            guard let enumerator = fileManager.enumerator(
                at: sourceURL,
                includingPropertiesForKeys: Array(resourceKeys),
                options: []
            ) else {
                result.errors.append(
                    ErrorItem(
                        sourceURL: sourceURL,
                        reason: .unreadableSource("Could not enumerate folder contents.")
                    )
                )
                continue
            }

            while let nextObject = enumerator.nextObject() {
                if Task.isCancelled {
                    result.wasCancelled = true
                    return result
                }

                guard let itemURL = (nextObject as? URL)?.standardizedFileURL else { continue }
                guard visitedPaths.insert(itemURL.path).inserted else { continue }

                guard let itemValues = try? itemURL.resourceValues(forKeys: resourceKeys) else {
                    result.errors.append(
                        ErrorItem(
                            sourceURL: itemURL,
                            reason: .unreadableSource("Could not read file attributes.")
                        )
                    )
                    continue
                }

                let itemIsDirectory = itemValues.isDirectory ?? false

                if isAliasOrSymlink(itemValues) {
                    result.skipped.append(SkippedItem(sourceURL: itemURL, reason: .aliasOrSymlink))
                    if itemIsDirectory {
                        enumerator.skipDescendants()
                    }
                    continue
                }

                if isHidden(url: itemURL, values: itemValues), !filterRules.includeHiddenItems {
                    result.skipped.append(SkippedItem(sourceURL: itemURL, reason: .hiddenItem))
                    if itemIsDirectory {
                        enumerator.skipDescendants()
                    }
                    continue
                }

                if itemIsDirectory {
                    if itemURL == destinationRoot {
                        enumerator.skipDescendants()
                        continue
                    }

                    if folderPatternSet.matchesAny(itemURL.lastPathComponent) {
                        enumerator.skipDescendants()
                        result.workItems.append(.preservedFolder(itemURL))
                    }
                    continue
                }

                if shouldCopyFile(named: itemURL.lastPathComponent, rules: filterRules, patterns: filePatternSet) {
                    result.workItems.append(.file(itemURL))
                } else {
                    result.skipped.append(SkippedItem(sourceURL: itemURL, reason: .excludedByPattern))
                }
            }
        }

        return result
    }

    private func isAliasOrSymlink(_ values: URLResourceValues) -> Bool {
        (values.isAliasFile ?? false) || (values.isSymbolicLink ?? false)
    }

    private func isHidden(url: URL, values: URLResourceValues) -> Bool {
        (values.isHidden ?? false) || url.lastPathComponent.hasPrefix(".")
    }

    private func shouldCopyFile(named name: String, rules: FilterRules, patterns: PatternSet) -> Bool {
        switch rules.mode {
        case .allFiles:
            return true
        case .includeMatching:
            return patterns.matchesAny(name)
        case .excludeMatching:
            return !patterns.matchesAny(name)
        }
    }

    // MARK: - Copy & Conflict Handling

    private func processWorkItem(
        _ item: WorkItem,
        destinationRoot: URL,
        options: OrganizerOptions,
        copied: inout [CopiedItem],
        skipped: inout [SkippedItem],
        errors: inout [ErrorItem]
    ) async {
        let fileManager = FileManager.default
        let sourceURL = item.url

        // Preserved folders always use the folder's modification date (matching Vinyasa's behavior).
        let useEmbeddedDates = options.useEmbeddedMediaDates && !item.isDirectory
        let extractedDate: ExtractedDate
        do {
            extractedDate = try await dateExtractor.extractDate(
                for: sourceURL,
                useEmbeddedMediaDates: useEmbeddedDates
            )
        } catch {
            errors.append(
                ErrorItem(
                    sourceURL: sourceURL,
                    reason: .unreadableSource(error.localizedDescription)
                )
            )
            return
        }

        let folderComponents = pathFormatter.folderComponents(
            for: extractedDate.date,
            config: options.organization
        )
        let relativeDateFolder = folderComponents.joined(separator: "/")

        var destinationFolder = destinationRoot
        for component in folderComponents {
            destinationFolder.appendPathComponent(component, isDirectory: true)
        }

        do {
            try fileManager.createDirectory(at: destinationFolder, withIntermediateDirectories: true)
        } catch {
            errors.append(
                ErrorItem(
                    sourceURL: sourceURL,
                    destinationURL: destinationFolder,
                    reason: .ioError(error.localizedDescription)
                )
            )
            return
        }

        let initialTargetURL = destinationFolder.appendingPathComponent(
            sourceURL.lastPathComponent,
            isDirectory: item.isDirectory
        )

        let conflictExists = fileManager.fileExists(atPath: initialTargetURL.path)

        if !conflictExists {
            copyItem(
                from: sourceURL,
                to: initialTargetURL,
                relativeDateFolder: relativeDateFolder,
                extractedDate: extractedDate,
                isDirectory: item.isDirectory,
                wasRenamed: false,
                replacedExisting: false,
                copied: &copied,
                errors: &errors
            )
            return
        }

        // Handle existing destination item according to configured policy.
        switch options.conflictResolution {
        case .reportError:
            errors.append(
                ErrorItem(
                    sourceURL: sourceURL,
                    destinationURL: initialTargetURL,
                    reason: .destinationAlreadyExists
                )
            )

        case .skip:
            skipped.append(
                SkippedItem(
                    sourceURL: sourceURL,
                    reason: .alreadyExists(destinationURL: initialTargetURL)
                )
            )

        case .renameWithSuffix:
            let uniqueURL = nextAvailableURL(for: initialTargetURL, isDirectory: item.isDirectory)
            copyItem(
                from: sourceURL,
                to: uniqueURL,
                relativeDateFolder: relativeDateFolder,
                extractedDate: extractedDate,
                isDirectory: item.isDirectory,
                wasRenamed: true,
                replacedExisting: false,
                copied: &copied,
                errors: &errors
            )

        case .skipIfIdenticalOtherwiseRename:
            if let matchingDuplicate = findIdenticalCandidate(
                sourceURL: sourceURL,
                initialTargetURL: initialTargetURL,
                isDirectory: item.isDirectory
            ) {
                skipped.append(
                    SkippedItem(
                        sourceURL: sourceURL,
                        reason: .identicalDuplicate(destinationURL: matchingDuplicate)
                    )
                )
            } else {
                let uniqueURL = nextAvailableURL(for: initialTargetURL, isDirectory: item.isDirectory)
                copyItem(
                    from: sourceURL,
                    to: uniqueURL,
                    relativeDateFolder: relativeDateFolder,
                    extractedDate: extractedDate,
                    isDirectory: item.isDirectory,
                    wasRenamed: true,
                    replacedExisting: false,
                    copied: &copied,
                    errors: &errors
                )
            }

        case .overwrite:
            overwriteItem(
                from: sourceURL,
                replacing: initialTargetURL,
                relativeDateFolder: relativeDateFolder,
                extractedDate: extractedDate,
                isDirectory: item.isDirectory,
                copied: &copied,
                errors: &errors
            )
        }
    }

    private func copyItem(
        from sourceURL: URL,
        to targetURL: URL,
        relativeDateFolder: String,
        extractedDate: ExtractedDate,
        isDirectory: Bool,
        wasRenamed: Bool,
        replacedExisting: Bool,
        copied: inout [CopiedItem],
        errors: inout [ErrorItem]
    ) {
        do {
            try FileManager.default.copyItem(at: sourceURL, to: targetURL)
            copied.append(
                CopiedItem(
                    sourceURL: sourceURL,
                    destinationURL: targetURL,
                    relativeDateFolder: relativeDateFolder,
                    dateUsed: extractedDate.date,
                    dateSource: extractedDate.source,
                    isDirectory: isDirectory,
                    wasRenamed: wasRenamed,
                    replacedExisting: replacedExisting
                )
            )
        } catch {
            errors.append(
                ErrorItem(
                    sourceURL: sourceURL,
                    destinationURL: targetURL,
                    reason: .ioError(error.localizedDescription)
                )
            )
        }
    }

    /// Safely replaces `targetURL` by copying to a temporary sibling first and atomically swapping.
    private func overwriteItem(
        from sourceURL: URL,
        replacing targetURL: URL,
        relativeDateFolder: String,
        extractedDate: ExtractedDate,
        isDirectory: Bool,
        copied: inout [CopiedItem],
        errors: inout [ErrorItem]
    ) {
        let fileManager = FileManager.default
        let stagingURL = targetURL.deletingLastPathComponent()
            .appendingPathComponent(".vinyasa-staging-\(UUID().uuidString)", isDirectory: isDirectory)

        do {
            try fileManager.copyItem(at: sourceURL, to: stagingURL)
            _ = try fileManager.replaceItemAt(targetURL, withItemAt: stagingURL)
            copied.append(
                CopiedItem(
                    sourceURL: sourceURL,
                    destinationURL: targetURL,
                    relativeDateFolder: relativeDateFolder,
                    dateUsed: extractedDate.date,
                    dateSource: extractedDate.source,
                    isDirectory: isDirectory,
                    wasRenamed: false,
                    replacedExisting: true
                )
            )
        } catch {
            try? fileManager.removeItem(at: stagingURL)
            errors.append(
                ErrorItem(
                    sourceURL: sourceURL,
                    destinationURL: targetURL,
                    reason: .ioError(error.localizedDescription)
                )
            )
        }
    }

    // MARK: - Conflict Utilities

    private func nextAvailableURL(for baseURL: URL, isDirectory: Bool) -> URL {
        let fileManager = FileManager.default
        var suffixIndex = 1
        while true {
            let candidate = suffixedURL(for: baseURL, index: suffixIndex, isDirectory: isDirectory)
            if !fileManager.fileExists(atPath: candidate.path) {
                return candidate
            }
            suffixIndex += 1
        }
    }

    private func suffixedURL(for baseURL: URL, index: Int, isDirectory: Bool) -> URL {
        let directory = baseURL.deletingLastPathComponent()
        if isDirectory {
            return directory.appendingPathComponent("\(baseURL.lastPathComponent) (\(index))", isDirectory: true)
        }

        let ext = baseURL.pathExtension
        let stem = baseURL.deletingPathExtension().lastPathComponent
        let newName = ext.isEmpty ? "\(stem) (\(index))" : "\(stem) (\(index)).\(ext)"
        return directory.appendingPathComponent(newName, isDirectory: false)
    }

    /// Checks `initialTargetURL` and any already-suffixed siblings (`name (1).ext`, `name (2).ext`, ...)
    /// to see if an identical copy is already present.
    private func findIdenticalCandidate(
        sourceURL: URL,
        initialTargetURL: URL,
        isDirectory: Bool
    ) -> URL? {
        let fileManager = FileManager.default

        if areItemsIdentical(sourceURL, initialTargetURL, isDirectory: isDirectory) {
            return initialTargetURL
        }

        var suffixIndex = 1
        while true {
            let candidate = suffixedURL(for: initialTargetURL, index: suffixIndex, isDirectory: isDirectory)
            guard fileManager.fileExists(atPath: candidate.path) else {
                return nil
            }
            if areItemsIdentical(sourceURL, candidate, isDirectory: isDirectory) {
                return candidate
            }
            suffixIndex += 1
        }
    }

    private func areItemsIdentical(_ lhs: URL, _ rhs: URL, isDirectory: Bool) -> Bool {
        if isDirectory {
            return areDirectoriesIdentical(lhs, rhs)
        }
        return areFilesIdentical(lhs, rhs)
    }

    private func areFilesIdentical(_ lhs: URL, _ rhs: URL) -> Bool {
        guard let lhsValues = try? lhs.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
              let rhsValues = try? rhs.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
              lhsValues.isRegularFile == true,
              rhsValues.isRegularFile == true,
              lhsValues.fileSize == rhsValues.fileSize else {
            return false
        }

        guard let lhsHash = streamingSHA256(for: lhs),
              let rhsHash = streamingSHA256(for: rhs) else {
            return false
        }

        return lhsHash == rhsHash
    }

    private func areDirectoriesIdentical(_ lhs: URL, _ rhs: URL) -> Bool {
        let lhsFiles = relativeFileMap(in: lhs)
        let rhsFiles = relativeFileMap(in: rhs)
        guard lhsFiles.keys == rhsFiles.keys else { return false }

        for (relativePath, lhsFileURL) in lhsFiles {
            guard let rhsFileURL = rhsFiles[relativePath],
                  areFilesIdentical(lhsFileURL, rhsFileURL) else {
                return false
            }
        }
        return true
    }

    private func relativeFileMap(in directory: URL) -> [String: URL] {
        let fileManager = FileManager.default
        let basePath = directory.standardizedFileURL.path
        guard let enumerator = fileManager.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: []
        ) else {
            return [:]
        }

        var map: [String: URL] = [:]
        while let next = enumerator.nextObject() as? URL {
            let standardized = next.standardizedFileURL
            if (try? standardized.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true {
                let relative = String(standardized.path.dropFirst(basePath.count))
                map[relative] = standardized
            }
        }
        return map
    }

    /// Computes a streaming SHA-256 digest in 256 KB chunks so large videos do not spike memory.
    private func streamingSHA256(for url: URL) -> SHA256.Digest? {
        guard let handle = try? FileHandle(forReadingFrom: url) else {
            return nil
        }
        defer { try? handle.close() }

        var hasher = SHA256()
        let chunkSize = 262_144

        do {
            while let chunk = try handle.read(upToCount: chunkSize), !chunk.isEmpty {
                hasher.update(data: chunk)
            }
            return hasher.finalize()
        } catch {
            return nil
        }
    }
}
