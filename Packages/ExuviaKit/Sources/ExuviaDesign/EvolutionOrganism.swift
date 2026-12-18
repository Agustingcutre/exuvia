import SwiftUI
import ExuviaCore

/// Inputs to the generative organism. Derived from `EvolutionState`, so the
/// artwork is a deterministic function of the user's real progress.
public struct OrganismParameters: Equatable, Sendable {
    public var stage: EvolutionStage
    public var stageProgress: Double
    public var balance: [DimensionKind: Double]
    public var vitality: Double
    public var seed: UInt64

    public init(stage: EvolutionStage, stageProgress: Double, balance: [DimensionKind: Double], vitality: Double, seed: UInt64) {
        self.stage = stage
        self.stageProgress = stageProgress
        self.balance = balance
        self.vitality = vitality
        self.seed = seed
    }

    public init(_ state: EvolutionState) {
        self.init(stage: state.stage, stageProgress: state.stageProgress, balance: state.balance, vitality: max(0.35, state.vitality), seed: state.seed)
    }

    /// Continuous complexity 0...5 combining stage and progress within it.
    public var complexity: Double { Double(stage.rawValue) + min(1, max(0, stageProgress)) * 0.95 }

    public static let preview = OrganismParameters(stage: .growth, stageProgress: 0.4, balance: [.body: 0.4, .mind: 0.3, .disconnect: 0.2, .life: 0.1], vitality: 0.8, seed: 7)
}

/// A living digital sculpture: the EVOLUTION entity.
///
/// Not an avatar, not a mascot. Contour membranes, filaments, a shed shell and
/// spores are drawn procedurally in `Canvas` and animated with `TimelineView`.
/// Reduce Motion renders a still frame.
public struct EvolutionOrganism: View {
    let parameters: OrganismParameters
    let animated: Bool
    let fixedTime: Double?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @Environment(\.exStaticRendering) private var isStatic

    public init(_ parameters: OrganismParameters, animated: Bool = true, fixedTime: Double? = nil) {
        self.parameters = parameters
        self.animated = animated
        self.fixedTime = fixedTime
    }

    public var body: some View {
        Group {
            if animated && !reduceMotion && fixedTime == nil && !isStatic {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                    canvas(time: context.date.timeIntervalSinceReferenceDate)
                }
            } else {
                canvas(time: fixedTime ?? 12.5)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text(OrganismAccessibility.label(parameters)))
    }

    private func canvas(time: Double) -> some View {
        Canvas(rendersAsynchronously: true) { context, size in
            OrganismRenderer.draw(in: &context, size: size, parameters: parameters, time: time, scheme: scheme)
        }
    }
}

public enum OrganismAccessibility {
    public static var stageNames: [EvolutionStage: String] = [.seed: "Seed", .awakening: "Awakening", .growth: "Growth", .metamorphosis: "Metamorphosis", .bloom: "Bloom"]
    public static var format = "Your Evolution. Stage: %@. %d percent toward the next stage."
    static func label(_ p: OrganismParameters) -> String {
        String(format: format, stageNames[p.stage] ?? "", Int((p.stageProgress * 100).rounded()))
    }
}

enum OrganismRenderer {
    struct Traits {
        var phases: [Double]
        var speeds: [Double]
        var filamentAngles: [Double]
        var filamentLengths: [Double]
        var filamentBends: [Double]
        var particleSeeds: [(r: Double, a: Double, s: Double, size: Double)]
        var petals: Int
        var tilt: Double

        init(seed: UInt64) {
            var rng = SplitMix64(seed: seed)
            phases = (0..<8).map { _ in rng.unit() * .pi * 2 }
            speeds = (0..<8).map { _ in 0.08 + rng.unit() * 0.18 }
            let golden = Double.pi * (3 - sqrt(5))
            filamentAngles = (0..<48).map { (i: Int) -> Double in Double(i) * golden + rng.unit() * 0.35 }
            filamentLengths = (0..<48).map { _ in 0.65 + rng.unit() * 0.45 }
            filamentBends = (0..<48).map { _ in (rng.unit() - 0.5) * 0.9 }
            var particles: [(r: Double, a: Double, s: Double, size: Double)] = []
            for _ in 0..<140 {
                let r: Double = 0.55 + rng.unit() * 0.75
                let a: Double = rng.unit() * Double.pi * 2
                let s: Double = 0.02 + rng.unit() * 0.08
                let size: Double = 0.6 + rng.unit() * 1.8
                particles.append((r: r, a: a, s: s, size: size))
            }
            particleSeeds = particles
            petals = 5 + Int(rng.next() % 3)
            tilt = (rng.unit() - 0.5) * 0.5
        }
    }

