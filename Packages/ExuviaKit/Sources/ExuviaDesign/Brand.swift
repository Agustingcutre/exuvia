import SwiftUI

/// The EXUVIA symbol: a shed shell, split open, and the new form rising out of it.
///
/// Geometry: a vesica (pointed oval) drawn as two arcs. The right arc is
/// shorter, leaving an opening at the top — the "exuvia" left behind. A seed
/// (circle) has emerged above the opening, slightly offset: transformation,
/// growth and metamorphosis in one gesture.
public struct ExuviaShell: Shape {
    public init() {}

    public func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        let s = min(w, h)
        let cx = rect.midX
        let top = CGPoint(x: cx, y: rect.midY - s * 0.28)
        let bottom = CGPoint(x: cx, y: rect.midY + s * 0.46)
        var p = Path()
        // Left wall of the shell: full height.
        p.move(to: top)
        p.addCurve(to: bottom,
                   control1: CGPoint(x: cx - s * 0.46, y: top.y + s * 0.12),
                   control2: CGPoint(x: cx - s * 0.40, y: bottom.y - s * 0.12))
        // Right wall: stops short, leaving the shell open.
        p.move(to: bottom)
        p.addCurve(to: CGPoint(x: cx + s * 0.27, y: rect.midY - s * 0.02),
                   control1: CGPoint(x: cx + s * 0.30, y: bottom.y - s * 0.10),
                   control2: CGPoint(x: cx + s * 0.34, y: rect.midY + s * 0.16))
        // Inner growth line (the new form's stem).
        p.move(to: CGPoint(x: cx, y: bottom.y - s * 0.12))
        p.addCurve(to: CGPoint(x: cx + s * 0.07, y: rect.midY - s * 0.30),
                   control1: CGPoint(x: cx - s * 0.06, y: rect.midY + s * 0.12),
                   control2: CGPoint(x: cx + s * 0.10, y: rect.midY - s * 0.10))
        return p
    }
}

public struct ExuviaSeed: Shape {
    public init() {}
    public func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height)
        let r = s * 0.085
        let c = CGPoint(x: rect.midX + s * 0.13, y: rect.midY - s * 0.40)
        return Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
    }
}

/// The full mark, composable at any size.
public struct ExuviaMark: View {
    var lineColor: Color?
    var seedColor: Color
    var lineWidthRatio: CGFloat
    @Environment(\.colorScheme) private var scheme

    /// `lineColor` nil adapts to the color scheme (Bone on dark, Obsidian on light).
    public init(lineColor: Color? = nil, seedColor: Color = Palette.growth, lineWidthRatio: CGFloat = 0.045) {
        self.lineColor = lineColor
        self.seedColor = seedColor
        self.lineWidthRatio = lineWidthRatio
    }

    public var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            ZStack {
                ExuviaShell()
                    .stroke(lineColor ?? (scheme == .dark ? Palette.bone : Palette.obsidian), style: StrokeStyle(lineWidth: max(1, s * lineWidthRatio), lineCap: .round, lineJoin: .round))
                ExuviaSeed().fill(scheme == .light && seedColor == Palette.growth ? Palette.growth600 : seedColor)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// The wordmark: widely tracked, light letterforms with the mark as a prefix.
public struct Wordmark: View {
    var size: CGFloat
    var showsMark: Bool
    @Environment(\.colorScheme) private var scheme

    public init(size: CGFloat = 18, showsMark: Bool = false) {
        self.size = size
        self.showsMark = showsMark
    }

    public var body: some View {
        HStack(spacing: size * 0.55) {
            if showsMark {
                ExuviaMark(lineColor: Palette.ink.color(scheme), seedColor: Palette.accent.color(scheme))
                    .frame(width: size * 1.4, height: size * 1.4)
            }
            Text("EXUVIA")
                .font(.system(size: size, weight: .light, design: .default))
                .tracking(size * 0.62)
                .foregroundStyle(Palette.ink)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("EXUVIA")
    }
}

/// App icon artwork (rendered to 1024×1024 PNG by the snapshot tool).
public struct AppIconArtwork: View {
    public init() {}
    public var body: some View {
        ZStack {
            Palette.obsidian
            RadialGradient(colors: [Palette.forest400.opacity(0.95), Palette.obsidian.opacity(0)], center: UnitPoint(x: 0.5, y: 0.62), startRadius: 10, endRadius: 560)
            // Faint growth rings behind the mark.
            ForEach(0..<5) { i in
                Circle()
                    .stroke(Palette.bone.opacity(0.05 - Double(i) * 0.008), lineWidth: 2)
                    .frame(width: 380 + CGFloat(i) * 120, height: 380 + CGFloat(i) * 120)
                    .offset(y: 40)
            }
            ExuviaMark(lineColor: Palette.bone, seedColor: Palette.growth, lineWidthRatio: 0.05)
                .frame(width: 600, height: 600)
                .offset(y: 30)
        }
        .frame(width: 1024, height: 1024)
    }
}
