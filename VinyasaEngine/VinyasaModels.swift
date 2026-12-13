import Foundation

// MARK: - Folder Organization Configuration

nonisolated public enum SingleLevelFormat: String, Codable, CaseIterable, Hashable, Sendable {
    /// Example: `2003-10-19`
    case isoHyphen
    /// Example: `2003_10_19`
    case isoUnderscore
    /// Example: `20031019`
    case compactNumeric
    /// Example: `Oct 19, 2003`
    case abbreviatedMonthDayYear
    /// Example: `October 19, 2003`
    case fullMonthDayYear

    public var displayExample: String {
        switch self {
        case .isoHyphen: "2003-10-19"
        case .isoUnderscore: "2003_10_19"
        case .compactNumeric: "20031019"
        case .abbreviatedMonthDayYear: "Oct 19, 2003"
        case .fullMonthDayYear: "October 19, 2003"
        }
    }
}

nonisolated public enum DoubleLevelDayFormat: String, Codable, CaseIterable, Hashable, Sendable {
    /// Example: `2003/10-19`
    case monthDayNumeric
    /// Example: `2003/2003-10-19`
    case isoDate
    /// Example: `2003/Oct 19`
    case abbreviatedMonthDay
    /// Example: `2003/October 19`
    case fullMonthDay
    /// Example: `2003/10 - Oct 19`
    case numericMonthAndNameDay

    public var displayExample: String {
        switch self {
        case .monthDayNumeric: "2003/10-19"
        case .isoDate: "2003/2003-10-19"
        case .abbreviatedMonthDay: "2003/Oct 19"
        case .fullMonthDay: "2003/October 19"
        case .numericMonthAndNameDay: "2003/10 - Oct 19"
        }
    }
}

nonisolated public enum DoubleLevelMonthFormat: String, Codable, CaseIterable, Hashable, Sendable {
    /// Example: `2003/10`
    case numericMonth
    /// Example: `2003/2003-10`
    case yearMonthNumeric
    /// Example: `2003/Oct`
    case abbreviatedMonth
    /// Example: `2003/October`
    case fullMonth
    /// Example: `2003/10 - October`
    case numericAndFullMonth

    public var displayExample: String {
        switch self {
        case .numericMonth: "2003/10"
        case .yearMonthNumeric: "2003/2003-10"
        case .abbreviatedMonth: "2003/Oct"
        case .fullMonth: "2003/October"
        case .numericAndFullMonth: "2003/10 - October"
        }
    }
}

nonisolated public enum TripleLevelMonthFormat: String, Codable, CaseIterable, Hashable, Sendable {
    /// Example: `10`
    case numeric
    /// Example: `Oct`
    case abbreviatedName
    /// Example: `October`
    case fullName
    /// Example: `10 - October`
    case numericAndFullName

    public var displayExample: String {
        switch self {
        case .numeric: "10"
        case .abbreviatedName: "Oct"
        case .fullName: "October"
        case .numericAndFullName: "10 - October"
        }
    }
}

nonisolated public enum TripleLevelDayFormat: String, Codable, CaseIterable, Hashable, Sendable {
    /// Example: `19`
    case numeric
    /// Example: `19 - Sun`
    case numericAndAbbreviatedWeekday
    /// Example: `19 - Sunday`
    case numericAndFullWeekday

    public var displayExample: String {
        switch self {
        case .numeric: "19"
        case .numericAndAbbreviatedWeekday: "19 - Sun"
        case .numericAndFullWeekday: "19 - Sunday"
        }
    }
}

nonisolated public enum OrganizationLevel: Codable, Hashable, Sendable {
    case single(SingleLevelFormat)
    case doubleByDay(DoubleLevelDayFormat)
    case doubleByMonth(DoubleLevelMonthFormat)
    case triple(month: TripleLevelMonthFormat, day: TripleLevelDayFormat)
}

nonisolated public struct OrganizationConfig: Codable, Hashable, Sendable {
    public var level: OrganizationLevel

    public static let `default` = OrganizationConfig(level: .single(.isoHyphen))

    public init(level: OrganizationLevel = .single(.isoHyphen)) {
        self.level = level
    }
}

// MARK: - Filtering Rules

nonisolated public enum FilterMode: String, Codable, CaseIterable, Hashable, Sendable {
    /// Copy every discovered file (ignoring `filePatterns`).
    case allFiles
    /// Copy only files matching at least one entry in `filePatterns`.
    case includeMatching
    /// Copy all files except those matching an entry in `filePatterns`.
    case excludeMatching
}

nonisolated public struct FilterRules: Codable, Hashable, Sendable {
    public var mode: FilterMode
    public var filePatterns: [String]
    /// Folder names matching any of these patterns are copied intact as a single unit
    /// using the folder's modification date, without filtering their contents.
    public var folderPatterns: [String]
    /// When `false`, hidden files and directories (e.g., dot-files) are skipped.
    /// Aliases and symbolic links are always skipped regardless of this flag.
    public var includeHiddenItems: Bool

    public init(
        mode: FilterMode = .allFiles,
        filePatterns: [String] = [],
        folderPatterns: [String] = [],
        includeHiddenItems: Bool = false
    ) {
        self.mode = mode
        self.filePatterns = filePatterns
        self.folderPatterns = folderPatterns
        self.includeHiddenItems = includeHiddenItems
    }
}

// MARK: - Conflict Handling

