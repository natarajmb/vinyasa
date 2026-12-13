import VinyasaEngine
import SwiftUI

struct ReportWindowView: View {
    let reportID: UUID?
    let viewModel: VinyasaViewModel

    enum ReportTab: CaseIterable, Identifiable {
        case copied
        case skipped
        case errors

        var id: Self { self }
    }

    @State private var selectedTab: ReportTab = .copied
    @State private var searchText = ""
    @State private var didSelectInitialTab = false

    private var report: CopyReport? {
        if let reportID, let specific = viewModel.report(for: reportID) {
            return specific
        }
        return viewModel.latestReport
    }

    var body: some View {
        Group {
            if let report {
                reportBody(for: report)
                    .onAppear {
                        if !didSelectInitialTab {
                            selectedTab = report.errors.isEmpty ? .copied : .errors
                            didSelectInitialTab = true
                        }
                    }
            } else {
                ContentUnavailableView(
                    .reportUnavailableTitle,
                    systemImage: "doc.text.magnifyingglass",
                    description: Text(.reportUnavailableDescription)
                )
            }
        }
        .frame(minWidth: 700, minHeight: 460)
    }

    @ViewBuilder
    private func reportBody(for report: CopyReport) -> some View {
        VStack(spacing: 0) {
            // MARK: Header & Summary Cards
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(.windowCopyReport)
                            .font(.title2.weight(.semibold))

                        HStack(spacing: 6) {
                            Text(.reportOrganizedInto)
                                .foregroundStyle(.secondary)
                            Button {
                                FileSelectionHelper.openFolderInFinder(report.destinationRootURL)
                            } label: {
                                Label(report.destinationRootURL.lastPathComponent, systemImage: "folder.fill")
                                    .fontWeight(.medium)
                            }
                            .buttonStyle(.link)
                            .help(report.destinationRootURL.abbreviatedPath)

                            Text(verbatim: "•")
                                .foregroundStyle(.tertiary)

                            Text(verbatim: durationText(for: report))
                                .foregroundStyle(.secondary)
                        }
                        .font(.callout)
                    }

                    Spacer()

                    Text(report.finishedAt, format: .dateTime.month().day().hour().minute())
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if report.wasCancelled {
                    Label(.reportCancelledBanner, systemImage: "exclamationmark.circle.fill")
                        .font(.callout)
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
                }

                HStack(spacing: 12) {
                    SummaryMetricCard(
                        title: .reportTabCopied,
                        count: report.copied.count,
                        systemImage: "checkmark.circle.fill",
                        tint: .green,
                        isSelected: selectedTab == .copied
                    ) {
                        selectedTab = .copied
                    }

                    SummaryMetricCard(
                        title: .reportTabSkipped,
                        count: report.skipped.count,
                        systemImage: "arrow.uturn.right.circle.fill",
                        tint: .orange,
                        isSelected: selectedTab == .skipped
                    ) {
                        selectedTab = .skipped
                    }

                    SummaryMetricCard(
                        title: .reportTabErrors,
                        count: report.errors.count,
                        systemImage: "exclamationmark.triangle.fill",
                        tint: .red,
                        isSelected: selectedTab == .errors
                    ) {
                        selectedTab = .errors
                    }
                }

                HStack {
                    Picker(.reportSectionPickerLabel, selection: $selectedTab) {
                        Text(.reportTabCopiedCount(count: report.copied.count)).tag(ReportTab.copied)
                        Text(.reportTabSkippedCount(count: report.skipped.count)).tag(ReportTab.skipped)
                        Text(.reportTabErrorsCount(count: report.errors.count)).tag(ReportTab.errors)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(maxWidth: 360)

                    Spacer()

                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(.secondary)
                        TextField(.reportFilterItemsPlaceholder, text: $searchText)
                            .textFieldStyle(.plain)
                        if !searchText.isEmpty {
                            Button {
                                searchText = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .frame(width: 220)
                    .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 7))
                }
            }
            .padding(16)

            Divider()

            // MARK: Tabbed Table Content
            Group {
                switch selectedTab {
                case .copied:
                    copiedTable(for: report)
                case .skipped:
                    skippedTable(for: report)
                case .errors:
                    errorsTable(for: report)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider()

            // MARK: Reassurance Footer
            HStack(spacing: 12) {
                Image(systemName: "checkmark.shield")
                    .foregroundStyle(.secondary)

                Text(.reportReassuranceFooter)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Spacer()

                Button {
                    FileSelectionHelper.openFolderInFinder(report.destinationRootURL)
                } label: {
                    Label(.reportOpenDestinationFolder, systemImage: "folder")
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.bar)
        }
    }

    // MARK: - Copied Table

    @ViewBuilder
    private func copiedTable(for report: CopyReport) -> some View {
        let rows = filteredCopiedItems(from: report)
        if rows.isEmpty {
            ContentUnavailableView(
                report.copied.isEmpty ? .reportEmptyCopiedTitle : .reportEmptyCopiedMatchingTitle,
                systemImage: "checkmark.circle",
                description: Text(
                    report.copied.isEmpty ? .reportEmptyCopiedDescription : .reportEmptyFilterDescription
                )
            )
        } else {
            Table(rows) {
                TableColumn(.reportColumnItem) { item in
                    HStack(spacing: 6) {
                        Image(systemName: item.isDirectory ? "folder.fill" : "doc")
                            .foregroundStyle(item.isDirectory ? .blue : .secondary)
                        Text(verbatim: item.destinationURL.lastPathComponent)
                            .lineLimit(1)
                            .truncationMode(.middle)

                        if item.wasRenamed {
                            statusTag(String(localized: .reportBadgeRenamed), color: .blue)
                        }
                        if item.replacedExisting {
                            statusTag(String(localized: .reportBadgeReplaced), color: .orange)
                        }
                    }
                    .contextMenu {
                        Button(.reportContextRevealCopied) {
                            FileSelectionHelper.revealInFinder(item.destinationURL)
                        }
                        Button(.reportContextRevealOriginal) {
                            FileSelectionHelper.revealInFinder(item.sourceURL)
                        }
                    }
                }
                .width(min: 180, ideal: 240)

                TableColumn(.reportColumnDateFolder) { item in
                    Text(verbatim: item.relativeDateFolder)
                        .font(.body.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .width(min: 120, ideal: 160)

                TableColumn(.reportColumnDateUsed) { item in
                    Text(item.dateUsed, format: .dateTime.year().month().day().hour().minute())
                        .foregroundStyle(.secondary)
                }
                .width(min: 130, ideal: 155)

                TableColumn(.reportColumnSource) { item in
                    statusTag(item.dateSource.badgeTitle, color: item.dateSource.badgeColor)
                }
                .width(min: 70, ideal: 80)
            }
        }
    }

    // MARK: - Skipped Table

    @ViewBuilder
    private func skippedTable(for report: CopyReport) -> some View {
        let rows = filteredSkippedItems(from: report)
        if rows.isEmpty {
            ContentUnavailableView(
                report.skipped.isEmpty ? .reportEmptySkippedTitle : .reportEmptySkippedMatchingTitle,
                systemImage: "arrow.uturn.right.circle",
                description: Text(
                    report.skipped.isEmpty ? .reportEmptySkippedDescription : .reportEmptyFilterDescription
                )
            )
        } else {
            Table(rows) {
                TableColumn(.reportColumnItem) { item in
                    Text(verbatim: item.sourceURL.lastPathComponent)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .contextMenu {
                            Button(.reportContextRevealOriginal) {
                                FileSelectionHelper.revealInFinder(item.sourceURL)
                            }
                            if let existing = item.reason.existingDestinationURL {
                                Button(.reportContextRevealExisting) {
                                    FileSelectionHelper.revealInFinder(existing)
                                }
                            }
                        }
                }
                .width(min: 160, ideal: 210)

                TableColumn(.reportColumnReason) { item in
                    Text(verbatim: item.reason.displayDescription)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                .width(min: 200, ideal: 260)

                TableColumn(.reportColumnLocation) { item in
                    Text(verbatim: item.sourceURL.deletingLastPathComponent().abbreviatedPath)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .truncationMode(.head)
                }
                .width(min: 140, ideal: 200)
            }
        }
    }

    // MARK: - Errors Table

    @ViewBuilder
    private func errorsTable(for report: CopyReport) -> some View {
        let rows = filteredErrorItems(from: report)
        if rows.isEmpty {
            ContentUnavailableView(
                report.errors.isEmpty ? .reportEmptyErrorsTitle : .reportEmptyErrorsMatchingTitle,
                systemImage: "checkmark.seal",
                description: Text(
                    report.errors.isEmpty ? .reportEmptyErrorsDescription : .reportEmptyFilterDescription
                )
            )
        } else {
            Table(rows) {
                TableColumn(.reportColumnItem) { item in
                    Text(verbatim: item.sourceURL.lastPathComponent)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .contextMenu {
                            Button(.reportContextRevealSource) {
                                FileSelectionHelper.revealInFinder(item.sourceURL)
                            }
                            if let destination = item.destinationURL {
                                Button(.reportContextRevealDestination) {
                                    FileSelectionHelper.revealInFinder(destination)
                                }
                            }
                        }
                }
                .width(min: 150, ideal: 200)

                TableColumn(.reportColumnError) { item in
                    Text(verbatim: item.reason.displayDescription)
                        .foregroundStyle(.red)
                        .lineLimit(2)
                }
                .width(min: 220, ideal: 280)

                TableColumn(.reportColumnDestination) { item in
                    Text(verbatim: item.destinationURL?.abbreviatedPath ?? "—")
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.head)
                }
                .width(min: 140, ideal: 200)
            }
        }
    }

    // MARK: - Helpers

    private func statusTag(_ title: String, color: Color) -> some View {
        Text(verbatim: title)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.14), in: Capsule())
    }

    private func durationText(for report: CopyReport) -> String {
        let elapsed = Float(max(0, report.finishedAt.timeIntervalSince(report.startedAt)))
        if elapsed < 1 {
            return String(localized: .reportDurationSubsecond(seconds: elapsed))
        }
        return String(localized: .reportDurationSeconds(seconds: elapsed))
    }

    private func filteredCopiedItems(from report: CopyReport) -> [CopiedItem] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return report.copied }
        return report.copied.filter {
            $0.destinationURL.lastPathComponent.localizedCaseInsensitiveContains(query)
                || $0.relativeDateFolder.localizedCaseInsensitiveContains(query)
                || $0.dateSource.badgeTitle.localizedCaseInsensitiveContains(query)
        }
    }

