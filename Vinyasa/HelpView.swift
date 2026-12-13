import Foundation
import SwiftUI

/// Native macOS Help viewer backed by the bundled `VinyasaHelp.md` document.
struct HelpView: View {
    @State private var topics: [HelpTopic] = HelpDocumentLoader.loadTopics()
    @State private var selectedTopicID: String?
    @State private var searchText = ""

    private var filteredTopics: [HelpTopic] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return topics }
        return topics.filter { topic in
            topic.title.localizedCaseInsensitiveContains(query)
                || topic.rawMarkdown.localizedCaseInsensitiveContains(query)
        }
    }

    private var activeTopic: HelpTopic? {
        if let selectedTopicID,
           let match = filteredTopics.first(where: { $0.id == selectedTopicID }) {
            return match
        }
        return filteredTopics.first
    }

    var body: some View {
        NavigationSplitView {
            List(filteredTopics, selection: $selectedTopicID) { topic in
                Label(topic.title, systemImage: topic.systemImage)
                    .tag(topic.id)
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 190, ideal: 220, max: 260)
            .searchable(text: $searchText, placement: .sidebar, prompt: Text(.helpSearchPrompt))
        } detail: {
            Group {
                if let topic = activeTopic {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            ForEach(topic.blocks) { block in
                                HelpBlockView(block: block)
                            }
                        }
                        .frame(maxWidth: 680, alignment: .leading)
                        .padding(24)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .background(.background)
                    .navigationTitle(topic.title)
                } else {
                    ContentUnavailableView.search(text: searchText)
                }
            }
            #if os(macOS)
            .toolbar(removing: .title)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(verbatim: activeTopic?.title ?? String(localized: .windowHelp))
                        .font(.headline)
                }
                .sharedBackgroundVisibility(.hidden)
            }
            #endif
        }
        .frame(minWidth: 720, minHeight: 480)
        .onAppear {
            if selectedTopicID == nil {
                selectedTopicID = topics.first?.id
            }
        }
    }
}

// MARK: - Help Data Models & Markdown Parser

struct HelpTopic: Identifiable, Hashable {
    let id: String
    let title: String
    let systemImage: String
    let rawMarkdown: String
    let blocks: [HelpBlock]
}

struct HelpBlock: Identifiable, Hashable {
    let id: Int
    let kind: Kind

    enum Kind: Hashable {
        case title(String)
        case heading(String)
        case paragraph(String)
        case bulletList([String])
        case numberedList([String])
        case callout(String)
        case table(headers: [String], rows: [[String]])
    }
}

enum HelpDocumentLoader {
    static func loadTopics(bundle: Bundle = .main) -> [HelpTopic] {
        guard let url = bundle.url(
            forResource: VinyasaConstants.Help.resourceName,
            withExtension: VinyasaConstants.Help.resourceExtension
        ),
              let content = try? String(contentsOf: url, encoding: .utf8) else {
            let fallbackTitle = String(localized: .windowHelp)
            return [
                HelpTopic(
                    id: VinyasaConstants.Help.unavailableTopicID,
                    title: fallbackTitle,
                    systemImage: "questionmark.circle",
                    rawMarkdown: "",
                    blocks: [
                        HelpBlock(id: 0, kind: .title(fallbackTitle)),
                        HelpBlock(
                            id: 1,
                            kind: .paragraph(String(localized: .helpUnavailableMessage))
                        )
                    ]
                )
            ]
        }

        return parseTopics(from: content)
    }

    static func parseTopics(from markdown: String) -> [HelpTopic] {
        let lines = markdown.components(separatedBy: .newlines)
        var sections: [(id: String, title: String, icon: String, lines: [String])] = []

        var currentID = VinyasaConstants.Help.defaultTopicID
        var currentTitle = String(localized: .helpDefaultTopicTitle)
        var currentIcon = VinyasaConstants.Help.defaultTopicIcon
        var currentLines: [String] = []

        for line in lines {
            if let marker = parseTopicMarker(line) {
                if !currentLines.isEmpty {
                    sections.append((currentID, currentTitle, currentIcon, currentLines))
                    currentLines = []
                }
                currentID = marker.id
                currentTitle = marker.title
                currentIcon = marker.icon
            } else {
                currentLines.append(line)
            }
        }

        if !currentLines.isEmpty {
            sections.append((currentID, currentTitle, currentIcon, currentLines))
        }

        return sections.map { section in
            let raw = section.lines.joined(separator: "\n")
            return HelpTopic(
                id: section.id,
                title: section.title,
                systemImage: section.icon,
                rawMarkdown: raw,
                blocks: parseBlocks(from: section.lines)
            )
        }
    }

