import VinyasaEngine
import SwiftUI

// MARK: - Organization Hierarchy Display Helpers

enum OrganizationHierarchyKind: String, CaseIterable, Identifiable, Hashable {
    case single
    case doubleByDay
    case doubleByMonth
    case triple

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .single:
            .hierarchySingleTitle
        case .doubleByDay:
            .hierarchyDoubleByDayTitle
        case .doubleByMonth:
            .hierarchyDoubleByMonthTitle
        case .triple:
            .hierarchyTripleTitle
        }
    }

    var subtitle: LocalizedStringResource {
        switch self {
        case .single:
            .hierarchySingleSubtitle
        case .doubleByDay:
            .hierarchyDoubleByDaySubtitle
        case .doubleByMonth:
            .hierarchyDoubleByMonthSubtitle
        case .triple:
            .hierarchyTripleSubtitle
        }
    }
}

extension OrganizationLevel {
    var kind: OrganizationHierarchyKind {
        switch self {
        case .single: .single
        case .doubleByDay: .doubleByDay
        case .doubleByMonth: .doubleByMonth
        case .triple: .triple
        }
    }
}

// MARK: - Filter Rules Display Helpers

extension FilterMode {
    var displayName: LocalizedStringResource {
        switch self {
        case .allFiles:
            .filterModeAllFilesTitle
        case .includeMatching:
            .filterModeIncludeMatchingTitle
        case .excludeMatching:
            .filterModeExcludeMatchingTitle
        }
    }

    var shortDescription: LocalizedStringResource {
        switch self {
        case .allFiles:
            .filterModeAllFilesDescription
        case .includeMatching:
            .filterModeIncludeMatchingDescription
        case .excludeMatching:
            .filterModeExcludeMatchingDescription
        }
    }
}

extension FilterRules {
    /// Compact badge label for the Main Window quick options strip when non-default rules are active.
    var activeSummaryBadge: String? {
        var parts: [String] = []

        switch mode {
        case .allFiles:
            break
        case .includeMatching:
            parts.append(String(localized: .filterSummaryIncludeFileRules(count: filePatterns.count)))
        case .excludeMatching:
            parts.append(String(localized: .filterSummaryExcludeFileRules(count: filePatterns.count)))
        }

        if !folderPatterns.isEmpty {
            parts.append(String(localized: .filterSummaryIntactFolderRules(count: folderPatterns.count)))
        }

        if includeHiddenItems {
            parts.append(String(localized: .filterSummaryHiddenIncluded))
        }

        return parts.isEmpty ? nil : parts.joined(separator: " • ")
    }
}

// MARK: - Conflict Resolution Display Helpers

extension ConflictResolution {
    var displayName: LocalizedStringResource {
        switch self {
        case .reportError:
            .conflictReportErrorTitle
        case .skip:
            .conflictSkipTitle
        case .renameWithSuffix:
            .conflictRenameWithSuffixTitle
        case .skipIfIdenticalOtherwiseRename:
            .conflictSkipIfIdenticalOtherwiseRenameTitle
        case .overwrite:
            .conflictOverwriteTitle
        }
    }

    var shortDescription: LocalizedStringResource {
        switch self {
        case .reportError:
            .conflictReportErrorDescription
        case .skip:
            .conflictSkipDescription
        case .renameWithSuffix:
            .conflictRenameWithSuffixDescription
        case .skipIfIdenticalOtherwiseRename:
            .conflictSkipIfIdenticalOtherwiseRenameDescription
        case .overwrite:
            .conflictOverwriteDescription
        }
    }
}

// MARK: - Report Display Helpers

extension DateSource {
    var badgeTitle: String {
        switch self {
        case .exifImageMetadata: String(localized: .dateSourceExif)
        case .videoMetadata: String(localized: .dateSourceVideo)
        case .fileModificationDate: String(localized: .dateSourceModified)
        }
    }

    var badgeColor: Color {
        switch self {
        case .exifImageMetadata: .blue
        case .videoMetadata: .purple
        case .fileModificationDate: .secondary
        }
    }
}

extension SkipReason {
    var displayDescription: String {
        switch self {
        case .excludedByPattern:
            String(localized: .skipReasonExcludedByPattern)
        case .hiddenItem:
            String(localized: .skipReasonHiddenItem)
        case .aliasOrSymlink:
            String(localized: .skipReasonAliasOrSymlink)
        case .alreadyExists:
            String(localized: .skipReasonAlreadyExists)
        case .identicalDuplicate(let destinationURL):
            String(localized: .skipReasonIdenticalDuplicate(filename: destinationURL.lastPathComponent))
        }
    }

    var existingDestinationURL: URL? {
        switch self {
        case .alreadyExists(let url), .identicalDuplicate(let url):
            url
        case .excludedByPattern, .hiddenItem, .aliasOrSymlink:
            nil
        }
    }
}

extension ErrorReason {
    var displayDescription: String {
        switch self {
        case .destinationAlreadyExists:
            String(localized: .errorReasonDestinationAlreadyExists)
        case .invalidPattern(let details):
            String(localized: .errorReasonInvalidPattern(details: details))
        case .unreadableSource(let details):
            String(localized: .errorReasonUnreadableSource(details: details))
        case .ioError(let details):
            details
        }
    }
}

extension URL {
    var isDirectoryURL: Bool {
        (try? resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
    }

    var abbreviatedPath: String {
        (path as NSString).abbreviatingWithTildeInPath
    }
}
