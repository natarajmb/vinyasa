import VinyasaEngine
import SwiftUI

#if os(macOS)
import AppKit

/// Handles macOS Dock drag-and-drop and Finder "Open With" URL delivery,
/// buffering URLs received at cold launch until the view model is attached.
final class VinyasaAppDelegate: NSObject, NSApplicationDelegate {
    private var pendingURLs: [URL] = []
    private weak var viewModel: VinyasaViewModel?

    func attach(viewModel: VinyasaViewModel) {
        self.viewModel = viewModel
        flushPendingURLs()
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard !urls.isEmpty else { return }
        if let viewModel {
            viewModel.handleIncomingURLs(urls)
        } else {
            pendingURLs.append(contentsOf: urls)
        }
        application.activate()
    }

    private func flushPendingURLs() {
        guard let viewModel, !pendingURLs.isEmpty else { return }
        let urls = pendingURLs
        pendingURLs.removeAll()
        viewModel.handleIncomingURLs(urls)
    }
}
#endif

@main
struct VinyasaApp: App {
    #if os(macOS)
    @NSApplicationDelegateAdaptor(VinyasaAppDelegate.self) private var appDelegate
    #endif

    @State private var viewModel = VinyasaViewModel()

    var body: some Scene {
        WindowGroup(.appName) {
            ContentView(viewModel: viewModel)
                #if os(macOS)
                .centeredWindowTitle(.appName)
                .onAppear {
                    appDelegate.attach(viewModel: viewModel)
                }
                #endif
        }
        #if os(macOS)
        .windowToolbarStyle(.unifiedCompact(showsTitle: false))
        #endif
        .defaultSize(width: 780, height: 500)
        #if os(macOS)
        .commands {
            VinyasaCommands(viewModel: viewModel)
        }
        #endif

        WindowGroup(.windowCopyReport, id: VinyasaConstants.WindowID.report, for: UUID.self) { $reportID in
            ReportWindowView(reportID: reportID, viewModel: viewModel)
                #if os(macOS)
                .centeredWindowTitle(.windowCopyReport)
                #endif
        }
        #if os(macOS)
        .windowToolbarStyle(.unifiedCompact(showsTitle: false))
        #endif
        .defaultSize(width: 780, height: 520)

        #if os(macOS)
        Window(.menuAboutVinyasa, id: VinyasaConstants.WindowID.about) {
            AboutView()
                .windowResizeBehavior(.disabled)
                .windowMinimizeBehavior(.disabled)
                .windowFullScreenBehavior(.disabled)
                .toolbar(removing: .title)
                .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        }
        .windowResizability(.contentSize)
        .commandsRemoved()

        Window(.windowHelp, id: VinyasaConstants.WindowID.help) {
            HelpView()
        }
        .defaultSize(width: 860, height: 600)
        .commandsRemoved()

        Settings {
            SettingsView(viewModel: viewModel)
        }
        #endif
    }
}

#if os(macOS)
private struct VinyasaCommands: Commands {
    let viewModel: VinyasaViewModel

    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button(.menuAboutVinyasa) {
                openWindow(id: VinyasaConstants.WindowID.about)
            }
        }

        CommandGroup(replacing: .help) {
            Button(.menuVinyasaHelp) {
                openWindow(id: VinyasaConstants.WindowID.help)
            }
            .keyboardShortcut("?", modifiers: [.command])
        }

        CommandGroup(after: .newItem) {
            Button(.menuSelectCopyFrom) {
                let selected = FileSelectionHelper.chooseSourceItems(
                    initialDirectory: viewModel.sourceURLs.last?.deletingLastPathComponent()
                )
                if !selected.isEmpty {
                    viewModel.addSources(selected)
                }
            }
            .keyboardShortcut("o", modifiers: [.command])
            .disabled(viewModel.isOrganizing)

            Menu(.menuRecentCopyFrom) {
                if viewModel.recentSources.isEmpty {
                    Text(.menuNoRecentSources)
                } else {
                    ForEach(viewModel.recentSources) { location in
                        Button {
                            viewModel.addRecentSource(location)
                        } label: {
                            Text(verbatim: "\(location.displayName) — \(location.abbreviatedPath)")
                        }
                    }

                    Divider()

                    Button(.menuClearRecentSources) {
                        viewModel.clearRecentSources()
                    }
                }
            }
            .disabled(viewModel.isOrganizing)

            Divider()

            Button(.menuSelectOrganizeInto) {
                if let folder = FileSelectionHelper.chooseDestinationFolder(initialDirectory: viewModel.destinationURL) {
                    viewModel.setDestination(folder)
                }
            }
            .keyboardShortcut("o", modifiers: [.command, .shift])
            .disabled(viewModel.isOrganizing)

            Menu(.menuRecentDestinations) {
                if viewModel.recentDestinations.isEmpty {
                    Text(.menuNoRecentDestinations)
                } else {
                    ForEach(viewModel.recentDestinations) { location in
                        Button {
                            viewModel.selectRecentDestination(location)
                        } label: {
                            Text(verbatim: "\(location.displayName) — \(location.abbreviatedPath)")
                        }
                    }

                    Divider()

                    Button(.menuClearRecentDestinations) {
                        viewModel.clearRecentDestinations()
                    }
                }
            }
            .disabled(viewModel.isOrganizing)

            Divider()

            if viewModel.isOrganizing {
                Button(.menuCancelOrganizing) {
                    viewModel.cancelOrganizing()
                }
                .keyboardShortcut(".", modifiers: [.command])
            } else {
                Button(.menuOrganizeNow) {
                    viewModel.startOrganizing { report in
                        openWindow(id: VinyasaConstants.WindowID.report, value: report.id)
                    }
                }
                .keyboardShortcut("r", modifiers: [.command])
                .disabled(!viewModel.canOrganize)
            }

            if let lastReport = viewModel.latestReport {
                Button(.menuShowLastReport) {
                    openWindow(id: VinyasaConstants.WindowID.report, value: lastReport.id)
                }
                .keyboardShortcut("l", modifiers: [.command])
            }
        }
    }
}

private extension View {
    /// Replaces the default leading macOS window title with a centered toolbar title.
    func centeredWindowTitle(_ title: LocalizedStringResource) -> some View {
        toolbar(removing: .title)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(title)
                        .font(.headline)
                }
                .sharedBackgroundVisibility(.hidden)
            }
    }
}
#endif