    private static func parseTopicMarker(_ line: String) -> (id: String, title: String, icon: String)? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        let prefix = VinyasaConstants.Help.topicMarkerPrefix
        let suffix = VinyasaConstants.Help.topicMarkerSuffix
        guard trimmed.hasPrefix(prefix), trimmed.hasSuffix(suffix) else {
            return nil
        }

        let inner = trimmed
            .dropFirst(prefix.count)
            .dropLast(suffix.count)
            .trimmingCharacters(in: .whitespaces)

        let parts = inner.components(separatedBy: "|").map {
            $0.trimmingCharacters(in: .whitespaces)
        }
        guard parts.count >= 2 else { return nil }

        let id = parts[0]
        let title = parts[1]
        let icon = parts.count >= 3 && !parts[2].isEmpty
            ? parts[2]
            : VinyasaConstants.Help.fallbackTopicIcon
        return (id, title, icon)
    }

    private static func parseBlocks(from lines: [String]) -> [HelpBlock] {
        var blocks: [HelpBlock] = []
        var nextID = 0
        var index = 0

        func append(_ kind: HelpBlock.Kind) {
            blocks.append(HelpBlock(id: nextID, kind: kind))
            nextID += 1
        }

        while index < lines.count {
            let trimmed = lines[index].trimmingCharacters(in: .whitespaces)

            if trimmed.isEmpty {
                index += 1
                continue
            }

            if trimmed.hasPrefix("# ") {
                append(.title(String(trimmed.dropFirst(2))))
                index += 1
                continue
            }

            if trimmed.hasPrefix("## ") {
                append(.heading(String(trimmed.dropFirst(3))))
                index += 1
                continue
            }

            if trimmed.hasPrefix("> ") {
                var quoteLines: [String] = []
                while index < lines.count {
                    let current = lines[index].trimmingCharacters(in: .whitespaces)
                    guard current.hasPrefix("> ") else { break }
                    quoteLines.append(String(current.dropFirst(2)))
                    index += 1
                }
                append(.callout(quoteLines.joined(separator: " ")))
                continue
            }

            if trimmed.hasPrefix("|"),
               index + 1 < lines.count,
               isTableSeparator(lines[index + 1]) {
                let headers = parseTableRow(trimmed)
                index += 2
                var rows: [[String]] = []
                while index < lines.count {
                    let rowLine = lines[index].trimmingCharacters(in: .whitespaces)
                    guard rowLine.hasPrefix("|") else { break }
                    rows.append(parseTableRow(rowLine))
                    index += 1
                }
                append(.table(headers: headers, rows: rows))
                continue
            }

            if trimmed.hasPrefix("- ") {
                var items: [String] = []
                while index < lines.count {
                    let raw = lines[index]
                    let current = raw.trimmingCharacters(in: .whitespaces)
                    guard current.hasPrefix("- ") else { break }
                    let prefix = raw.hasPrefix("  ") ? "◦ " : ""
                    items.append(prefix + String(current.dropFirst(2)))
                    index += 1
                }
                append(.bulletList(items))
                continue
            }

            if let firstNumbered = stripNumberedPrefix(trimmed) {
                var items: [String] = [firstNumbered]
                index += 1
                while index < lines.count {
                    let current = lines[index].trimmingCharacters(in: .whitespaces)
                    guard let stripped = stripNumberedPrefix(current) else { break }
                    items.append(stripped)
                    index += 1
                }
                append(.numberedList(items))
                continue
            }

            // Regular paragraph
            var paragraphLines: [String] = []
            while index < lines.count {
                let current = lines[index].trimmingCharacters(in: .whitespaces)
                if current.isEmpty
                    || current.hasPrefix("#")
                    || current.hasPrefix("> ")
                    || current.hasPrefix("- ")
                    || current.hasPrefix("|")
                    || stripNumberedPrefix(current) != nil {
                    break
                }
                paragraphLines.append(current)
                index += 1
            }
            if !paragraphLines.isEmpty {
                append(.paragraph(paragraphLines.joined(separator: " ")))
            }
        }

        return blocks
    }

    private static func isTableSeparator(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix("|") else { return false }
        let stripped = trimmed.replacingOccurrences(of: "|", with: "")
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: ":", with: "")
            .replacingOccurrences(of: " ", with: "")
        return stripped.isEmpty
    }

    private static func parseTableRow(_ line: String) -> [String] {
        var trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("|") { trimmed.removeFirst() }
        if trimmed.hasSuffix("|") { trimmed.removeLast() }

        // Support escaped pipes `\|` inside table cells (e.g. regex examples).
        let placeholder = "\u{001F}"
        let protected = trimmed.replacingOccurrences(of: "\\|", with: placeholder)
        return protected
            .components(separatedBy: "|")
            .map {
                $0.replacingOccurrences(of: placeholder, with: "|")
                    .trimmingCharacters(in: .whitespaces)
            }
    }

    private static func stripNumberedPrefix(_ line: String) -> String? {
        guard let dotIndex = line.firstIndex(of: ".") else { return nil }
        let prefix = line[..<dotIndex]
        guard !prefix.isEmpty, prefix.allSatisfy(\.isNumber) else { return nil }
        let afterDot = line.index(after: dotIndex)
        guard afterDot < line.endIndex, line[afterDot] == " " else { return nil }
        return String(line[line.index(after: afterDot)...])
    }
}

