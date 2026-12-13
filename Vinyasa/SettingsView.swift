import VinyasaEngine
import SwiftUI

struct SettingsView: View {
    @Bindable var viewModel: VinyasaViewModel

    var body: some View {
        TabView {
            Tab(.settingsTabOrganization, systemImage: "folder.badge.gearshape") {
                OrganizationSettingsTab(viewModel: viewModel)
            }

            Tab(.settingsTabFileRules, systemImage: "doc.text.magnifyingglass") {
                FileRulesSettingsTab(viewModel: viewModel)
            }

            Tab(.settingsTabFolderRules, systemImage: "folder.fill.badge.plus") {
                FolderRulesSettingsTab(viewModel: viewModel)
            }
        }
        .frame(width: 680, height: 470)
    }
}

// MARK: - Organization Tab

private struct OrganizationSettingsTab: View {
    @Bindable var viewModel: VinyasaViewModel

    @State private var singleFormat: SingleLevelFormat = .isoHyphen
    @State private var doubleDayFormat: DoubleLevelDayFormat = .monthDayNumeric
    @State private var doubleMonthFormat: DoubleLevelMonthFormat = .numericAndFullMonth
    @State private var tripleMonthFormat: TripleLevelMonthFormat = .numericAndFullName
    @State private var tripleDayFormat: TripleLevelDayFormat = .numeric

    private let formatter = DatePathFormatter()

