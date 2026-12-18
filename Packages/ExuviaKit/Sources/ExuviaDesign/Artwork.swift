import SwiftUI
import ExuviaCore

// MARK: - Category glyphs (original iconography)

/// Custom line glyphs for each category. Drawn, not emoji, not stock icons.
public struct CategoryGlyph: View {
    let category: ActivityCategory
    var lineWidth: CGFloat
    public init(_ category: ActivityCategory, lineWidth: CGFloat = 1.4) {
        self.category = category
        self.lineWidth = lineWidth
    }
    public var body: some View {
        GlyphShape(category: category)
            .stroke(style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
            .aspectRatio(1, contentMode: .fit)
            .accessibilityHidden(true)
    }
}

struct GlyphShape: Shape {
    let category: ActivityCategory
    func path(in r: CGRect) -> Path {
        let s = min(r.width, r.height)
        let o = CGPoint(x: r.midX - s / 2, y: r.midY - s / 2)
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: o.x + x * s, y: o.y + y * s) }
        var path = Path()
        switch category {
        case .mobility:
            // An unfolding spiral: range of motion.
            var first = true
            for i in 0...60 {
                let t = Double(i) / 60
                let a = t * 3.4 * .pi
                let rr = 0.06 + 0.36 * t
                let pt = p(0.5 + cos(a) * rr, 0.5 + sin(a) * rr)
                if first { path.move(to: pt); first = false } else { path.addLine(to: pt) }
            }
        case .training:
            // Three rising strokes: load, progression, strength.
            for (i, h) in [0.28, 0.46, 0.64].enumerated() {
                let x = 0.26 + CGFloat(i) * 0.24
                path.move(to: p(x, 0.82)); path.addLine(to: p(x, 0.82 - h))
            }
            path.move(to: p(0.14, 0.82)); path.addLine(to: p(0.86, 0.82))
        case .yoga:
            // Lotus of three arcs.
            path.move(to: p(0.5, 0.78)); path.addQuadCurve(to: p(0.5, 0.2), control: p(0.24, 0.5))
            path.addQuadCurve(to: p(0.5, 0.78), control: p(0.76, 0.5))
            path.move(to: p(0.5, 0.78)); path.addQuadCurve(to: p(0.12, 0.42), control: p(0.18, 0.74))
            path.move(to: p(0.5, 0.78)); path.addQuadCurve(to: p(0.88, 0.42), control: p(0.82, 0.74))
        case .mind:
            // Concentric attention rings with a center point.
            for rr in [0.12, 0.25, 0.38] {
                path.addEllipse(in: CGRect(x: o.x + (0.5 - rr) * s, y: o.y + (0.5 - rr) * s, width: rr * 2 * s, height: rr * 2 * s))
            }
        case .outdoor:
            // Horizon and a low sun.
            path.move(to: p(0.1, 0.64)); path.addLine(to: p(0.9, 0.64))
            path.addArc(center: p(0.5, 0.64), radius: 0.22 * s, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
            path.move(to: p(0.22, 0.78)); path.addLine(to: p(0.78, 0.78))
        case .life:
            // An open book / open hand: two pages meeting at a spine.
            path.move(to: p(0.5, 0.3)); path.addQuadCurve(to: p(0.12, 0.3), control: p(0.3, 0.2))
            path.addLine(to: p(0.12, 0.76)); path.addQuadCurve(to: p(0.5, 0.78), control: p(0.3, 0.68))
            path.addLine(to: p(0.5, 0.3)); path.addQuadCurve(to: p(0.88, 0.3), control: p(0.7, 0.2))
            path.addLine(to: p(0.88, 0.76)); path.addQuadCurve(to: p(0.5, 0.78), control: p(0.7, 0.68))
        }
        return path
    }
}

