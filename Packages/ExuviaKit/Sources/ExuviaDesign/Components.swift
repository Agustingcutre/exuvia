import SwiftUI
import ExuviaCore

// MARK: - Buttons

public enum ExButtonKind: Sendable { case primary, secondary, quiet, destructive }

/// The single button style of EXUVIA. Tall, calm capsules; one primary per screen.
public struct ExButtonStyle: ButtonStyle {
    let kind: ExButtonKind
    let fullWidth: Bool
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(_ kind: ExButtonKind = .primary, fullWidth: Bool = true) {
        self.kind = kind
        self.fullWidth = fullWidth
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .textStyle(.button)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: kind == .quiet ? minimumTapTarget : 56)
            .padding(.horizontal, kind == .quiet ? Space.s : Space.l)
            .foregroundStyle(foreground)
            .background {
                switch kind {
                case .primary:
                    Capsule().fill(Palette.accentFill)
                case .secondary:
                    Capsule().strokeBorder(Palette.hairlineStrong, lineWidth: 1)
                        .background(Capsule().fill(Palette.surface.opacity(0.6)))
                case .destructive:
                    Capsule().strokeBorder(Palette.danger, lineWidth: 1)
                case .quiet:
                    EmptyView()
                }
            }
            .contentShape(Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.82 : 1) : 0.38)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.975 : 1)
            .animation(Motion.snappy, value: configuration.isPressed)
    }

    private var foreground: Adaptive {
        switch kind {
        case .primary: return Palette.onAccent
        case .secondary: return Palette.ink
        case .quiet: return Palette.accent
        case .destructive: return Palette.danger
        }
    }
}

extension ButtonStyle where Self == ExButtonStyle {
    public static var exPrimary: ExButtonStyle { ExButtonStyle(.primary) }
    public static var exSecondary: ExButtonStyle { ExButtonStyle(.secondary) }
    public static var exQuiet: ExButtonStyle { ExButtonStyle(.quiet, fullWidth: false) }
    public static var exDestructive: ExButtonStyle { ExButtonStyle(.destructive) }
}

/// Round icon button (close, pause, options). Always 44pt+ hit area.
public struct IconButton: View {
    let systemName: String
    let label: String
    let size: CGFloat
    let filled: Bool
    let action: () -> Void

    public init(_ systemName: String, label: String, size: CGFloat = 44, filled: Bool = false, action: @escaping () -> Void) {
        self.systemName = systemName
        self.label = label
        self.size = size
        self.filled = filled
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size * 0.36, weight: .medium))
                .frame(width: size, height: size)
                .foregroundStyle(filled ? Palette.onAccent : Palette.ink)
                .background(Circle().fill(filled ? AnyShapeStyle(Palette.accentFill) : AnyShapeStyle(Palette.surface)))
                .overlay(Circle().strokeBorder(Palette.hairline, lineWidth: filled ? 0 : 1))
        }
        .buttonStyle(.plain)
        .frame(minWidth: minimumTapTarget, minHeight: minimumTapTarget)
        .accessibilityLabel(label)
    }
}

// MARK: - Chips

public struct Chip: View {
    let title: String
    let isSelected: Bool
    let systemImage: String?
    let action: () -> Void