    private func filteredSkippedItems(from report: CopyReport) -> [SkippedItem] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return report.skipped }
        return report.skipped.filter {
            $0.sourceURL.lastPathComponent.localizedCaseInsensitiveContains(query)
                || $0.reason.displayDescription.localizedCaseInsensitiveContains(query)
        }
    }

    private func filteredErrorItems(from report: CopyReport) -> [ErrorItem] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return report.errors }
        return report.errors.filter {
            $0.sourceURL.lastPathComponent.localizedCaseInsensitiveContains(query)
                || $0.reason.displayDescription.localizedCaseInsensitiveContains(query)
        }
    }
}

private struct SummaryMetricCard: View {
    let title: LocalizedStringResource
    let count: Int
    let systemImage: String
    let tint: Color
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: systemImage)
                    .font(.title2)
                    .foregroundStyle(count > 0 ? tint : .secondary)

                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: "\(count)")
                        .font(.title3.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.primary)
                    Text(title)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isSelected ? tint.opacity(0.14) : Color.secondary.opacity(0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(isSelected ? tint.opacity(0.6) : .clear, lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    let viewModel = VinyasaViewModel()
    let sampleReport = CopyReport(
        destinationRootURL: URL(fileURLWithPath: "/Users/example/Pictures/My Photos"),
        copied: [
            CopiedItem(
                sourceURL: URL(fileURLWithPath: "/Volumes/SDCARD/DCIM/IMG_0421.HEIC"),
                destinationURL: URL(fileURLWithPath: "/Users/example/Pictures/My Photos/2026-12-10/IMG_0421.HEIC"),
                relativeDateFolder: "2026-12-10",
                dateUsed: Date(),
                dateSource: .exifImageMetadata
            ),
            CopiedItem(
                sourceURL: URL(fileURLWithPath: "/Volumes/SDCARD/DCIM/MVI_0104.MOV"),
                destinationURL: URL(fileURLWithPath: "/Users/example/Pictures/My Photos/2026-12-11/MVI_0104 (1).MOV"),
                relativeDateFolder: "2026-12-11",
                dateUsed: Date().addingTimeInterval(-86400),
                dateSource: .videoMetadata,
                wasRenamed: true
            )
        ],
        skipped: [
            SkippedItem(
                sourceURL: URL(fileURLWithPath: "/Volumes/SDCARD/DCIM/.DS_Store"),
                reason: .hiddenItem
            )
        ],
        errors: [
            ErrorItem(
                sourceURL: URL(fileURLWithPath: "/Volumes/SDCARD/DCIM/IMG_0001.JPG"),
                destinationURL: URL(fileURLWithPath: "/Users/example/Pictures/My Photos/2026-12-10/IMG_0001.JPG"),
                reason: .destinationAlreadyExists
            )
        ],
        startedAt: Date().addingTimeInterval(-1.4),
        finishedAt: Date(),
        wasCancelled: false
    )
    ReportWindowView(reportID: sampleReport.id, viewModel: {
        viewModel.registerPreviewReport(sampleReport)
        return viewModel
    }())
}
