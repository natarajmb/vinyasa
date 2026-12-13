import Foundation

/// Centralized non-localized identifiers, persistence keys, resource names, URLs, and rule presets.
enum VinyasaConstants {
    enum WindowID {
        static let about = "vinyasa-about"
        static let report = "copy-report"
        static let help = "vinyasa-help"
    }

    enum DefaultsKey {
        static let organizerOptions = "Vinyasa.OrganizerOptions.v1"
        static let lastDestinationBookmark = "Vinyasa.LastDestinationBookmark.v1"
        static let recentSourcesBookmarks = "Vinyasa.RecentSourcesBookmarks.v1"
        static let recentDestinationsBookmarks = "Vinyasa.RecentDestinationsBookmarks.v1"
    }

    enum Help {
        static let resourceName = "VinyasaHelp"
        static let resourceExtension = "md"
        static let unavailableTopicID = "unavailable"
        static let defaultTopicID = "overview"
        static let defaultTopicIcon = "book"
        static let fallbackTopicIcon = "doc.text"
        static let topicMarkerPrefix = "<!-- topic:"
        static let topicMarkerSuffix = "-->"
    }

    enum ExternalURL {
        static let apacheLicense = URL(string: "https://www.apache.org/licenses/LICENSE-2.0.txt")
    }

    enum PresetID {
        static let photos = "photos"
        static let videos = "videos"
        static let sidecars = "sidecars"
        static let junk = "junk"
        static let panoramas = "panoramas"
        static let packages = "packages"
        static let projects = "projects"
    }

    enum PresetPatterns {
        static let photos = ["*.jpg", "*.jpeg", "*.heic", "*.png", "*.dng", "*.cr2", "*.nef", "*.arw"]
        static let videos = ["*.mov", "*.mp4", "*.m4v"]
        static let sidecars = ["*.aae", "*.xmp"]
        static let junk = [".DS_Store", "Thumbs.db", "._*"]

        static let panoramas = ["/panorama\\d+/", "Burst_*"]
        static let packages = ["*.bundle", "*.rtfd", "*.xcodeproj"]
        static let projects = ["Shoot_*", "RAW_*"]
    }
}