    private static let sampleDates: [Date] = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let tuples: [(Int, Int, Int)] = [
            (2024, 2, 9),
            (2024, 10, 19),
            (2025, 1, 5),
            (2025, 10, 19),
            (2025, 10, 20),
            (2025, 12, 3)
        ]
        return tuples.compactMap { year, month, day in
            calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))
        }
    }()

    private var hierarchyBinding: Binding<OrganizationHierarchyKind> {
        Binding(
            get: { viewModel.options.organization.level.kind },
            set: { newKind in
                switch newKind {
                case .single:
                    viewModel.options.organization.level = .single(singleFormat)
                case .doubleByDay:
                    viewModel.options.organization.level = .doubleByDay(doubleDayFormat)
                case .doubleByMonth:
                    viewModel.options.organization.level = .doubleByMonth(doubleMonthFormat)
                case .triple:
                    viewModel.options.organization.level = .triple(
                        month: tripleMonthFormat,
                        day: tripleDayFormat
                    )
                }
            }
        )
    }

    private var previewNodes: [FolderPreviewNode] {
        formatter.previewTree(for: Self.sampleDates, config: viewModel.options.organization)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            // MARK: Configuration Controls
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(.settingsOrganizationFolderHierarchy)
                        .font(.headline)

                    Picker(.settingsOrganizationLevelsLabel, selection: hierarchyBinding) {
                        ForEach(OrganizationHierarchyKind.allCases) { kind in
                            Text(kind.title).tag(kind)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.radioGroup)
                    .disabled(viewModel.isOrganizing)

                    Text(viewModel.options.organization.level.kind.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Divider()

                VStack(alignment: .leading, spacing: 10) {
                    Text(.settingsOrganizationFolderNameFormat)
                        .font(.headline)

                    formatPickers
                }

                Divider()

                VStack(alignment: .leading, spacing: 10) {
                    Text(.settingsOrganizationDatesAndCollisions)
                        .font(.headline)

                    Toggle(
                        .settingsOrganizationUseEmbeddedDates,
                        isOn: $viewModel.options.useEmbeddedMediaDates
                    )
                    .disabled(viewModel.isOrganizing)

                    Picker(.commonIfFileExistsLabel, selection: $viewModel.options.conflictResolution) {
                        ForEach(ConflictResolution.allCases, id: \.self) { policy in
                            Text(policy.displayName).tag(policy)
                        }
                    }
                    .disabled(viewModel.isOrganizing)

                    Text(viewModel.options.conflictResolution.shortDescription)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 0)

                HStack {
                    Button(.settingsOrganizationResetDefaults) {
                        viewModel.resetOrganizationDefaults()
                        syncCachedFormatsFromOptions()
                    }
                    .disabled(viewModel.isOrganizing)

                    Spacer()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // MARK: Live Finder Preview
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label(.settingsOrganizationFinderPreview, systemImage: "macwindow")
                        .font(.headline)
                    Spacer()
                    Text(.settingsOrganizationSortedAZ)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Text(.settingsOrganizationFinderPreviewSubtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Image(systemName: "folder.fill")
                                .foregroundStyle(.tint)
                            Text(verbatim: viewModel.destinationURL?.lastPathComponent ?? String(localized: .commonOrganizeInto))
                                .font(.callout.weight(.semibold))
                                .lineLimit(1)
                        }
                        .padding(.bottom, 2)

                        ForEach(previewNodes) { node in
                            FinderPreviewNodeRow(node: node, depth: 1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                }
                .background(.background, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(.quaternary, lineWidth: 1)
                }

                HStack(spacing: 6) {
                    Text(.settingsOrganizationTodayLabel)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(verbatim: viewModel.sampleOrganizationPath)
                        .font(.caption.monospaced())
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            .frame(width: 260)
        }
        .padding(20)
        .onAppear(perform: syncCachedFormatsFromOptions)
    }

    @ViewBuilder
    private var formatPickers: some View {
        switch viewModel.options.organization.level {
        case .single(let current):
            Picker(
                .commonDateFolderLabel,
                selection: Binding(
                    get: { current },
                    set: { newValue in
                        singleFormat = newValue
                        viewModel.options.organization.level = .single(newValue)
                    }
                )
            ) {
                ForEach(SingleLevelFormat.allCases, id: \.self) { format in
                    Text(verbatim: format.displayExample).tag(format)
                }
            }
            .disabled(viewModel.isOrganizing)

        case .doubleByDay(let current):
            Picker(
                .settingsOrganizationDaySubfolderLabel,
                selection: Binding(
                    get: { current },
                    set: { newValue in
                        doubleDayFormat = newValue
                        viewModel.options.organization.level = .doubleByDay(newValue)
                    }
                )
            ) {
                ForEach(DoubleLevelDayFormat.allCases, id: \.self) { format in
                    Text(verbatim: format.displayExample).tag(format)
                }
            }
            .disabled(viewModel.isOrganizing)

        case .doubleByMonth(let current):
            Picker(
                .settingsOrganizationMonthSubfolderLabel,
                selection: Binding(
                    get: { current },
                    set: { newValue in
                        doubleMonthFormat = newValue
                        viewModel.options.organization.level = .doubleByMonth(newValue)
                    }
                )
            ) {
                ForEach(DoubleLevelMonthFormat.allCases, id: \.self) { format in
                    Text(verbatim: format.displayExample).tag(format)
                }
            }
            .disabled(viewModel.isOrganizing)

        case .triple(let currentMonth, let currentDay):
            Picker(
                .settingsOrganizationMonthFolderLabel,
                selection: Binding(
                    get: { currentMonth },
                    set: { newValue in
                        tripleMonthFormat = newValue
                        viewModel.options.organization.level = .triple(
                            month: newValue,
                            day: currentDay
                        )
                    }
                )
            ) {
                ForEach(TripleLevelMonthFormat.allCases, id: \.self) { format in
                    Text(verbatim: format.displayExample).tag(format)
                }
            }
            .disabled(viewModel.isOrganizing)

            Picker(
                .settingsOrganizationDayFolderLabel,
                selection: Binding(
                    get: { currentDay },
                    set: { newValue in
                        tripleDayFormat = newValue
                        viewModel.options.organization.level = .triple(
                            month: currentMonth,
                            day: newValue
                        )
                    }
                )
            ) {
                ForEach(TripleLevelDayFormat.allCases, id: \.self) { format in
                    Text(verbatim: format.displayExample).tag(format)
                }
            }
            .disabled(viewModel.isOrganizing)
        }
    }

    private func syncCachedFormatsFromOptions() {
        switch viewModel.options.organization.level {
        case .single(let format):
            singleFormat = format
        case .doubleByDay(let format):
            doubleDayFormat = format
        case .doubleByMonth(let format):
            doubleMonthFormat = format
        case .triple(let month, let day):
            tripleMonthFormat = month
            tripleDayFormat = day
        }
    }
}

private struct FinderPreviewNodeRow: View {
    let node: FolderPreviewNode
    let depth: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                Image(systemName: node.children.isEmpty ? "folder.fill" : "chevron.down")
                    .font(.caption2)
                    .foregroundStyle(node.children.isEmpty ? Color.accentColor : Color.secondary)
                    .frame(width: 12)

                if !node.children.isEmpty {
                    Image(systemName: "folder.fill")
                        .font(.callout)
                        .foregroundStyle(.tint)
                }

                Text(verbatim: node.name)
                    .font(.callout)
                    .lineLimit(1)
            }
            .padding(.leading, CGFloat(depth) * 14)

            ForEach(node.children) { child in
                FinderPreviewNodeRow(node: child, depth: depth + 1)
            }
        }
    }
}