nonisolated public enum ConflictResolution: String, Codable, CaseIterable, Hashable, Sendable {
    /// Default Vinyasa behavior: never overwrite; log the collision as an error.
    case reportError
    /// Never overwrite; skip the item and record it under skipped items.
    case skip
    /// Keep both files by appending ` (1)`, ` (2)`, etc. before the file extension.
    case renameWithSuffix
    /// Compare contents (size + SHA-256). Skip if byte-identical; otherwise rename with suffix.
    case skipIfIdenticalOtherwiseRename
    /// Replace the existing destination item with the new copy.
    case overwrite
}

// MARK: - Date Source & Extraction

nonisolated public enum DateSource: String, Codable, Hashable, Sendable {
    case exifImageMetadata
    case videoMetadata
    case fileModificationDate
}

nonisolated public struct ExtractedDate: Hashable, Sendable {
    public let date: Date
    public let source: DateSource

    public init(date: Date, source: DateSource) {
        self.date = date
        self.source = source
    }
}

// MARK: - Engine Options & Progress

nonisolated public struct OrganizerOptions: Codable, Hashable, Sendable {
    public var organization: OrganizationConfig
    public var filterRules: FilterRules
    public var conflictResolution: ConflictResolution
    public var useEmbeddedMediaDates: Bool

    public init(
        organization: OrganizationConfig = .default,
        filterRules: FilterRules = FilterRules(),
        conflictResolution: ConflictResolution = .reportError,
        useEmbeddedMediaDates: Bool = true
    ) {
        self.organization = organization
        self.filterRules = filterRules
        self.conflictResolution = conflictResolution
        self.useEmbeddedMediaDates = useEmbeddedMediaDates
    }
}

nonisolated public struct CopyProgress: Hashable, Sendable {
    public let completedItems: Int
    public let totalItems: Int
    public let currentItemName: String

    public var fractionCompleted: Double {
        guard totalItems > 0 else { return 0 }
        return min(max(Double(completedItems) / Double(totalItems), 0), 1)
    }

    public init(completedItems: Int, totalItems: Int, currentItemName: String) {
        self.completedItems = completedItems
        self.totalItems = totalItems
        self.currentItemName = currentItemName
    }
}

// MARK: - Report Models

nonisolated public struct CopiedItem: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let sourceURL: URL
    public let destinationURL: URL
    public let relativeDateFolder: String
    public let dateUsed: Date
    public let dateSource: DateSource
    public let isDirectory: Bool
    public let wasRenamed: Bool
    public let replacedExisting: Bool

    public init(
        id: UUID = UUID(),
        sourceURL: URL,
        destinationURL: URL,
        relativeDateFolder: String,
        dateUsed: Date,
        dateSource: DateSource,
        isDirectory: Bool = false,
        wasRenamed: Bool = false,
        replacedExisting: Bool = false
    ) {
        self.id = id
        self.sourceURL = sourceURL
        self.destinationURL = destinationURL
        self.relativeDateFolder = relativeDateFolder
        self.dateUsed = dateUsed
        self.dateSource = dateSource
        self.isDirectory = isDirectory
        self.wasRenamed = wasRenamed
        self.replacedExisting = replacedExisting
    }
}

nonisolated public enum SkipReason: Hashable, Sendable {
    case excludedByPattern
    case hiddenItem
    case aliasOrSymlink
    case alreadyExists(destinationURL: URL)
    case identicalDuplicate(destinationURL: URL)
}

nonisolated public struct SkippedItem: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let sourceURL: URL
    public let reason: SkipReason

    public init(id: UUID = UUID(), sourceURL: URL, reason: SkipReason) {
        self.id = id
        self.sourceURL = sourceURL
        self.reason = reason
    }
}

nonisolated public enum ErrorReason: Hashable, Sendable {
    case destinationAlreadyExists
    case invalidPattern(String)
    case unreadableSource(String)
    case ioError(String)
}

nonisolated public struct ErrorItem: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let sourceURL: URL
    public let destinationURL: URL?
    public let reason: ErrorReason

    public init(
        id: UUID = UUID(),
        sourceURL: URL,
        destinationURL: URL? = nil,
        reason: ErrorReason
    ) {
        self.id = id
        self.sourceURL = sourceURL
        self.destinationURL = destinationURL
        self.reason = reason
    }
}

nonisolated public struct CopyReport: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let destinationRootURL: URL
    public let copied: [CopiedItem]
    public let skipped: [SkippedItem]
    public let errors: [ErrorItem]
    public let startedAt: Date
    public let finishedAt: Date
    public let wasCancelled: Bool

    public init(
        id: UUID = UUID(),
        destinationRootURL: URL,
        copied: [CopiedItem],
        skipped: [SkippedItem],
        errors: [ErrorItem],
        startedAt: Date,
        finishedAt: Date,
        wasCancelled: Bool
    ) {
        self.id = id
        self.destinationRootURL = destinationRootURL
        self.copied = copied
        self.skipped = skipped
        self.errors = errors
        self.startedAt = startedAt
        self.finishedAt = finishedAt
        self.wasCancelled = wasCancelled
    }
}

// MARK: - Live Folder Preview Tree Node

nonisolated public struct FolderPreviewNode: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let children: [FolderPreviewNode]

    public init(id: String, name: String, children: [FolderPreviewNode] = []) {
        self.id = id
        self.name = name
        self.children = children
    }
}