/// Glyph for OFFLINE modes, reusing the category vocabulary.
public struct OfflineModeGlyph: View {
    let mode: OfflineModeKind
    public init(_ mode: OfflineModeKind) { self.mode = mode }
    public var body: some View {
        Group {
            switch mode {
            case .focus: FocusGlyph().stroke(style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
            case .mind: CategoryGlyph(.mind)
            case .body: CategoryGlyph(.training)
            case .social: SocialGlyph().stroke(style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
            case .nature: CategoryGlyph(.outdoor)
            case .create: CategoryGlyph(.life)
            case .sleep: MoonGlyph().stroke(style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
            case .custom: ExuviaShell().stroke(style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// Two chambers and a narrow waist: a daily allowance of time.
public struct HourglassGlyph: View {
    public init() {}
    public var body: some View {
        HourglassShape().stroke(style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
            .aspectRatio(1, contentMode: .fit)
            .accessibilityHidden(true)
    }
}

struct HourglassShape: Shape {
    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height)
        let x0 = rect.midX - s * 0.3, x1 = rect.midX + s * 0.3
        let top = rect.midY - s * 0.42, bottom = rect.midY + s * 0.42
        var p = Path()
        p.move(to: CGPoint(x: x0 - s * 0.06, y: top)); p.addLine(to: CGPoint(x: x1 + s * 0.06, y: top))
        p.move(to: CGPoint(x: x0 - s * 0.06, y: bottom)); p.addLine(to: CGPoint(x: x1 + s * 0.06, y: bottom))
        p.move(to: CGPoint(x: x0, y: top))
        p.addQuadCurve(to: CGPoint(x: rect.midX - s * 0.04, y: rect.midY), control: CGPoint(x: x0, y: rect.midY - s * 0.12))
        p.addQuadCurve(to: CGPoint(x: x0, y: bottom), control: CGPoint(x: x0, y: rect.midY + s * 0.12))
        p.move(to: CGPoint(x: x1, y: top))
        p.addQuadCurve(to: CGPoint(x: rect.midX + s * 0.04, y: rect.midY), control: CGPoint(x: x1, y: rect.midY - s * 0.12))
        p.addQuadCurve(to: CGPoint(x: x1, y: bottom), control: CGPoint(x: x1, y: rect.midY + s * 0.12))
        // A little sand settled in the lower chamber.
        p.move(to: CGPoint(x: rect.midX - s * 0.16, y: bottom - s * 0.04))
        p.addQuadCurve(to: CGPoint(x: rect.midX + s * 0.16, y: bottom - s * 0.04), control: CGPoint(x: rect.midX, y: bottom - s * 0.2))
        return p
    }
}

/// A ring around a single point: one thing at a time.
struct FocusGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) / 2
        var p = Path()
        p.addEllipse(in: CGRect(x: c.x - r * 0.82, y: c.y - r * 0.82, width: r * 1.64, height: r * 1.64))
        p.addEllipse(in: CGRect(x: c.x - r * 0.14, y: c.y - r * 0.14, width: r * 0.28, height: r * 0.28))
        for k in 0..<4 {
            let a = CGFloat(k) * .pi / 2
            let ca: CGFloat = cos(a), sa: CGFloat = sin(a)
            p.move(to: CGPoint(x: c.x + ca * r * 0.82, y: c.y + sa * r * 0.82))
            p.addLine(to: CGPoint(x: c.x + ca * r, y: c.y + sa * r))
        }
        return p
    }
}

struct SocialGlyph: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let s = min(r.width, r.height)
        for (dx, rr) in [(-0.14, 0.2), (0.14, 0.2)] {
            p.addEllipse(in: CGRect(x: r.midX + dx * s - rr * s, y: r.midY - rr * s, width: rr * 2 * s, height: rr * 2 * s))
        }
        return p
    }
}

struct MoonGlyph: Shape {
    func path(in r: CGRect) -> Path {
        let s = min(r.width, r.height)
        var p = Path()
        p.addArc(center: CGPoint(x: r.midX, y: r.midY), radius: s * 0.34, startAngle: .degrees(50), endAngle: .degrees(310), clockwise: false)
        p.addQuadCurve(to: CGPoint(x: r.midX + s * 0.34 * cos(50 * .pi / 180), y: r.midY + s * 0.34 * sin(50 * .pi / 180)),
                       control: CGPoint(x: r.midX - s * 0.05, y: r.midY))
        return p
    }
}

// MARK: - Generative cover art

/// Editorial cover for an activity: an abstract, seeded composition in the
/// category hue. It is explicitly decorative — never presented as a technical
/// demonstration of a movement.
public struct CoverArt: View {
    let category: ActivityCategory
    let seed: Int
    var showsGlyph: Bool
    @Environment(\.colorScheme) private var scheme

    public init(category: ActivityCategory, seed: Int, showsGlyph: Bool = true) {
        self.category = category
        self.seed = seed
        self.showsGlyph = showsGlyph
    }

    public var body: some View {
        Canvas { context, size in
            draw(in: &context, size: size)
        }
        .overlay(alignment: .topTrailing) {
            if showsGlyph {
                CategoryGlyph(category, lineWidth: 1.2)
                    .foregroundStyle(category.hue)
                    .frame(width: 26, height: 26)
                    .padding(Space.m)
            }
        }
        .accessibilityHidden(true)
    }

    // Outside the Canvas closure to keep type-checking fast on newer compilers.
    private func draw(in context: inout GraphicsContext, size: CGSize) {
        var rng = SplitMix64(seed: UInt64(truncatingIfNeeded: seed &* 2654435761 &+ category.rawValue.hashStable))
        let hue = category.hue
        let dark = scheme == .dark
        let base = dark ? Palette.obsidian700 : Palette.bone50
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(base))
        let cx = size.width * (0.35 + rng.unit() * 0.4)
        let cy = size.height * (0.3 + rng.unit() * 0.45)
        let R = max(size.width, size.height) * (0.42 + rng.unit() * 0.2)
        context.fill(Path(ellipseIn: CGRect(x: cx - R, y: cy - R, width: R * 2, height: R * 2)),
                     with: .radialGradient(Gradient(colors: [hue.opacity(dark ? 0.55 : 0.6), hue.opacity(0)]), center: CGPoint(x: cx, y: cy), startRadius: 0, endRadius: R))
        // Contour lines — topographic, like a body in motion.
        let lines = 9 + Int(rng.next() % 6)
        let phase = rng.unit() * .pi * 2
        let h2 = 0.08 + rng.unit() * 0.1, h3 = 0.04 + rng.unit() * 0.08
        for i in 0..<lines {
            let f = Double(i + 1) / Double(lines)
            var path = Path()
            for k in 0...120 {
                let a = Double(k) / 120 * 2 * .pi
                let rr = R * 0.95 * f * (1 + h2 * sin(2 * a + phase + f * 1.4) + h3 * sin(3 * a - phase * 0.7))
                let pt = CGPoint(x: cx + cos(a) * rr, y: cy + sin(a) * rr * 0.9)
                k == 0 ? path.move(to: pt) : path.addLine(to: pt)
            }
            path.closeSubpath()
            context.stroke(path, with: .color((dark ? Palette.bone : Palette.obsidian).opacity(0.05 + 0.1 * (1 - f))), lineWidth: 0.8)
        }
        // Grain.
        for _ in 0..<160 {
            let x = rng.unit() * size.width, y = rng.unit() * size.height
            context.fill(Path(CGRect(x: x, y: y, width: 1, height: 1)), with: .color((dark ? Color.white : Color.black).opacity(0.05)))
        }
    }
}

extension String {
    /// Stable (process-independent) hash for seeding artwork.
    var hashStable: Int {
        var h: UInt64 = 1469598103934665603
        for b in utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        return Int(truncatingIfNeeded: h >> 1)
    }
}

// MARK: - Breathing orb (OFFLINE & mind sessions)

/// Slow concentric breathing form. 5.5 breaths per minute by default.
public struct BreathingOrb: View {
    var progress: Double
    var tint: Color?
    var breathsPerMinute: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @Environment(\.exStaticRendering) private var isStatic