// MARK: - File Rules Tab

private struct FileRulesSettingsTab: View {
    @Bindable var viewModel: VinyasaViewModel

    private static let filePresets: [PatternPreset] = [
        PatternPreset(
            id: VinyasaConstants.PresetID.photos,
            title: .settingsFileRulesPresetPhotos,
            patterns: VinyasaConstants.PresetPatterns.photos
        ),
        PatternPreset(
            id: VinyasaConstants.PresetID.videos,
            title: .settingsFileRulesPresetVideos,
            patterns: VinyasaConstants.PresetPatterns.videos
        ),
        PatternPreset(
            id: VinyasaConstants.PresetID.sidecars,
            title: .settingsFileRulesPresetSidecars,
            patterns: VinyasaConstants.PresetPatterns.sidecars
        ),
        PatternPreset(
            id: VinyasaConstants.PresetID.junk,
            title: .settingsFileRulesPresetJunk,
            patterns: VinyasaConstants.PresetPatterns.junk
        )
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Picker(.settingsFileRulesFilteringLabel, selection: $viewModel.options.filterRules.mode) {
                    ForEach(FilterMode.allCases, id: \.self) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .disabled(viewModel.isOrganizing)

                Text(viewModel.options.filterRules.mode.shortDescription)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            PatternListEditor(
                patterns: $viewModel.options.filterRules.filePatterns,
                placeholder: .settingsFileRulesPlaceholder,
                emptyTitle: viewModel.options.filterRules.mode == .allFiles
                    ? .settingsFileRulesEmptyAllFilesTitle
                    : .settingsFileRulesEmptyTitle,
                emptySubtitle: .settingsFileRulesEmptySubtitle,
                presets: Self.filePresets,
                isDisabled: viewModel.isOrganizing || viewModel.options.filterRules.mode == .allFiles,
                testPlaceholder: .settingsFileRulesTestPlaceholder,
                evaluateSample: evaluateFileSample
            )
            .opacity(viewModel.options.filterRules.mode == .allFiles ? 0.6 : 1)

            Divider()

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Toggle(
                        .settingsFileRulesIncludeHidden,
                        isOn: $viewModel.options.filterRules.includeHiddenItems
                    )
                    .disabled(viewModel.isOrganizing)

                    Text(.settingsFileRulesSymlinksNote)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button(.settingsFileRulesResetRules) {
                    viewModel.resetFileRules()
                }
                .disabled(viewModel.isOrganizing)
            }
        }
        .padding(20)
    }

    private func evaluateFileSample(_ fileName: String) -> PatternListEditor.SampleEvaluation {
        let rules = viewModel.options.filterRules

        if fileName.hasPrefix(".") && !rules.includeHiddenItems {
            return .init(
                label: .settingsFileRulesEvalWillSkipHidden,
                detail: .settingsFileRulesEvalWillSkipHiddenDetail,
                tint: .orange,
                systemImage: "eye.slash"
            )
        }

        let patternSet = PatternSet(patterns: rules.filePatterns)
        switch rules.mode {
        case .allFiles:
            return .init(
                label: .settingsFileRulesEvalWillCopy,
                detail: .settingsFileRulesEvalWillCopyAllFilesDetail,
                tint: .green,
                systemImage: "checkmark.circle.fill"
            )
        case .includeMatching:
            if patternSet.matchesAny(fileName) {
                return .init(
                    label: .settingsFileRulesEvalWillCopy,
                    detail: .settingsFileRulesEvalMatchesIncludeDetail,
                    tint: .green,
                    systemImage: "checkmark.circle.fill"
                )
            } else {
                return .init(
                    label: .settingsFileRulesEvalWillSkip,
                    detail: .settingsFileRulesEvalNoIncludeMatchDetail,
                    tint: .orange,
                    systemImage: "forward.end.fill"
                )
            }
        case .excludeMatching:
            if patternSet.matchesAny(fileName) {
                return .init(
                    label: .settingsFileRulesEvalWillSkip,
                    detail: .settingsFileRulesEvalMatchesExcludeDetail,
                    tint: .orange,
                    systemImage: "forward.end.fill"
                )
            } else {
                return .init(
                    label: .settingsFileRulesEvalWillCopy,
                    detail: .settingsFileRulesEvalNoExcludeMatchDetail,
                    tint: .green,
                    systemImage: "checkmark.circle.fill"
                )
            }
        }
    }
}