    static func draw(in context: inout GraphicsContext, size: CGSize, parameters p: OrganismParameters, time t: Double, scheme: ColorScheme) {
        let traits = Traits(seed: p.seed)
        let c = CGPoint(x: size.width / 2, y: size.height / 2)
        let R = min(size.width, size.height) * 0.36
        let complexity = p.complexity
        let grow = min(1, 0.32 + complexity / 5 * 0.68)
        let dark = scheme == .dark
        let ink = dark ? Palette.bone : Palette.obsidian
        let life = dark ? Palette.growth : Palette.deepForest
        let accent = dominantHue(p.balance, fallback: life)
        let breath = 1 + 0.025 * sin(t * 2 * .pi / 6.5)

        if dark { context.blendMode = .plusLighter }

        // 1. Halo
        let haloRadius = R * (1.25 + grow * 0.45)
        context.fill(
            Path(ellipseIn: CGRect(x: c.x - haloRadius, y: c.y - haloRadius, width: haloRadius * 2, height: haloRadius * 2)),
            with: .radialGradient(Gradient(colors: [life.opacity((dark ? 0.16 : 0.18) * (0.5 + p.vitality * 0.5)), life.opacity(0)]), center: c, startRadius: 0, endRadius: haloRadius)
        )

        // 2. Bloom petals (stage 4) — drawn beneath the membranes.
        if complexity > 3.6 {
            let bloomAmount = min(1, (complexity - 3.6) / 1.2)
            for layer in 0..<2 {
                var petals = Path()
                let k = Double(traits.petals)
                let steps = 220
                for i in 0...steps {
                    let theta = Double(i) / Double(steps) * 2 * .pi
                    let rose = pow(abs(cos(k * theta / 2)), 0.9)
                    let r = R * (0.35 + 0.85 * rose * bloomAmount) * breath * (layer == 0 ? 1 : 0.78)
                    let a = theta + traits.tilt + Double(layer) * .pi / k + t * 0.02
                    let pt = CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r)
                    i == 0 ? petals.move(to: pt) : petals.addLine(to: pt)
                }
                petals.closeSubpath()
                context.fill(petals, with: .radialGradient(Gradient(colors: [accent.opacity(0.0), accent.opacity((dark ? 0.16 : 0.22) * bloomAmount)]), center: c, startRadius: R * 0.1, endRadius: R * 1.2))
                context.stroke(petals, with: .color(ink.opacity(0.10 * bloomAmount)), lineWidth: 0.7)
            }
        }

        // 3. Shed shell (metamorphosis onward): the exuvia, opening and drifting away.
        if complexity > 2.7 {
            let open = min(1, (complexity - 2.7) / 1.3)
            let shellR = R * (1.02 + open * 0.18)
            for side in [-1.0, 1.0] {
                var arc = Path()
                let drift = CGFloat(side) * R * 0.08 * open
                let start = side < 0 ? 0.62 * Double.pi : -0.38 * Double.pi
                let span = (0.95 - 0.25 * open) * Double.pi
                let steps = 80
                for i in 0...steps {
                    let a = start + span * Double(i) / Double(steps) + traits.tilt
                    let wobble = 1 + 0.03 * sin(a * 3 + traits.phases[1] + t * 0.15)
                    let pt = CGPoint(x: c.x + drift + cos(a) * shellR * wobble * 0.86, y: c.y - R * 0.04 * open + sin(a) * shellR * wobble)
                    i == 0 ? arc.move(to: pt) : arc.addLine(to: pt)
                }
                context.stroke(arc, with: .color(ink.opacity(0.28 - 0.12 * open)), style: StrokeStyle(lineWidth: 1.1, lineCap: .round, dash: open > 0.6 ? [2, 5] : []))
            }
        }

        // 4. Contour membranes — the body of the organism.
        let rings = 3 + Int(complexity * 2.4)
        let amplitudes = harmonicAmplitudes(p.balance, complexity: complexity)
        for ring in 0..<rings {
            let f = Double(ring + 1) / Double(rings)
            let baseR = R * (0.16 + 0.84 * f * grow) * breath
            var path = Path()
            let steps = 160
            for i in 0...steps {
                let theta = Double(i) / Double(steps) * 2 * .pi
                var r = 1.0
                for (h, amp) in amplitudes.enumerated() {
                    let harmonic = Double(h + 2)
                    r += amp * f * sin(harmonic * theta + traits.phases[h] + t * traits.speeds[h] + Double(ring) * 0.22)
                }
                // Seeds are oval; the form relaxes into roundness as it grows.
                let squash = 1 - 0.22 * max(0, 1 - complexity)
                let pt = CGPoint(x: c.x + cos(theta + traits.tilt) * baseR * r * squash, y: c.y + sin(theta + traits.tilt) * baseR * r)
                i == 0 ? path.move(to: pt) : path.addLine(to: pt)
            }
            path.closeSubpath()
            let opacity = (dark ? 0.62 : 0.7) * (1 - f * 0.55) * (0.55 + p.vitality * 0.45)
            let color = ring % 3 == 2 ? accent : life
            context.stroke(path, with: .color(color.opacity(opacity)), lineWidth: ring == rings - 1 ? 1.3 : 0.85)
        }