    var showsCore: Bool

    public init(progress: Double, tint: Color? = nil, breathsPerMinute: Double = 5.5, showsCore: Bool = true) {
        self.showsCore = showsCore
        self.progress = progress
        self.tint = tint
        self.breathsPerMinute = breathsPerMinute
    }

    public var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { ctx in
            // Snapshots use a fixed instant so renders are comparable between runs.
            let t: Double = reduceMotion ? 0 : (isStatic ? 2.0 : ctx.date.timeIntervalSinceReferenceDate)
            Canvas { context, size in
                draw(in: &context, size: size, t: t)
            }
        }
        .accessibilityHidden(true)
    }

    // Kept out of the view builder: as one closure expression it exceeded the
    // type-checker time limit on Swift 6.1 (Xcode 16.4).
    private func draw(in context: inout GraphicsContext, size: CGSize, t: Double) {
        let c = CGPoint(x: size.width / 2, y: size.height / 2)
        let R = min(size.width, size.height) / 2
        let period = 60 / breathsPerMinute
        let b = 0.5 + 0.5 * sin(t * 2 * .pi / period)
        let ink = scheme == .dark ? Palette.bone : Palette.obsidian
        // Growth green is too pale on Bone: light mode uses the deep forest accent.
        let tint = self.tint ?? (scheme == .dark ? Palette.growth : Palette.growth600)
        let layerOpacity = scheme == .dark ? 0.5 : 0.8
        // Progress ring as a ring of 120 fine ticks.
        for i in 0..<120 {
            let f = Double(i) / 120
            // Explicit CGFloat throughout: Swift 6.1 finds `cos(Double) * CGFloat` ambiguous here.
            let a = CGFloat(f * 2 * .pi - .pi / 2)
            let inner: CGFloat = R * 0.94
            let outer: CGFloat = R * (i % 10 == 0 ? 1.0 : 0.975)
            let ca: CGFloat = cos(a), sa: CGFloat = sin(a)
            var tick = Path()
            tick.move(to: CGPoint(x: c.x + ca * inner, y: c.y + sa * inner))
            tick.addLine(to: CGPoint(x: c.x + ca * outer, y: c.y + sa * outer))
            context.stroke(tick, with: .color(f <= progress ? tint : ink.opacity(0.16)), lineWidth: i % 10 == 0 ? 1.6 : 1)
        }
        for layer in 0..<6 {
            let f = Double(layer) / 6
            let rr = R * (0.38 + 0.36 * b * (1 - f * 0.4)) * (1 - f * 0.12)
            var path = Path()
            for k in 0...140 {
                let a = Double(k) / 140 * 2 * .pi
                let wobble = 1 + 0.02 * sin(3 * a + t * 0.3 + Double(layer))
                let pt = CGPoint(x: c.x + cos(a) * rr * wobble, y: c.y + sin(a) * rr * wobble)
                k == 0 ? path.move(to: pt) : path.addLine(to: pt)
            }
            path.closeSubpath()
            context.stroke(path, with: .color(tint.opacity(layerOpacity - f * 0.07)), lineWidth: 0.9)
        }
        guard showsCore else { return }
        let core = R * (0.08 + 0.03 * b)
        context.fill(Path(ellipseIn: CGRect(x: c.x - core, y: c.y - core, width: core * 2, height: core * 2)), with: .color(tint))
    }
}