// MARK: - Block Renderers

private struct HelpBlockView: View {
    let block: HelpBlock

    var body: some View {
        switch block.kind {
        case .title(let text):
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: text)
                    .font(.largeTitle.bold())
                Divider()
            }
            .padding(.bottom, 4)

        case .heading(let text):
            Text(verbatim: text)
                .font(.title3.weight(.semibold))
                .padding(.top, 8)

        case .paragraph(let text):
            inlineMarkdownText(text)
                .font(.body)
                .lineSpacing(3)
                .textSelection(.enabled)

        case .bulletList(let items):
            VStack(alignment: .leading, spacing: 7) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    let isNested = item.hasPrefix("◦ ")
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(verbatim: isNested ? "◦" : "•")
                            .foregroundStyle(.secondary)
                        inlineMarkdownText(isNested ? String(item.dropFirst(2)) : item)
                            .font(.body)
                            .lineSpacing(2)
                            .textSelection(.enabled)
                    }
                    .padding(.leading, isNested ? 18 : 4)
                }
            }

        case .numberedList(let items):
            VStack(alignment: .leading, spacing: 9) {
                ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(verbatim: "\(index + 1).")
                            .font(.body.weight(.semibold).monospacedDigit())
                            .foregroundStyle(Color.accentColor)
                            .frame(width: 20, alignment: .trailing)
                        inlineMarkdownText(item)
                            .font(.body)
                            .lineSpacing(2)
                            .textSelection(.enabled)
                    }
                }
            }

        case .callout(let text):
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "lightbulb.fill")
                    .foregroundStyle(Color.accentColor)
                    .padding(.top, 1)
                inlineMarkdownText(text)
                    .font(.callout)
                    .lineSpacing(2)
                    .textSelection(.enabled)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.accentColor.opacity(0.2), lineWidth: 1)
            }

        case .table(let headers, let rows):
            HelpTableView(headers: headers, rows: rows)
        }
    }

    private func inlineMarkdownText(_ source: String) -> Text {
        if let attributed = try? AttributedString(
            markdown: source,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        ) {
            return Text(attributed)
        }
        return Text(verbatim: source)
    }
}

private struct HelpTableView: View {
    let headers: [String]
    let rows: [[String]]

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 0) {
            GridRow {
                ForEach(Array(headers.enumerated()), id: \.offset) { _, header in
                    Text(verbatim: header)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 8)
                }
            }
            .padding(.horizontal, 12)
            .background(.quaternary.opacity(0.35))

            ForEach(Array(rows.enumerated()), id: \.offset) { rowIndex, row in
                Divider()
                    .gridCellUnsizedAxes(.horizontal)

                GridRow {
                    ForEach(Array(0..<headers.count), id: \.self) { colIndex in
                        let value = colIndex < row.count ? row[colIndex] : ""
                        inlineCellText(value)
                            .font(.callout)
                            .padding(.vertical, 8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                }
                .padding(.horizontal, 12)
                .background(rowIndex.isMultiple(of: 2) ? Color.clear : Color.secondary.opacity(0.04))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(.quaternary, lineWidth: 1)
        }
    }

    private func inlineCellText(_ source: String) -> Text {
        if let attributed = try? AttributedString(
            markdown: source,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        ) {
            return Text(attributed)
        }
        return Text(verbatim: source)
    }
}

#Preview {
    HelpView()
}