        // 5. Filaments (awakening onward).
        if complexity > 0.75 {
            let count = min(traits.filamentAngles.count, Int((complexity - 0.75) * 10))
            for j in 0..<count {
                let angle = traits.filamentAngles[j] + t * 0.01
                let inner = R * 0.22 * grow
                let length = R * (0.45 + 0.75 * grow) * traits.filamentLengths[j] * min(1, (complexity - 0.75) * 1.4)
                let bend = traits.filamentBends[j] + 0.18 * sin(t * 0.5 + Double(j))
                let start = CGPoint(x: c.x + cos(angle) * inner, y: c.y + sin(angle) * inner)
                let end = CGPoint(x: c.x + cos(angle) * (inner + length), y: c.y + sin(angle) * (inner + length))
                let mid = CGPoint(x: (start.x + end.x) / 2 + cos(angle + .pi / 2) * length * bend * 0.4,
                                  y: (start.y + end.y) / 2 + sin(angle + .pi / 2) * length * bend * 0.4)
                var filament = Path()
                filament.move(to: start)
                filament.addQuadCurve(to: end, control: mid)
                context.stroke(filament, with: .linearGradient(Gradient(colors: [life.opacity(0.0), life.opacity(dark ? 0.55 : 0.6)]), startPoint: start, endPoint: end), lineWidth: 0.8)
                if complexity > 1.8 {
                    let dot: CGFloat = j % 4 == 0 ? 2.6 : 1.6
                    context.fill(Path(ellipseIn: CGRect(x: end.x - dot / 2, y: end.y - dot / 2, width: dot, height: dot)), with: .color((j % 3 == 0 ? accent : life).opacity(0.85)))
                }
            }
        }

        // 6. Core seed.
        let coreR = R * (0.13 - 0.04 * grow) * (1 + 0.04 * sin(t * 2 * .pi / 6.5 + 1))
        let coreRect = CGRect(x: c.x - coreR * 0.82, y: c.y - coreR, width: coreR * 1.64, height: coreR * 2)
        context.fill(Path(ellipseIn: coreRect), with: .radialGradient(Gradient(colors: [dark ? Palette.growth200 : Palette.growth, life]), center: CGPoint(x: c.x - coreR * 0.3, y: c.y - coreR * 0.4), startRadius: 0, endRadius: coreR * 2))

        // 7. Spores / particles.
        if complexity > 1.5 {
            let count = min(traits.particleSeeds.count, Int((complexity - 1.5) * 34))
            for k in 0..<count {
                let ps = traits.particleSeeds[k]
                let a = ps.a + t * ps.s * (k % 2 == 0 ? 1 : -1)
                let r = R * ps.r * (0.9 + grow * 0.5)
                let pt = CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r)
                let twinkle = 0.35 + 0.65 * (0.5 + 0.5 * sin(t * 0.9 + Double(k)))
                let s = CGFloat(ps.size)
                context.fill(Path(ellipseIn: CGRect(x: pt.x - s / 2, y: pt.y - s / 2, width: s, height: s)), with: .color((k % 5 == 0 ? accent : ink).opacity(0.5 * twinkle)))
            }
        }
    }

    /// Each dimension drives a different harmonic, so the silhouette reflects
    /// how the person spends their reclaimed time.
    static func harmonicAmplitudes(_ balance: [DimensionKind: Double], complexity: Double) -> [Double] {
        let scale = 0.025 + complexity * 0.022
        let mind = balance[.mind] ?? 0.25
        let body = balance[.body] ?? 0.25
        let disconnect = balance[.disconnect] ?? 0.25
        let life = balance[.life] ?? 0.25
        return [
            scale * (0.6 + mind),              // h2: smooth, elongated
            scale * (0.4 + body * 1.4),        // h3: dynamic, angular
            scale * (0.3 + disconnect * 1.1),  // h4: structured
            scale * (0.2 + life * 1.6) * 0.7,  // h5: petal-like
        ]
    }

    static func dominantHue(_ balance: [DimensionKind: Double], fallback: Color) -> Color {
        guard let top = balance.max(by: { $0.value < $1.value }), top.value > 0.3 else { return fallback }
        return top.key == .disconnect ? fallback : top.key.hue
    }
}