// MARK: - Time ribbon (original data visualization)

/// A day drawn as a horizontal ribbon from 00:00 to 24:00, with each consciously
/// used interval as a mark coloured by bucket. Shows *when* time was reclaimed.
public struct TimeRibbon: View {
    public struct Mark: Identifiable, Sendable {
        public let id = UUID()
        public var start: Double // 0...1 of the day
        public var end: Double
        public var bucket: TimeBankBucket
        public var withOffline: Bool
        public init(start: Double, end: Double, bucket: TimeBankBucket, withOffline: Bool) {
            self.start = start
            self.end = end
            self.bucket = bucket
            self.withOffline = withOffline
        }
    }
    let marks: [Mark]
    let nowFraction: Double?
    public init(marks: [Mark], nowFraction: Double?) {
        self.marks = marks
        self.nowFraction = nowFraction
    }
    public var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack(alignment: .leading) {
                ForEach(0..<25) { hour in
                    Rectangle().fill(Palette.hairline)
                        .frame(width: 1, height: hour % 6 == 0 ? h : h * 0.3)
                        .offset(x: w * CGFloat(hour) / 24, y: hour % 6 == 0 ? 0 : h * 0.35)
                }
                ForEach(marks) { mark in
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(mark.bucket.hue)
                        .frame(width: max(3, w * CGFloat(mark.end - mark.start)), height: mark.withOffline ? h * 0.7 : h * 0.46)
                        .offset(x: w * CGFloat(mark.start))
                }
                if let nowFraction {
                    Circle().fill(Palette.ink).frame(width: 5, height: 5).offset(x: w * CGFloat(nowFraction) - 2.5, y: h * 0.5 + 6)
                }
            }
            .frame(height: h)
        }
        .accessibilityHidden(true)
    }
}
