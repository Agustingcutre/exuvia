import SwiftUI

// MARK: - Static rendering

private struct StaticRenderingKey: EnvironmentKey {
    static let defaultValue = false
}

public extension EnvironmentValues {
    /// True when a screen is rendered to an image (snapshot audits, share cards).
    /// Containers backed by native platform views (scroll views, text fields)
    /// cannot be drawn by `ImageRenderer`, so they fall back to plain stacks.
    /// Never set in the running app.
    var exStaticRendering: Bool {
        get { self[StaticRenderingKey.self] }
        set { self[StaticRenderingKey.self] = newValue }
    }
}

/// `ScrollView` that degrades to a clipped stack under static rendering.
public struct ExScrollView<Content: View>: View {
    let axis: Axis
    let content: Content
    @Environment(\.exStaticRendering) private var isStatic

    public init(_ axis: Axis = .vertical, @ViewBuilder content: () -> Content) {
        self.axis = axis
        self.content = content()
    }

    public var body: some View {
        if isStatic {
            if axis == .horizontal {
                content
                    .fixedSize(horizontal: true, vertical: false)
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                    .clipped()
            } else {
                content
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)
                    .clipped()
            }
        } else {
            ScrollView(axis == .horizontal ? .horizontal : .vertical) { content }
                .scrollIndicators(.hidden)
        }
    }
}

// MARK: - Segmented control

/// Brand segmented control: two to four short options on a hairline capsule.
public struct ExSegmented<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [(Value, String)]

    public init(selection: Binding<Value>, options: [(Value, String)]) {
        _selection = selection
        self.options = options
    }

    public var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                let selected = option.0 == selection
                Button { selection = option.0 } label: {
                    Text(option.1)
                        .scaledFont(size: 13, weight: .semibold, relativeTo: .footnote, maxScale: 1.8)
                        .lineLimit(1)
                        .foregroundStyle(selected ? Palette.onAccent : Palette.inkSecondary)
                        .frame(maxWidth: .infinity, minHeight: 32)
                        .background(Capsule().fill(selected ? AnyShapeStyle(Palette.accentFill) : AnyShapeStyle(Color.clear)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
            }
        }
        .padding(3)
        .background(Capsule().strokeBorder(Palette.hairlineStrong, lineWidth: 1))
    }
}

// MARK: - Text field

/// Text field that renders its value or placeholder as text under static rendering.
public struct ExTextField: View {
    let placeholder: String
    @Binding var text: String
    let multiline: Bool
    @Environment(\.exStaticRendering) private var isStatic

    public init(_ placeholder: String, text: Binding<String>, multiline: Bool = false) {
        self.placeholder = placeholder
        _text = text
        self.multiline = multiline
    }

    public var body: some View {
        if isStatic {
            Text(text.isEmpty ? placeholder : text)
                .foregroundStyle(text.isEmpty ? AnyShapeStyle(Palette.inkTertiary) : AnyShapeStyle(Palette.ink))
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(minHeight: multiline ? 72 : nil, alignment: .topLeading)
        } else if multiline {
            TextField(placeholder, text: $text, axis: .vertical).lineLimit(3...6)
        } else {
            TextField(placeholder, text: $text)
        }
    }
}