    public init(_ title: String, isSelected: Bool, systemImage: String? = nil, action: @escaping () -> Void) {
        self.title = title
        self.isSelected = isSelected
        self.systemImage = systemImage
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: Space.xs) {
                if let systemImage { Image(systemName: systemImage).font(.system(size: 13, weight: .medium)) }
                Text(title).textStyle(.callout)
            }
            .padding(.horizontal, Space.m)
            .frame(minHeight: minimumTapTarget)
            .foregroundStyle(isSelected ? Palette.onAccent : Palette.ink)
            .background(Capsule().fill(isSelected ? AnyShapeStyle(Palette.accentFill) : AnyShapeStyle(Color.clear)))
            .overlay(Capsule().strokeBorder(isSelected ? AnyShapeStyle(Color.clear) : AnyShapeStyle(Palette.hairlineStrong), lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

/// Wrapping layout for chips.
public struct FlowLayout: Layout {
    var spacing: CGFloat
    public init(spacing: CGFloat = Space.xs) { self.spacing = spacing }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 360
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > width && x > 0 { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: width, height: y + rowHeight)
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX && x > bounds.minX { x = bounds.minX; y += rowHeight + spacing; rowHeight = 0 }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

// MARK: - Tick slider

/// A calm, tactile slider with ticks — used for time values. Fully adjustable
/// with VoiceOver (swipe up/down).
public struct TickSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let majorEvery: Int
    let accessibilityLabel: String
    let accessibilityValue: (Double) -> String
    var onStep: (() -> Void)?

    public init(value: Binding<Double>, range: ClosedRange<Double>, step: Double, majorEvery: Int = 4, accessibilityLabel: String, accessibilityValue: @escaping (Double) -> String, onStep: (() -> Void)? = nil) {
        _value = value
        self.range = range
        self.step = step
        self.majorEvery = majorEvery
        self.accessibilityLabel = accessibilityLabel
        self.accessibilityValue = accessibilityValue
        self.onStep = onStep
    }

    public var body: some View {
        GeometryReader { geo in
            let count = Int((range.upperBound - range.lowerBound) / step)
            let fraction = (value - range.lowerBound) / (range.upperBound - range.lowerBound)
            ZStack(alignment: .leading) {
                HStack(alignment: .center, spacing: 0) {
                    ForEach(0...count, id: \.self) { i in
                        let isMajor = i % majorEvery == 0
                        let active = Double(i) / Double(max(1, count)) <= fraction + 0.0001
                        Capsule()
                            .fill(active ? AnyShapeStyle(Palette.accent) : AnyShapeStyle(Palette.hairlineStrong))
                            .frame(width: isMajor ? 2 : 1.2, height: isMajor ? 26 : 14)
                        if i < count { Spacer(minLength: 0) }
                    }
                }
                Circle()
                    .fill(Palette.accentFill)
                    .frame(width: 22, height: 22)
                    .shadow(color: .black.opacity(0.25), radius: 6, y: 2)
                    .offset(x: CGFloat(fraction) * (geo.size.width - 22))
            }
            .frame(height: 44)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { g in
                let f = min(1, max(0, g.location.x / geo.size.width))
                let raw = range.lowerBound + f * (range.upperBound - range.lowerBound)
                let stepped = (raw / step).rounded() * step
                let clamped = min(range.upperBound, max(range.lowerBound, stepped))
                if clamped != value { value = clamped; onStep?() }
            })
        }
        .frame(height: 44)
        .accessibilityElement()
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(accessibilityValue(value))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: value = min(range.upperBound, value + step)
            case .decrement: value = max(range.lowerBound, value - step)
            @unknown default: break
            }
        }
    }
}

// MARK: - Progress

public struct ProgressArc: View {
    let progress: Double
    let lineWidth: CGFloat
    let color: Adaptive
    public init(progress: Double, lineWidth: CGFloat = 2, color: Adaptive = Palette.accent) {
        self.progress = progress
        self.lineWidth = lineWidth
        self.color = color
    }
    public var body: some View {
        ZStack {
            Circle().stroke(Palette.hairline, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(1, progress)))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .accessibilityHidden(true)
    }
}

public struct ProgressLine: View {
    let progress: Double
    var height: CGFloat = 2
    public init(progress: Double, height: CGFloat = 2) {
        self.progress = progress
        self.height = height
    }
    public var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.hairline)
                Capsule().fill(Palette.accent).frame(width: max(height, geo.size.width * min(1, max(0, progress))))
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// Segmented progress used in the player (one segment per exercise).
public struct SegmentedProgress: View {
    let total: Int
    let completed: Int
    let current: Double
    public init(total: Int, completed: Int, current: Double) {
        self.total = total
        self.completed = completed
        self.current = current
    }
    public var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<max(1, total), id: \.self) { i in
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Palette.hairlineStrong)
                        if i < completed {
                            Capsule().fill(Palette.accent)
                        } else if i == completed {
                            Capsule().fill(Palette.accent).frame(width: geo.size.width * min(1, max(0, current)))
                        }
                    }
                }
                .frame(height: 3)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Section header

public struct SectionHeader: View {
    let eyebrow: String?
    let title: String
    let trailing: String?
    let action: (() -> Void)?

    public init(eyebrow: String? = nil, title: String, trailing: String? = nil, action: (() -> Void)? = nil) {
        self.eyebrow = eyebrow
        self.title = title
        self.trailing = trailing
        self.action = action
    }

    public var body: some View {
        HStack(alignment: .lastTextBaseline) {
            VStack(alignment: .leading, spacing: Space.xxs) {
                if let eyebrow { Eyebrow(eyebrow) }
                Text(title).textStyle(.title).foregroundStyle(Palette.ink)
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer()
            if let trailing, let action {
                Button(trailing, action: action).buttonStyle(.exQuiet)
            }
        }
    }
}

/// A thin rule with generous spacing; EXUVIA separates with space and lines, not boxes.
public struct Rule: View {
    public init() {}
    public var body: some View {
        Rectangle().fill(Palette.hairline).frame(height: 1).accessibilityHidden(true)
    }
}

// MARK: - States

public struct EmptyStateView: View {
    let title: String
    let message: String
    let actionTitle: String?
    let action: (() -> Void)?

