import Foundation
import SwiftUI

#if os(macOS)
import AppKit
#endif

/// Platform helpers for selecting mixed files/folders and revealing items in Finder.
enum FileSelectionHelper {
    #if os(macOS)
    static func chooseSourceItems(initialDirectory: URL? = nil) -> [URL] {
        let panel = NSOpenPanel()
        panel.title = String(localized: .panelSelectSourcesTitle)
        panel.prompt = String(localized: .commonSelect)
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.resolvesAliases = false
        panel.directoryURL = initialDirectory

        guard panel.runModal() == .OK else { return [] }
        return panel.urls
    }

    static func chooseDestinationFolder(initialDirectory: URL? = nil) -> URL? {
        let panel = NSOpenPanel()
        panel.title = String(localized: .panelSelectDestinationTitle)
        panel.prompt = String(localized: .commonChoose)
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = initialDirectory

        guard panel.runModal() == .OK else { return nil }
        return panel.url
    }

    static func revealInFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    static func openFolderInFinder(_ url: URL) {
        NSWorkspace.shared.open(url)
    }

    static func fileIconImage(for url: URL) -> Image {
        let nsImage = NSWorkspace.shared.icon(forFile: url.path)
        return Image(nsImage: nsImage)
    }
    #else
    static func revealInFinder(_ url: URL) {}
    static func openFolderInFinder(_ url: URL) {}

    static func fileIconImage(for url: URL) -> Image {
        Image(systemName: url.isDirectoryURL ? "folder.fill" : "doc.fill")
    }
    #endif
}
