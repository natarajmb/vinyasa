import Foundation
import Testing
import UniformTypeIdentifiers
@testable import VinyasaEngine

struct OrganizerEngineTests {
    private let utc = TimeZone(secondsFromGMT: 0)!

    private func makeEngine() -> OrganizerEngine {
        OrganizerEngine(
            dateExtractor: FileDateExtractor(defaultTimeZone: utc),
            pathFormatter: DatePathFormatter(
                calendar: TestFixtures.utcCalendar,
                locale: Locale(identifier: "en_US")
            )
        )
    }

    @Test func organizesPhotosVideosAndDocumentsNonDestructively() async throws {
        let root = try TestFixtures.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: root) }

        let sourceDir = root.appendingPathComponent("Source", isDirectory: true)
        let destDir = root.appendingPathComponent("Organized", isDirectory: true)
        try FileManager.default.createDirectory(at: sourceDir, withIntermediateDirectories: true)

        let heicURL = sourceDir.appendingPathComponent("shot.heic")
        try TestFixtures.writeImage(
            to: heicURL,
            type: .heic,
            exifDateOriginal: "2023:04:15 10:00:00",
            modificationDate: TestFixtures.makeUTCDate(year: 2026, month: 1, day: 1)
        )

        let videoURL = sourceDir.appendingPathComponent("movie.mov")
        try await TestFixtures.writeVideo(
            to: videoURL,
            creationDate: TestFixtures.makeUTCDate(year: 2022, month: 11, day: 3, hour: 18, minute: 0, second: 0),
            modificationDate: TestFixtures.makeUTCDate(year: 2026, month: 1, day: 1)
        )

        let docURL = sourceDir.appendingPathComponent("readme.txt")
        try Data("notes".utf8).write(to: docURL)
        try TestFixtures.setModificationDate(
            TestFixtures.makeUTCDate(year: 2021, month: 2, day: 9),
            at: docURL
        )

        let options = OrganizerOptions(
            organization: OrganizationConfig(level: .doubleByDay(.isoDate))
        )

        let engine = makeEngine()
        let report = await engine.organize(sources: [sourceDir], destinationRoot: destDir, options: options)

        #expect(report.errors.isEmpty)
        #expect(report.skipped.isEmpty)
        #expect(report.copied.count == 3)
        #expect(!report.wasCancelled)

        // Originals must still exist (copy, never move).
        #expect(FileManager.default.fileExists(atPath: heicURL.path))
        #expect(FileManager.default.fileExists(atPath: videoURL.path))
        #expect(FileManager.default.fileExists(atPath: docURL.path))

        // Verify dated destinations.
        #expect(FileManager.default.fileExists(atPath: destDir.appendingPathComponent("2023/2023-04-15/shot.heic").path))
        #expect(FileManager.default.fileExists(atPath: destDir.appendingPathComponent("2022/2022-11-03/movie.mov").path))
        #expect(FileManager.default.fileExists(atPath: destDir.appendingPathComponent("2021/2021-02-09/readme.txt").path))

        let sourcesByName = Dictionary(uniqueKeysWithValues: report.copied.map { ($0.sourceURL.lastPathComponent, $0.dateSource) })
        #expect(sourcesByName["shot.heic"] == .exifImageMetadata)
        #expect(sourcesByName["movie.mov"] == .videoMetadata)
        #expect(sourcesByName["readme.txt"] == .fileModificationDate)
    }

    @Test func filtersFilesByIncludeAndExcludePatterns() async throws {
        let root = try TestFixtures.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: root) }

        let sourceDir = root.appendingPathComponent("Source", isDirectory: true)
        let destInclude = root.appendingPathComponent("DestInclude", isDirectory: true)
        let destExclude = root.appendingPathComponent("DestExclude", isDirectory: true)
        try FileManager.default.createDirectory(at: sourceDir, withIntermediateDirectories: true)

        let date = TestFixtures.makeUTCDate(year: 2024, month: 6, day: 1)
        for name in ["a.jpg", "b.HEIC", "notes.txt", "temp.tmp"] {
            let file = sourceDir.appendingPathComponent(name)
            try Data(name.utf8).write(to: file)
            try TestFixtures.setModificationDate(date, at: file)
        }

        let engine = makeEngine()

        // Include only *.jpg and *.heic
        let includeReport = await engine.organize(
            sources: [sourceDir],
            destinationRoot: destInclude,
            options: OrganizerOptions(
                filterRules: FilterRules(mode: .includeMatching, filePatterns: ["*.jpg", "*.heic"]),
                useEmbeddedMediaDates: false
            )
        )
        #expect(Set(includeReport.copied.map(\.sourceURL.lastPathComponent)) == ["a.jpg", "b.HEIC"])
        #expect(includeReport.skipped.count == 2)
        #expect(includeReport.skipped.allSatisfy { $0.reason == .excludedByPattern })

        // Exclude *.tmp
        let excludeReport = await engine.organize(
            sources: [sourceDir],
            destinationRoot: destExclude,
            options: OrganizerOptions(
                filterRules: FilterRules(mode: .excludeMatching, filePatterns: ["*.tmp"]),
                useEmbeddedMediaDates: false
            )
        )
        #expect(Set(excludeReport.copied.map(\.sourceURL.lastPathComponent)) == ["a.jpg", "b.HEIC", "notes.txt"])
        #expect(excludeReport.skipped.map(\.sourceURL.lastPathComponent) == ["temp.tmp"])
    }

    @Test func skipsHiddenItemsByDefaultAndAlwaysSkipsSymlinks() async throws {
        let root = try TestFixtures.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: root) }

        let sourceDir = root.appendingPathComponent("Source", isDirectory: true)
        let hiddenDir = sourceDir.appendingPathComponent(".secretFolder", isDirectory: true)
        let destDefault = root.appendingPathComponent("DestDefault", isDirectory: true)
        let destWithHidden = root.appendingPathComponent("DestHidden", isDirectory: true)
        try FileManager.default.createDirectory(at: hiddenDir, withIntermediateDirectories: true)

        let visibleFile = sourceDir.appendingPathComponent("visible.txt")
        let hiddenFile = sourceDir.appendingPathComponent(".hidden.txt")
        let nestedHiddenFile = hiddenDir.appendingPathComponent("inside.txt")
        let symlinkURL = sourceDir.appendingPathComponent("link.txt")

        let date = TestFixtures.makeUTCDate(year: 2024, month: 5, day: 10)
        for file in [visibleFile, hiddenFile, nestedHiddenFile] {
            try Data("x".utf8).write(to: file)
            try TestFixtures.setModificationDate(date, at: file)
        }
        try FileManager.default.createSymbolicLink(at: symlinkURL, withDestinationURL: visibleFile)

        let engine = makeEngine()

        // Default: hidden skipped, symlink skipped
        let defaultReport = await engine.organize(sources: [sourceDir], destinationRoot: destDefault)
        #expect(defaultReport.copied.map(\.sourceURL.lastPathComponent) == ["visible.txt"])
        #expect(defaultReport.skipped.contains { $0.sourceURL.lastPathComponent == ".hidden.txt" && $0.reason == .hiddenItem })
        #expect(defaultReport.skipped.contains { $0.sourceURL.lastPathComponent == ".secretFolder" && $0.reason == .hiddenItem })
        #expect(defaultReport.skipped.contains { $0.sourceURL.lastPathComponent == "link.txt" && $0.reason == .aliasOrSymlink })

        // Include hidden: hidden files copied, symlink STILL skipped
        let hiddenReport = await engine.organize(
            sources: [sourceDir],
            destinationRoot: destWithHidden,
            options: OrganizerOptions(filterRules: FilterRules(includeHiddenItems: true))
        )
        #expect(Set(hiddenReport.copied.map(\.sourceURL.lastPathComponent)) == ["visible.txt", ".hidden.txt", "inside.txt"])
        #expect(hiddenReport.skipped.map(\.sourceURL.lastPathComponent) == ["link.txt"])
    }

    @Test func copiesMatchedFoldersIntactUsingFolderModificationDate() async throws {
        let root = try TestFixtures.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: root) }

        let sourceDir = root.appendingPathComponent("Source", isDirectory: true)
        let panoDir = sourceDir.appendingPathComponent("Panorama01", isDirectory: true)
        let regularDir = sourceDir.appendingPathComponent("Trip", isDirectory: true)
        let destDir = root.appendingPathComponent("Dest", isDirectory: true)

        try FileManager.default.createDirectory(at: panoDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: regularDir, withIntermediateDirectories: true)

        // Inner panorama files have a different date and extension that would normally be excluded by *.jpg
        let panoFile1 = panoDir.appendingPathComponent("frame1.jpg")
        let panoMeta = panoDir.appendingPathComponent("stitch.txt")
        try Data("f1".utf8).write(to: panoFile1)
        try Data("meta".utf8).write(to: panoMeta)
        let innerDate = TestFixtures.makeUTCDate(year: 2020, month: 1, day: 1)
        try TestFixtures.setModificationDate(innerDate, at: panoFile1)
        try TestFixtures.setModificationDate(innerDate, at: panoMeta)

        // Set the Panorama01 folder's own modification date LAST so child writes don't overwrite it.
        let panoFolderDate = TestFixtures.makeUTCDate(year: 2023, month: 10, day: 10)
        try TestFixtures.setModificationDate(panoFolderDate, at: panoDir)

        // Regular folder contains a jpg that should be copied directly into its dated folder.
        let tripPhoto = regularDir.appendingPathComponent("beach.jpg")
        try Data("img".utf8).write(to: tripPhoto)
        try TestFixtures.setModificationDate(TestFixtures.makeUTCDate(year: 2023, month: 10, day: 12), at: tripPhoto)

        let options = OrganizerOptions(
            filterRules: FilterRules(
                mode: .includeMatching,
                filePatterns: ["*.jpg"],
                folderPatterns: [#"/panorama\d+/"#]
            ),
            useEmbeddedMediaDates: false
        )

        let engine = makeEngine()
        let report = await engine.organize(sources: [sourceDir], destinationRoot: destDir, options: options)

        #expect(report.errors.isEmpty)
        #expect(report.copied.count == 2)

        // Panorama01 copied intact (including stitch.txt!) under its folder date.
        let copiedPano = destDir.appendingPathComponent("2023-10-10/Panorama01", isDirectory: true)
        #expect(FileManager.default.fileExists(atPath: copiedPano.appendingPathComponent("frame1.jpg").path))
        #expect(FileManager.default.fileExists(atPath: copiedPano.appendingPathComponent("stitch.txt").path))

        // Regular folder's jpg copied directly under its own date folder.
        #expect(FileManager.default.fileExists(atPath: destDir.appendingPathComponent("2023-10-12/beach.jpg").path))
    }

    @Test func conflictHandlingReportErrorAndSkip() async throws {
        let root = try TestFixtures.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: root) }

        let sourceDir = root.appendingPathComponent("Source", isDirectory: true)
        let destDir = root.appendingPathComponent("Dest", isDirectory: true)
        try FileManager.default.createDirectory(at: sourceDir, withIntermediateDirectories: true)

        let file = sourceDir.appendingPathComponent("dup.txt")
        let date = TestFixtures.makeUTCDate(year: 2024, month: 1, day: 20)
        try Data("version-1".utf8).write(to: file)
        try TestFixtures.setModificationDate(date, at: file)

        let engine = makeEngine()

        // First run succeeds
        let first = await engine.organize(sources: [file], destinationRoot: destDir)
        #expect(first.copied.count == 1)

        // Modify source and run with .reportError
        try Data("version-2".utf8).write(to: file)
        try TestFixtures.setModificationDate(date, at: file)

        let errorReport = await engine.organize(
            sources: [file],
            destinationRoot: destDir,
            options: OrganizerOptions(conflictResolution: .reportError)
        )
        #expect(errorReport.copied.isEmpty)
        #expect(errorReport.errors.count == 1)
        #expect(errorReport.errors[0].reason == .destinationAlreadyExists)

        // Original destination file remains untouched ("version-1")
        let destFile = destDir.appendingPathComponent("2024-01-20/dup.txt")
        #expect(try String(contentsOf: destFile, encoding: .utf8) == "version-1")

        // Run with .skip
        let skipReport = await engine.organize(
            sources: [file],
            destinationRoot: destDir,
            options: OrganizerOptions(conflictResolution: .skip)
        )
        #expect(skipReport.copied.isEmpty)
        #expect(skipReport.errors.isEmpty)
        #expect(skipReport.skipped.count == 1)
        if case .alreadyExists = skipReport.skipped[0].reason {
            // expected
        } else {
            Issue.record("Expected .alreadyExists skip reason, got \(skipReport.skipped[0].reason)")
        }
    }

    @Test func conflictHandlingRenameWithSuffix() async throws {
        let root = try TestFixtures.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: root) }

        let sourceDir = root.appendingPathComponent("Source", isDirectory: true)
        let destDir = root.appendingPathComponent("Dest", isDirectory: true)
        try FileManager.default.createDirectory(at: sourceDir, withIntermediateDirectories: true)

        let file = sourceDir.appendingPathComponent("photo.jpg")
        let date = TestFixtures.makeUTCDate(year: 2024, month: 3, day: 15)
        try Data("first".utf8).write(to: file)
        try TestFixtures.setModificationDate(date, at: file)

        let engine = makeEngine()
        let options = OrganizerOptions(conflictResolution: .renameWithSuffix, useEmbeddedMediaDates: false)

        _ = await engine.organize(sources: [file], destinationRoot: destDir, options: options)

        try Data("second".utf8).write(to: file)
        try TestFixtures.setModificationDate(date, at: file)
        let secondRun = await engine.organize(sources: [file], destinationRoot: destDir, options: options)

        #expect(secondRun.copied.count == 1)
        #expect(secondRun.copied[0].wasRenamed)
        #expect(secondRun.copied[0].destinationURL.lastPathComponent == "photo (1).jpg")

        try Data("third".utf8).write(to: file)
        try TestFixtures.setModificationDate(date, at: file)
        let thirdRun = await engine.organize(sources: [file], destinationRoot: destDir, options: options)

        #expect(thirdRun.copied.count == 1)
        #expect(thirdRun.copied[0].destinationURL.lastPathComponent == "photo (2).jpg")
    }

    @Test func conflictHandlingSkipIfIdenticalOtherwiseRename() async throws {
        let root = try TestFixtures.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: root) }

        let sourceDir = root.appendingPathComponent("Source", isDirectory: true)
        let destDir = root.appendingPathComponent("Dest", isDirectory: true)
        try FileManager.default.createDirectory(at: sourceDir, withIntermediateDirectories: true)

        let file = sourceDir.appendingPathComponent("IMG_0001.jpg")
        let date = TestFixtures.makeUTCDate(year: 2024, month: 7, day: 4)
        try Data("camera-a-bytes".utf8).write(to: file)
        try TestFixtures.setModificationDate(date, at: file)

        let engine = makeEngine()
        let options = OrganizerOptions(
            conflictResolution: .skipIfIdenticalOtherwiseRename,
            useEmbeddedMediaDates: false
        )

        // 1. Initial copy
        let run1 = await engine.organize(sources: [file], destinationRoot: destDir, options: options)
        #expect(run1.copied.count == 1)

        // 2. Re-importing identical file -> skipped as identical duplicate
        let run2 = await engine.organize(sources: [file], destinationRoot: destDir, options: options)
        #expect(run2.copied.isEmpty)
        let skippedRun2 = try #require(run2.skipped.first)
        #expect(run2.skipped.count == 1)
        if case .identicalDuplicate = skippedRun2.reason {
            // expected
        } else {
            Issue.record("Expected .identicalDuplicate, got \(skippedRun2.reason)")
        }

        // 3. Different content with same filename -> renamed to IMG_0001 (1).jpg
        try Data("camera-b-different-bytes".utf8).write(to: file)
        try TestFixtures.setModificationDate(date, at: file)
        let run3 = await engine.organize(sources: [file], destinationRoot: destDir, options: options)
        let copiedRun3 = try #require(run3.copied.first)
        #expect(run3.copied.count == 1)
        #expect(copiedRun3.wasRenamed)
        #expect(copiedRun3.destinationURL.lastPathComponent == "IMG_0001 (1).jpg")

        // 4. Re-importing camera-b again -> detects match against IMG_0001 (1).jpg and skips!
        let run4 = await engine.organize(sources: [file], destinationRoot: destDir, options: options)
        #expect(run4.copied.isEmpty)
        let skippedRun4 = try #require(run4.skipped.first)
        #expect(run4.skipped.count == 1)
        if case .identicalDuplicate(let existingURL) = skippedRun4.reason {
            #expect(existingURL.lastPathComponent == "IMG_0001 (1).jpg")
        } else {
            Issue.record("Expected .identicalDuplicate pointing to suffixed copy")
        }
    }

    @Test func conflictHandlingOverwriteReplacesExistingFile() async throws {
        let root = try TestFixtures.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: root) }

        let sourceDir = root.appendingPathComponent("Source", isDirectory: true)
        let destDir = root.appendingPathComponent("Dest", isDirectory: true)
        try FileManager.default.createDirectory(at: sourceDir, withIntermediateDirectories: true)

        let file = sourceDir.appendingPathComponent("replace.txt")
        let date = TestFixtures.makeUTCDate(year: 2024, month: 8, day: 8)
        try Data("old-content".utf8).write(to: file)
        try TestFixtures.setModificationDate(date, at: file)

        let engine = makeEngine()
        _ = await engine.organize(sources: [file], destinationRoot: destDir)

        try Data("new-content".utf8).write(to: file)
        try TestFixtures.setModificationDate(date, at: file)

        let overwriteReport = await engine.organize(
            sources: [file],
            destinationRoot: destDir,
            options: OrganizerOptions(conflictResolution: .overwrite)
        )

        #expect(overwriteReport.errors.isEmpty)
        #expect(overwriteReport.copied.count == 1)
        #expect(overwriteReport.copied[0].replacedExisting)

        let destFile = destDir.appendingPathComponent("2024-08-08/replace.txt")
        #expect(try String(contentsOf: destFile, encoding: .utf8) == "new-content")
    }

    @Test func skipsDestinationWhenNestedInsideSourceAndReportsProgress() async throws {
        let root = try TestFixtures.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: root) }

        let nestedDest = root.appendingPathComponent("Organized", isDirectory: true)
        try FileManager.default.createDirectory(at: nestedDest, withIntermediateDirectories: true)

        let existingInDest = nestedDest.appendingPathComponent("already_there.txt")
        try Data("existing".utf8).write(to: existingInDest)

        let sourceFile = root.appendingPathComponent("new_file.txt")
        try Data("fresh".utf8).write(to: sourceFile)
        try TestFixtures.setModificationDate(TestFixtures.makeUTCDate(year: 2024, month: 9, day: 1), at: sourceFile)

        let progressRecorder = ProgressRecorder()
        let engine = makeEngine()
        let report = await engine.organize(
            sources: [root],
            destinationRoot: nestedDest,
            onProgress: { progress in
                progressRecorder.append(progress)
            }
        )

        #expect(report.copied.map(\.sourceURL.lastPathComponent) == ["new_file.txt"])
        let updates = progressRecorder.snapshot()
        #expect(!updates.isEmpty)
        #expect(updates.last?.completedItems == 1)
        #expect(updates.last?.totalItems == 1)
    }
}

private final class ProgressRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var updates: [CopyProgress] = []

    func append(_ progress: CopyProgress) {
        lock.lock()
        updates.append(progress)
        lock.unlock()
    }

    func snapshot() -> [CopyProgress] {
        lock.lock()
        defer { lock.unlock() }
        return updates
    }
}
