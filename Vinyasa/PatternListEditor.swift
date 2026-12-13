import VinyasaEngine
import SwiftUI

/// Preset bundle of patterns that can be inserted into a pattern list in one click.
struct PatternPreset: Identifiable {
    let id: String
    let title: LocalizedStringResource
    let patterns: [String]
}

/// Reusable editor for Vinyasa wildcard and `/regex/` filename or folder patterns,
/// complete with live syntax validation and an interactive sample tester.
struct PatternListEditor: View {
    @Binding var patterns: [String]
    let placeholder: LocalizedStringResource
    let emptyTitle: LocalizedStringResource
    let emptySubtitle: LocalizedStringResource
    let presets: [PatternPreset]
    let isDisabled: Bool
    let testPlaceholder: LocalizedStringResource
    let evaluateSample: (String) -> SampleEvaluation

    struct SampleEvaluation {
        let label: LocalizedStringResource
        let detail: LocalizedStringResource
        let tint: Color
        let systemImage: String
    }

    @State private var draftPattern = ""
    @State private var sampleInput = ""

    private var draftValidation: PatternValidation {
        let trimmed = draftPattern.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .empty }
        do {
            let compiled = try CompiledPattern(pattern: trimmed)
            return .valid(isRegex: compiled.isRegularExpression)
        } catch {
            return .invalid(error.localizedDescription)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // MARK: Add Pattern Row
            HStack(spacing: 8) {
                TextField(placeholder, text: $draftPattern)
                    .textFieldStyle(.roundedBorder)
                    .font(.body.monospaced())
                    .disabled(isDisabled)
                    .onSubmit(addDraftPattern)

                Button(.commonAdd, action: addDraftPattern)
                    .disabled(isDisabled || !draftValidation.canAdd)

                if !presets.isEmpty {
                    Menu(.patternEditorPresets) {
                        ForEach(presets) { preset in
                            Button(preset.title) {
                                addPreset(preset)
                            }
                        }

                        if !patterns.isEmpty {
                            Divider()
                            Button(.patternEditorClearAllPatterns, role: .destructive) {
                                patterns.removeAll()
                            }
                        }
                    }
                    .disabled(isDisabled)
                }
            }

            // MARK: Live Draft Validation Feedback
            switch draftValidation {
            case .empty:
                EmptyView()
            case .valid(let isRegex):
                Label(
                    isRegex ? .patternEditorValidRegex : .patternEditorValidWildcard,
                    systemImage: "checkmark.circle.fill"
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            case .invalid(let reason):
                Label(reason, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            // MARK: Pattern List
            Group {
                if patterns.isEmpty {
                    VStack(spacing: 4) {
                        Text(emptyTitle)
                            .font(.callout.weight(.medium))
                            .foregroundStyle(.secondary)
                        Text(emptySubtitle)
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity, minHeight: 110)
                    .padding(.horizontal, 12)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 4) {
                            ForEach(Array(patterns.enumerated()), id: \.offset) { index, pattern in
                                PatternRowView(
                                    pattern: pattern,
                                    isDisabled: isDisabled,
                                    onDelete: {
                                        guard patterns.indices.contains(index) else { return }
                                        patterns.remove(at: index)
                                    }
                                )
                            }
                        }
                        .padding(6)
                    }
                    .frame(minHeight: 110, maxHeight: 165)
                }
            }
            .background(.quaternary.opacity(0.25), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(.quaternary, lineWidth: 1)
            }

            // MARK: Interactive Sample Tester
            HStack(spacing: 8) {
                Image(systemName: "testtube.2")
                    .foregroundStyle(.secondary)
                TextField(testPlaceholder, text: $sampleInput)
                    .textFieldStyle(.roundedBorder)
                    .font(.callout.monospaced())

                if !sampleInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    let result = evaluateSample(sampleInput.trimmingCharacters(in: .whitespacesAndNewlines))
                    Label(result.label, systemImage: result.systemImage)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(result.tint)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(result.tint.opacity(0.14), in: Capsule())
                        .help(result.detail)
                }
            }
        }
    }

    private func addDraftPattern() {
        let trimmed = draftPattern.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, draftValidation.canAdd else { return }
        if !patterns.contains(trimmed) {
            patterns.append(trimmed)
        }
        draftPattern = ""
    }

    private func addPreset(_ preset: PatternPreset) {
        for pattern in preset.patterns where !patterns.contains(pattern) {
            patterns.append(pattern)
        }
    }
}

private enum PatternValidation {
    case empty
    case valid(isRegex: Bool)
    case invalid(String)

    var canAdd: Bool {
        if case .valid = self { return true }
        return false
    }
}

private struct PatternRowView: View {
    let pattern: String
    let isDisabled: Bool
    let onDelete: () -> Void

    private var compiledStatus: (badge: LocalizedStringResource, color: Color, helpText: String) {
        do {
            let compiled = try CompiledPattern(pattern: pattern)
            return compiled.isRegularExpression
                ? (.patternEditorBadgeRegex, .purple, String(localized: .patternEditorValidRegexHelp))
                : (.patternEditorBadgeWildcard, .blue, String(localized: .patternEditorValidWildcardHelp))
        } catch {
            return (.patternEditorBadgeInvalid, .red, error.localizedDescription)
        }
    }

    var body: some View {
        let status = compiledStatus

        HStack(spacing: 8) {
            Text(verbatim: pattern)
                .font(.callout.monospaced())
                .lineLimit(1)
                .truncationMode(.middle)

            Spacer(minLength: 6)

            Text(status.badge)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(status.color)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(status.color.opacity(0.14), in: Capsule())
                .help(status.helpText)

            Button(action: onDelete) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .disabled(isDisabled)
            .help(.patternEditorRemovePatternHelp)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(.background.opacity(0.85), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}
