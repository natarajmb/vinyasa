import VinyasaEngine
import Foundation
import Observation

@Observable
final class VinyasaViewModel {
    // MARK: - Selection State

    var sourceURLs: [URL] = []
    var destinationURL: URL?

    // MARK: - Persisted Recents

    private(set) var recentSources: [RecentLocation] = []
    private(set) var recentDestinations: [RecentLocation] = []

    // MARK: - Options (Persisted)

    var options: OrganizerOptions {
        didSet {
            saveOptions()
        }
    }

    // MARK: - Execution State

    private(set) var isOrganizing = false
    private(set) var progress: CopyProgress?
    private(set) var reportsByID: [UUID: CopyReport] = [:]
    private(set) var latestReportID: UUID?

    var alertMessage: String?

    private let engine = OrganizerEngine()
    private let bookmarkStore = LocationBookmarkStore()
    private let optionsDefaultsKey = VinyasaConstants.DefaultsKey.organizerOptions
    private var activeTask: Task<Void, Never>?

    // MARK: - Computed Properties

    var canOrganize: Bool {
        !sourceURLs.isEmpty && destinationURL != nil && !isOrganizing
    }

    var latestReport: CopyReport? {
        latestReportID.flatMap { reportsByID[$0] }
    }

    var sampleOrganizationPath: String {
        DatePathFormatter().relativePath(for: Date(), config: options.organization)
    }

    // MARK: - Initialization

    init() {
        if let data = UserDefaults.standard.data(forKey: optionsDefaultsKey),
           let decoded = try? JSONDecoder().decode(OrganizerOptions.self, from: data) {
            self.options = decoded
        } else {
            self.options = OrganizerOptions()
        }

        self.recentSources = bookmarkStore.loadRecentSources()
        self.recentDestinations = bookmarkStore.loadRecentDestinations()

        if let restoredDestination = bookmarkStore.loadLastDestination(),
           restoredDestination.isAvailableOnDisk,
           restoredDestination.url.isDirectoryURL {
            self.destinationURL = restoredDestination.url
        }
    }

    // MARK: - Source & Destination Management

    func addSources(_ urls: [URL], recordRecents: Bool = true) {
        let existingPaths = Set(sourceURLs.map { $0.standardizedFileURL.path })
        var seen = existingPaths
        var addedURLs: [URL] = []

        for url in urls where url.isFileURL {
            let standardized = url.standardizedFileURL
            if seen.insert(standardized.path).inserted {
                sourceURLs.append(standardized)
                addedURLs.append(standardized)
            }
        }

        if recordRecents && !addedURLs.isEmpty {
            recentSources = bookmarkStore.recordRecentSources(addedURLs)
        }
    }

    func addRecentSource(_ location: RecentLocation) {
        guard location.isAvailableOnDisk else {
            alertMessage = String(localized: .alertLocationNotFound(name: location.displayName, path: location.abbreviatedPath))
            return
        }
        addSources([location.url], recordRecents: true)
    }

    func removeSource(_ url: URL) {
        sourceURLs.removeAll { $0.standardizedFileURL == url.standardizedFileURL }
    }

    func clearSources() {
        sourceURLs.removeAll()
    }

    func clearRecentSources() {
        bookmarkStore.clearRecentSources()
        recentSources = []
    }

    func setDestination(_ url: URL, recordRecent: Bool = true) {
        guard url.isFileURL else {
            alertMessage = String(localized: .alertDestinationNotLocalFolder)
            return
        }

        let standardized = url.standardizedFileURL
        guard standardized.isDirectoryURL else {
            alertMessage = String(localized: .alertDestinationIsFile(name: standardized.lastPathComponent))
            return
        }

        destinationURL = standardized
        bookmarkStore.saveLastDestination(standardized)
        if recordRecent {
            recentDestinations = bookmarkStore.recordRecentDestination(standardized)
        }
    }

    func selectRecentDestination(_ location: RecentLocation) {
        guard location.isAvailableOnDisk else {
            alertMessage = String(localized: .alertLocationNotFound(name: location.displayName, path: location.abbreviatedPath))
            return
        }
        setDestination(location.url, recordRecent: true)
    }

    func clearDestination() {
        destinationURL = nil
        bookmarkStore.saveLastDestination(nil)
    }

    func clearRecentDestinations() {
        bookmarkStore.clearRecentDestinations()
        recentDestinations = []
    }

    /// Handles files or folders dropped onto the Dock icon or opened via Finder "Open With".
    func handleIncomingURLs(_ urls: [URL]) {
        let fileURLs = urls.filter(\.isFileURL)
        guard !fileURLs.isEmpty else { return }

        guard !isOrganizing else {
            alertMessage = String(localized: .alertCannotAddWhileOrganizing)
            return
        }

        addSources(fileURLs, recordRecents: true)
    }

    // MARK: - Settings Reset Helpers

    func resetOrganizationDefaults() {
        options.organization = .default
        options.conflictResolution = .reportError
        options.useEmbeddedMediaDates = true
    }

    func resetFileRules() {
        options.filterRules.mode = .allFiles
        options.filterRules.filePatterns = []
        options.filterRules.includeHiddenItems = false
    }

    // MARK: - Organizing

    func startOrganizing(onComplete: @escaping (CopyReport) -> Void) {
        guard let destination = destinationURL, !sourceURLs.isEmpty, !isOrganizing else {
            return
        }

        let sourcesSnapshot = sourceURLs
        let optionsSnapshot = options

        isOrganizing = true
        progress = CopyProgress(
            completedItems: 0,
            totalItems: 0,
            currentItemName: String(localized: .progressScanningFiles)
        )

        activeTask = Task { [weak self] in
            guard let self else { return }

            let scopedURLs = sourcesSnapshot + [destination]
            let accessedURLs = scopedURLs.filter { $0.startAccessingSecurityScopedResource() }
            defer {
                for url in accessedURLs {
                    url.stopAccessingSecurityScopedResource()
                }
            }

            let report = await self.engine.organize(
                sources: sourcesSnapshot,
                destinationRoot: destination,
                options: optionsSnapshot,
                onProgress: { update in
                    Task { @MainActor in
                        self.progress = update
                    }
                }
            )

            self.reportsByID[report.id] = report
            self.latestReportID = report.id
            self.isOrganizing = false
            self.progress = nil
            self.activeTask = nil

            onComplete(report)
        }
    }

    func cancelOrganizing() {
        activeTask?.cancel()
    }

    func report(for id: UUID) -> CopyReport? {
        reportsByID[id]
    }

    func registerPreviewReport(_ report: CopyReport) {
        reportsByID[report.id] = report
        latestReportID = report.id
    }

    // MARK: - Persistence

    private func saveOptions() {
        if let data = try? JSONEncoder().encode(options) {
            UserDefaults.standard.set(data, forKey: optionsDefaultsKey)
        }
    }
}