    public init(title: String, message: String, actionTitle: String? = nil, action: (() -> Void)? = nil) {
        self.title = title
        self.message = message
        self.actionTitle = actionTitle
        self.action = action
    }

    public var body: some View {
        VStack(spacing: Space.m) {
            ExuviaMark(lineColor: Palette.ash, seedColor: Palette.growth.opacity(0.7))
                .frame(width: 44, height: 44)
            Text(title).textStyle(.title).foregroundStyle(Palette.ink).multilineTextAlignment(.center)
            Text(message).textStyle(.callout).foregroundStyle(Palette.inkSecondary).multilineTextAlignment(.center)
            if let actionTitle, let action {
                Button(actionTitle, action: action).buttonStyle(ExButtonStyle(.secondary, fullWidth: false)).padding(.top, Space.xs)
            }
        }
        .padding(Space.xl)
        .frame(maxWidth: .infinity)
    }
}

public struct ErrorStateView: View {
    let title: String
    let message: String
    let retryTitle: String
    let retry: () -> Void

    public init(title: String, message: String, retryTitle: String, retry: @escaping () -> Void) {
        self.title = title
        self.message = message
        self.retryTitle = retryTitle
        self.retry = retry
    }

    public var body: some View {
        VStack(spacing: Space.m) {
            Image(systemName: "exclamationmark.circle").font(.system(size: 28, weight: .light)).foregroundStyle(Palette.warning)
            Text(title).textStyle(.headline).foregroundStyle(Palette.ink)
            Text(message).textStyle(.callout).foregroundStyle(Palette.inkSecondary).multilineTextAlignment(.center)
            Button(retryTitle, action: retry).buttonStyle(ExButtonStyle(.secondary, fullWidth: false))
        }
        .padding(Space.xl)
        .accessibilityElement(children: .combine)
    }
}

/// Organic loading indicator: a slowly breathing seed.
public struct LoadingSeed: View {
    @State private var on = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    public init() {}
    public var body: some View {
        ZStack {
            Circle().stroke(Palette.hairlineStrong, lineWidth: 1).frame(width: 36, height: 36).scaleEffect(on ? 1.25 : 0.9).opacity(on ? 0 : 1)
            Circle().fill(Palette.accent).frame(width: 10, height: 10).scaleEffect(on ? 1.1 : 0.8)
        }
        .onAppear { if !reduceMotion { withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: false)) { on = true } } }
        .accessibilityLabel("Loading")
    }
}

/// Labelled notice for provisional states (e.g. content pending professional review).
public struct NoticeBanner: View {
    let systemImage: String
    let text: String
    let tone: Adaptive
    public init(systemImage: String = "info.circle", text: String, tone: Adaptive = Palette.inkSecondary) {
        self.systemImage = systemImage
        self.text = text
        self.tone = tone
    }
    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.xs) {
            Image(systemName: systemImage).font(.system(size: 12, weight: .semibold))
            Text(text).textStyle(.caption)
        }
        .foregroundStyle(tone)
        .padding(.vertical, Space.xs)
        .padding(.horizontal, Space.s)
        .background(RoundedRectangle(cornerRadius: Radius.s, style: .continuous).strokeBorder(Palette.hairline, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Screen chrome

extension View {
    /// Standard screen background with a barely-there forest glow at the top.
    public func exScreenBackground() -> some View {
        background {
            ZStack(alignment: .top) {
                Rectangle().fill(Palette.background)
                RadialGradient(colors: [Palette.forest.opacity(0.55), .clear], center: .top, startRadius: 0, endRadius: 520)
                    .frame(height: 520)
                    .opacity(0.9)
                    .modifier(DarkOnly())
            }
            .ignoresSafeArea()
        }
    }

    /// Hides the navigation bar on iOS; no-op elsewhere (snapshot builds).
    @ViewBuilder public func exHideNavigationBar() -> some View {
        #if os(iOS)
        self.toolbar(.hidden, for: .navigationBar)
        #else
        self
        #endif
    }

    /// Presents full screen on iOS, as a sheet elsewhere.
    @ViewBuilder public func exFullScreenCover<Item: Identifiable, Content: View>(item: Binding<Item?>, @ViewBuilder content: @escaping (Item) -> Content) -> some View {
        #if os(iOS)
        self.fullScreenCover(item: item, content: content)
        #else
        self.sheet(item: item, content: content)
        #endif
    }

    @ViewBuilder public func exFullScreenCover<Content: View>(isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> Content) -> some View {
        #if os(iOS)
        self.fullScreenCover(isPresented: isPresented, content: content)
        #else
        self.sheet(isPresented: isPresented, content: content)
        #endif
    }
}

private struct DarkOnly: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        content.opacity(scheme == .dark ? 1 : 0)
    }
}
