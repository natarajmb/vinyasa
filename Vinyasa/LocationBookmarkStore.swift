import Foundation

/// A persisted file or folder location stored with bookmark data for re-use across launches.
struct RecentLocation: Identifiable, Hashable {
    let url: URL
    let displayName: String
    let isSecurityScoped: Bool

    var id: String {
        url.standardizedFileURL.path
    }

    var abbreviatedPath: String {
        url.abbreviatedPath
    }

    var isAvailableOnDisk: Bool {
        FileManager.default.fileExists(atPath: url.path)
    }
}

/// Manages persistence of the last destination folder and recent source/destination lists
/// using URL bookmarks (preferring security-scoped bookmarks on macOS with a standard bookmark fallback).
struct LocationBookmarkStore {
    private struct StoredBookmarkRecord: Codable, Hashable {
        let path: String
        let displayName: String
        let bookmarkData: Data?
        let isSecurityScoped: Bool
    }

    private let defaults: UserDefaults
    private let maxRecentsCount: Int

    private let lastDestinationKey = VinyasaConstants.DefaultsKey.lastDestinationBookmark
    private let recentSourcesKey = VinyasaConstants.DefaultsKey.recentSourcesBookmarks
    private let recentDestinationsKey = VinyasaConstants.DefaultsKey.recentDestinationsBookmarks

    init(defaults: UserDefaults = .standard, maxRecentsCount: Int = 10) {
        self.defaults = defaults
        self.maxRecentsCount = maxRecentsCount
    }

    // MARK: - Last Destination

    func loadLastDestination() -> RecentLocation? {
        guard let data = defaults.data(forKey: lastDestinationKey),
              let record = try? JSONDecoder().decode(StoredBookmarkRecord.self, from: data) else {
            return nil
        }

        let (resolved, refreshed) = resolve(record: record)
        if let refreshed, refreshed != record {
            saveRecord(refreshed, forKey: lastDestinationKey)
        }
        return resolved
    }

    func saveLastDestination(_ url: URL?) {
        guard let url else {
            defaults.removeObject(forKey: lastDestinationKey)
            return
        }
        let record = makeRecord(for: url)
        saveRecord(record, forKey: lastDestinationKey)
    }

    // MARK: - Recent Sources

    func loadRecentSources() -> [RecentLocation] {
        loadRecentList(forKey: recentSourcesKey)
    }

    @discardableResult
    func recordRecentSources(_ urls: [URL]) -> [RecentLocation] {
        var existing = loadRawRecords(forKey: recentSourcesKey)
        for url in urls.reversed() where url.isFileURL {
            let record = makeRecord(for: url)
            existing.removeAll { $0.path == record.path }
            existing.insert(record, at: 0)
        }
        if existing.count > maxRecentsCount {
            existing = Array(existing.prefix(maxRecentsCount))
        }
        saveRecords(existing, forKey: recentSourcesKey)
        return resolveList(existing, key: recentSourcesKey)
    }

    func clearRecentSources() {
        defaults.removeObject(forKey: recentSourcesKey)
    }

    // MARK: - Recent Destinations

    func loadRecentDestinations() -> [RecentLocation] {
        loadRecentList(forKey: recentDestinationsKey)
    }

    @discardableResult
    func recordRecentDestination(_ url: URL) -> [RecentLocation] {
        guard url.isFileURL else { return loadRecentDestinations() }
        var existing = loadRawRecords(forKey: recentDestinationsKey)
        let record = makeRecord(for: url)
        existing.removeAll { $0.path == record.path }
        existing.insert(record, at: 0)
        if existing.count > maxRecentsCount {
            existing = Array(existing.prefix(maxRecentsCount))
        }
        saveRecords(existing, forKey: recentDestinationsKey)
        return resolveList(existing, key: recentDestinationsKey)
    }

    func clearRecentDestinations() {
        defaults.removeObject(forKey: recentDestinationsKey)
    }

    // MARK: - Bookmark Creation & Resolution

    private func makeRecord(for url: URL) -> StoredBookmarkRecord {
        let standardized = url.standardizedFileURL
        let name = standardized.lastPathComponent.isEmpty ? standardized.path : standardized.lastPathComponent

        #if os(macOS)
        if let scopedData = try? standardized.bookmarkData(
            options: [.withSecurityScope],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        ) {
            return StoredBookmarkRecord(
                path: standardized.path,
                displayName: name,
                bookmarkData: scopedData,
                isSecurityScoped: true
            )
        }
        #endif

        let standardData = try? standardized.bookmarkData(
            options: [],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )

        return StoredBookmarkRecord(
            path: standardized.path,
            displayName: name,
            bookmarkData: standardData,
            isSecurityScoped: false
        )
    }

    private func resolve(record: StoredBookmarkRecord) -> (RecentLocation, StoredBookmarkRecord?) {
        if let bookmarkData = record.bookmarkData {
            var isStale = false
            #if os(macOS)
            let options: URL.BookmarkResolutionOptions = record.isSecurityScoped ? [.withSecurityScope] : []
            #else
            let options: URL.BookmarkResolutionOptions = []
            #endif

            if let resolvedURL = try? URL(
                resolvingBookmarkData: bookmarkData,
                options: options,
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            ) {
                let location = RecentLocation(
                    url: resolvedURL.standardizedFileURL,
                    displayName: resolvedURL.lastPathComponent.isEmpty ? record.displayName : resolvedURL.lastPathComponent,
                    isSecurityScoped: record.isSecurityScoped
                )
                let refreshedRecord = isStale ? makeRecord(for: resolvedURL) : nil
                return (location, refreshedRecord)
            }
        }

        let fallbackURL = URL(fileURLWithPath: record.path).standardizedFileURL
        let location = RecentLocation(
            url: fallbackURL,
            displayName: record.displayName,
            isSecurityScoped: false
        )
        return (location, nil)
    }

    private func loadRawRecords(forKey key: String) -> [StoredBookmarkRecord] {
        guard let data = defaults.data(forKey: key),
              let records = try? JSONDecoder().decode([StoredBookmarkRecord].self, from: data) else {
            return []
        }
        return records
    }

    private func loadRecentList(forKey key: String) -> [RecentLocation] {
        let records = loadRawRecords(forKey: key)
        return resolveList(records, key: key)
    }

    private func resolveList(_ records: [StoredBookmarkRecord], key: String) -> [RecentLocation] {
        var resolvedLocations: [RecentLocation] = []
        var updatedRecords: [StoredBookmarkRecord] = []
        var didRefreshAny = false
        var seenPaths = Set<String>()

        for record in records {
            let (location, refreshed) = resolve(record: record)
            if seenPaths.insert(location.id).inserted {
                resolvedLocations.append(location)
                if let refreshed {
                    updatedRecords.append(refreshed)
                    didRefreshAny = true
                } else {
                    updatedRecords.append(record)
                }
            }
        }

        if didRefreshAny {
            saveRecords(updatedRecords, forKey: key)
        }

        return resolvedLocations
    }

    private func saveRecord(_ record: StoredBookmarkRecord, forKey key: String) {
        if let data = try? JSONEncoder().encode(record) {
            defaults.set(data, forKey: key)
        }
    }

    private func saveRecords(_ records: [StoredBookmarkRecord], forKey key: String) {
        if let data = try? JSONEncoder().encode(records) {
            defaults.set(data, forKey: key)
        }
    }
}
