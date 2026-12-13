import VinyasaEngine
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @Bindable var viewModel: VinyasaViewModel

    @Environment(\.openWindow) private var openWindow

    #if !os(macOS)
    @State private var isShowingSourceImporter = false
    @State private var isShowingDestinationImporter = false
    #endif

    var body: some View {
        VStack(spacing: 0) {
            // MARK: Dual Drop Wells (Copy From -> Organize Into)
            HStack(alignment: .center, spacing: 14) {
                copyFromWell

                Image(systemName: "arrow.right.circle.fill")
                    .font(.title2)
                    .foregroundStyle(viewModel.canOrganize ? Color.accentColor : Color.secondary.opacity(0.4))
                    .padding(.top, 24)

                organizeIntoWell
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider()

            // MARK: Quick Options Strip
            HStack(spacing: 14) {
                HStack(spacing: 6) {
                    Text(.commonDateFolderLabel)
                        .font(.callout)
                        .foregroundStyle(.secondary)

                    #if os(macOS)
                    SettingsLink {
                        HStack(spacing: 5) {
                            Text(verbatim: viewModel.sampleOrganizationPath)
                                .font(.callout.monospaced())
                            Image(systemName: "slider.horizontal.3")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 6))
                    }
                    .buttonStyle(.plain)
                    .help(.mainSettingsLinkHelp)
                    #else
                    Text(verbatim: viewModel.sampleOrganizationPath)
                        .font(.callout.monospaced())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 6))
                    #endif
                }

                if let rulesSummary = viewModel.options.filterRules.activeSummaryBadge {
                    #if os(macOS)
                    SettingsLink {
                        Label(rulesSummary, systemImage: "line.3.horizontal.decrease.circle.fill")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Color.accentColor)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color.accentColor.opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .help(.mainFilterRulesBadgeHelp)
                    #else
                    Label(rulesSummary, systemImage: "line.3.horizontal.decrease.circle.fill")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Color.accentColor)
                    #endif
                }

                Divider()
                    .frame(height: 18)

                Picker(.commonIfFileExistsLabel, selection: $viewModel.options.conflictResolution) {
                    ForEach(ConflictResolution.allCases, id: \.self) { policy in
                        Text(policy.displayName).tag(policy)
                    }
                }
                .pickerStyle(.menu)
                .frame(maxWidth: 290)
                .disabled(viewModel.isOrganizing)
                .help(viewModel.options.conflictResolution.shortDescription)

                Spacer(minLength: 4)

                Toggle(.mainExifAndVideoDates, isOn: $viewModel.options.useEmbeddedMediaDates)
                    .toggleStyle(.checkbox)
                    .disabled(viewModel.isOrganizing)
                    .help(.mainExifAndVideoDatesHelp)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .background(.quaternary.opacity(0.18))

            Divider()

            // MARK: Progress & Action Footer
            HStack(spacing: 14) {
                progressArea

                Spacer(minLength: 8)

                if let lastReport = viewModel.latestReport, !viewModel.isOrganizing {
                    Button {
                        openWindow(id: VinyasaConstants.WindowID.report, value: lastReport.id)
                    } label: {
                        Label(.mainLastReport, systemImage: "doc.text.magnifyingglass")
                    }
                }

                if viewModel.isOrganizing {
                    Button(.commonCancel) {
                        viewModel.cancelOrganizing()
                    }
                    .keyboardShortcut(.cancelAction)
                } else {
                    Button {
                        viewModel.startOrganizing { report in
                            openWindow(id: VinyasaConstants.WindowID.report, value: report.id)
                        }
                    } label: {
                        Label(.mainOrganize, systemImage: "folder.badge.plus")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!viewModel.canOrganize)
                    .keyboardShortcut(.defaultAction)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .background(.bar)
        }
        .frame(minWidth: 740, minHeight: 460)
        .onOpenURL { url in
            viewModel.handleIncomingURLs([url])
        }
        .alert(
            .appName,
            isPresented: Binding(
                get: { viewModel.alertMessage != nil },
                set: { if !$0 { viewModel.alertMessage = nil } }
            )
        ) {
            Button(.commonOk, role: .cancel) {
                viewModel.alertMessage = nil
            }
        } message: {
            Text(verbatim: viewModel.alertMessage ?? "")
        }
        #if !os(macOS)
        .fileImporter(
            isPresented: $isShowingSourceImporter,
            allowedContentTypes: [.item, .folder],
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result {
                viewModel.addSources(urls)
            }
        }
        .fileImporter(
            isPresented: $isShowingDestinationImporter,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let folder = urls.first {
                viewModel.setDestination(folder)
            }
        }
        #endif
    }

    // MARK: - Copy From Well

    private var copyFromWell: some View {
        DropWellContainer(
            title: .commonCopyFrom,
            systemImage: "photo.on.rectangle.angled",
            badgeText: viewModel.sourceURLs.isEmpty ? nil : "\(viewModel.sourceURLs.count)",
            selectButtonTitle: .commonSelectEllipsis,
            isDisabled: viewModel.isOrganizing,
            showClearButton: !viewModel.sourceURLs.isEmpty,
            onSelect: selectSources,
            onClear: viewModel.clearSources,
            onDropURLs: { urls in
                viewModel.addSources(urls)
                return true
            },
            headerAccessory: {
                if !viewModel.recentSources.isEmpty {
                    Menu {
                        ForEach(viewModel.recentSources) { location in
                            Button {
                                viewModel.addRecentSource(location)
                            } label: {
                                Text(verbatim: "\(location.displayName) — \(location.abbreviatedPath)")
                            }
                        }

                        Divider()

                        Button(.menuClearRecentSources, role: .destructive) {
                            viewModel.clearRecentSources()
                        }
                    } label: {
                        Image(systemName: "clock.arrow.circlepath")
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .disabled(viewModel.isOrganizing)
                    .help(.mainRecentCopyFromHelp)
                }
            }
        ) {
            if viewModel.sourceURLs.isEmpty {
                DropWellPlaceholder(
                    systemImage: "square.and.arrow.down",
                    title: .mainDropSourcesTitle,
                    subtitle: .mainDropSourcesSubtitle
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(viewModel.sourceURLs, id: \.self) { url in
                            SourceItemRow(url: url, isDisabled: viewModel.isOrganizing) {
                                viewModel.removeSource(url)
                            }
                        }
                    }
                    .padding(10)
                }
            }
        }
    }

    // MARK: - Organize Into Well

    private var organizeIntoWell: some View {
        DropWellContainer(
            title: .commonOrganizeInto,
            systemImage: "folder.badge.gearshape",
            badgeText: nil,
            selectButtonTitle: .commonSelectEllipsis,
            isDisabled: viewModel.isOrganizing,
            showClearButton: viewModel.destinationURL != nil,
            onSelect: selectDestination,
            onClear: viewModel.clearDestination,
            onDropURLs: { urls in
                guard let first = urls.first else { return false }
                viewModel.setDestination(first)
                return first.isDirectoryURL
            },
            headerAccessory: {
                if !viewModel.recentDestinations.isEmpty {
                    Menu {
                        ForEach(viewModel.recentDestinations) { location in
                            Button {
                                viewModel.selectRecentDestination(location)
                            } label: {
                                Text(verbatim: "\(location.displayName) — \(location.abbreviatedPath)")
                            }
                        }

                        Divider()

                        Button(.menuClearRecentDestinations, role: .destructive) {
                            viewModel.clearRecentDestinations()
                        }
                    } label: {
                        Image(systemName: "clock.arrow.circlepath")
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .disabled(viewModel.isOrganizing)
                    .help(.mainRecentDestinationsHelp)
                }
            }
        ) {
            if let destination = viewModel.destinationURL {
                VStack(spacing: 12) {
                    FileSelectionHelper.fileIconImage(for: destination)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 56, height: 56)

                    VStack(spacing: 4) {
                        Text(verbatim: destination.lastPathComponent)
                            .font(.headline)
                            .lineLimit(1)
                            .truncationMode(.middle)

                        Text(verbatim: destination.abbreviatedPath)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                            .truncationMode(.middle)
                            .padding(.horizontal, 12)
                    }

                    Button {
                        FileSelectionHelper.revealInFinder(destination)
                    } label: {
                        Label(.commonRevealInFinder, systemImage: "arrow.up.forward.square")
                            .font(.caption)
                    }
                    .buttonStyle(.link)
                }
                .padding()
            } else {
                DropWellPlaceholder(
                    systemImage: "folder.badge.plus",
                    title: .mainDropDestinationTitle,
                    subtitle: .mainDropDestinationSubtitle
                )
            }
        }
    }

    // MARK: - Progress Area

    @ViewBuilder
    private var progressArea: some View {
        if let progress = viewModel.progress {
            VStack(alignment: .leading, spacing: 4) {
                if progress.totalItems > 0 {
                    ProgressView(
                        value: Double(progress.completedItems),
                        total: Double(progress.totalItems)
                    )
                    .progressViewStyle(.linear)

                    HStack {
                        if progress.currentItemName.isEmpty {
                            Text(.mainProgressFinishing)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        } else {
                            Text(verbatim: progress.currentItemName)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        Spacer()
                        Text(.mainProgressItemsCount(completed: progress.completedItems, total: progress.totalItems))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                } else {
                    ProgressView()
                        .progressViewStyle(.linear)
                    Text(verbatim: progress.currentItemName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: 420, alignment: .leading)
        } else if let report = viewModel.latestReport {
            HStack(spacing: 10) {
                Image(systemName: report.errors.isEmpty ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(report.errors.isEmpty ? .green : .orange)
                Text(
                    .mainLastRunSummary(
                        copied: report.copied.count,
                        skipped: report.skipped.count,
                        errors: report.errors.count
                    )
                )
                .font(.callout)
                .foregroundStyle(.secondary)
            }
        } else {
            Text(.mainReadyPrompt)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - File Picker Actions

    private func selectSources() {
        #if os(macOS)
        let selected = FileSelectionHelper.chooseSourceItems(
            initialDirectory: viewModel.sourceURLs.last?.deletingLastPathComponent()
        )
        if !selected.isEmpty {
            viewModel.addSources(selected)
        }
        #else
        isShowingSourceImporter = true
        #endif
    }

    private func selectDestination() {
        #if os(macOS)
        if let folder = FileSelectionHelper.chooseDestinationFolder(initialDirectory: viewModel.destinationURL) {
            viewModel.setDestination(folder)
        }
        #else
        isShowingDestinationImporter = true
        #endif
    }
}

private struct SourceItemRow: View {
    let url: URL
    let isDisabled: Bool
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            FileSelectionHelper.fileIconImage(for: url)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 24, height: 24)

            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: url.lastPathComponent)
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                    .truncationMode(.middle)

                Text(verbatim: url.deletingLastPathComponent().abbreviatedPath)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.head)
            }

            Spacer(minLength: 4)

            Button(action: onRemove) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .disabled(isDisabled)
            .help(.mainRemoveFromCopyFromHelp)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.background.opacity(0.85), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .contextMenu {
            Button(.commonRevealInFinder) {
                FileSelectionHelper.revealInFinder(url)
            }
            Button(.commonRemove, role: .destructive, action: onRemove)
                .disabled(isDisabled)
        }
    }
}

#Preview {
    ContentView(viewModel: VinyasaViewModel())
}
