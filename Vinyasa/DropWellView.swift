import SwiftUI

/// Recessed drag-and-drop well used for the "Copy From" and "Organize Into" panes.
struct DropWellContainer<HeaderAccessory: View, Content: View>: View {
    let title: LocalizedStringResource
    let systemImage: String
    let badgeText: String?
    let selectButtonTitle: LocalizedStringResource
    let isDisabled: Bool
    let showClearButton: Bool
    let onSelect: () -> Void
    let onClear: () -> Void
    let onDropURLs: ([URL]) -> Bool
    @ViewBuilder let headerAccessory: () -> HeaderAccessory
    @ViewBuilder let content: () -> Content

    @State private var isDropTargeted = false

    init(
        title: LocalizedStringResource,
        systemImage: String,
        badgeText: String?,
        selectButtonTitle: LocalizedStringResource,
        isDisabled: Bool,
        showClearButton: Bool,
        onSelect: @escaping () -> Void,
        onClear: @escaping () -> Void,
        onDropURLs: @escaping ([URL]) -> Bool,
        @ViewBuilder headerAccessory: @escaping () -> HeaderAccessory = { EmptyView() },
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.systemImage = systemImage
        self.badgeText = badgeText
        self.selectButtonTitle = selectButtonTitle
        self.isDisabled = isDisabled
        self.showClearButton = showClearButton
        self.onSelect = onSelect
        self.onClear = onClear
        self.onDropURLs = onDropURLs
        self.headerAccessory = headerAccessory
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Label(title, systemImage: systemImage)
                    .font(.headline)

                if let badgeText {
                    Text(verbatim: badgeText)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(.quaternary, in: Capsule())
                }

                Spacer()

                if showClearButton {
                    Button(.commonClear, action: onClear)
                        .buttonStyle(.borderless)
                        .foregroundStyle(.secondary)
                        .disabled(isDisabled)
                }

                headerAccessory()

                Button(selectButtonTitle, action: onSelect)
                    .disabled(isDisabled)
            }

            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(.quaternary.opacity(isDropTargeted ? 0.55 : 0.3))

                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(
                        isDropTargeted ? Color.accentColor : Color.secondary.opacity(0.25),
                        style: StrokeStyle(
                            lineWidth: isDropTargeted ? 2 : 1,
                            dash: isDropTargeted ? [] : [5, 4]
                        )
                    )

                content()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(.easeInOut(duration: 0.15), value: isDropTargeted)
            .dropDestination(for: URL.self) { urls, _ in
                guard !isDisabled, !urls.isEmpty else { return false }
                return onDropURLs(urls)
            } isTargeted: { targeted in
                isDropTargeted = targeted && !isDisabled
            }
        }
    }
}

/// Empty placeholder inside a drop well.
struct DropWellPlaceholder: View {
    let systemImage: String
    let title: LocalizedStringResource
    let subtitle: LocalizedStringResource

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.system(size: 32, weight: .light))
                .foregroundStyle(.secondary)

            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.primary)

            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)
        }
        .padding()
    }
}