// MARK: - Folder Rules Tab

private struct FolderRulesSettingsTab: View {
    @Bindable var viewModel: VinyasaViewModel

    private static let folderPresets: [PatternPreset] = [
        PatternPreset(
            id: VinyasaConstants.PresetID.panoramas,
            title: .settingsFolderRulesPresetPanoramas,
            patterns: VinyasaConstants.PresetPatterns.panoramas
        ),
        PatternPreset(
            id: VinyasaConstants.PresetID.packages,
            title: .settingsFolderRulesPresetPackages,
            patterns: VinyasaConstants.PresetPatterns.packages
        ),
        PatternPreset(
            id: VinyasaConstants.PresetID.projects,
            title: .settingsFolderRulesPresetProjects,
            patterns: VinyasaConstants.PresetPatterns.projects
        )
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(.settingsFolderRulesTitle)
                    .font(.headline)

                Text(.settingsFolderRulesDescription)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            PatternListEditor(
                patterns: $viewModel.options.filterRules.folderPatterns,
                placeholder: .settingsFolderRulesPlaceholder,
                emptyTitle: .settingsFolderRulesEmptyTitle,
                emptySubtitle: .settingsFolderRulesEmptySubtitle,
                presets: Self.folderPresets,
                isDisabled: viewModel.isOrganizing,
                testPlaceholder: .settingsFolderRulesTestPlaceholder,
                evaluateSample: evaluateFolderSample
            )

            Divider()

            HStack {
                Text(.settingsFolderRulesSyntaxNote)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Spacer()

                Button(.settingsFolderRulesClearFolderRules) {
                    viewModel.options.filterRules.folderPatterns.removeAll()
                }
                .disabled(viewModel.isOrganizing || viewModel.options.filterRules.folderPatterns.isEmpty)
            }
        }
        .padding(20)
    }

    private func evaluateFolderSample(_ folderName: String) -> PatternListEditor.SampleEvaluation {
        let patternSet = PatternSet(patterns: viewModel.options.filterRules.folderPatterns)
        if patternSet.matchesAny(folderName) {
            return .init(
                label: .settingsFolderRulesEvalCopyIntact,
                detail: .settingsFolderRulesEvalCopyIntactDetail,
                tint: .purple,
                systemImage: "shippingbox.fill"
            )
        } else {
            return .init(
                label: .settingsFolderRulesEvalTraverseContents,
                detail: .settingsFolderRulesEvalTraverseContentsDetail,
                tint: .secondary,
                systemImage: "folder"
            )
        }
    }
}

#Preview {
    SettingsView(viewModel: VinyasaViewModel())
}
