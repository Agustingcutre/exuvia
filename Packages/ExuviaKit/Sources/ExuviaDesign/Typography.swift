import SwiftUI

/// EXUVIA typography.
///
/// - Editorial display: the system serif (New York), light weight, for headlines.
/// - Interface: SF Pro, for everything functional.
/// - Numerals: SF Pro Thin with tabular digits — time is the hero of the product.
/// Every style scales with Dynamic Type through `@ExScaledMetric`.
public enum TypeStyle: Sendable {
    case hero          // 46 serif light — manifesto, big statements
    case display       // 34 serif light — screen titles
    case title         // 25 serif regular — section titles
    case headline      // 17 SF semibold
    case body          // 17 SF regular
    case callout       // 15 SF regular
    case caption       // 13 SF regular
    case eyebrow       // 11 SF semibold, uppercase, tracked
    case button        // 16 SF semibold

    var size: CGFloat {
        switch self {
        case .hero: return 46
        case .display: return 34
        case .title: return 25
        case .headline: return 17
        case .body: return 17
        case .callout: return 15
        case .caption: return 13
        case .eyebrow: return 11
        case .button: return 16
        }
    }

    var weight: Font.Weight {
        switch self {
        case .hero, .display: return .light
        case .title, .body, .callout, .caption: return .regular
        case .headline, .eyebrow, .button: return .semibold
        }
    }

    var design: Font.Design {
        switch self {
        case .hero, .display, .title: return .serif
        default: return .default
        }
    }

    var textStyle: Font.TextStyle {
        switch self {
        case .hero, .display: return .largeTitle
        case .title: return .title2
        case .headline: return .headline
        case .body: return .body
        case .callout: return .callout
        case .caption: return .footnote
        case .eyebrow: return .caption2
        case .button: return .callout
        }
    }

    var tracking: CGFloat {
        switch self {
        case .hero: return -1.2
        case .display: return -0.7
        case .title: return -0.3
        case .eyebrow: return 1.8
        case .button: return 0.2
        default: return 0
        }
    }

    var lineSpacing: CGFloat {
        switch self {
        case .hero: return -4
        case .body, .callout: return 3
        default: return 0
        }
    }
}

extension View {
    public func textStyle(_ style: TypeStyle) -> some View {
        modifier(TextStyleModifier(style: style))
    }
}

private struct TextStyleModifier: ViewModifier {
    let style: TypeStyle
    @ExScaledMetric private var scale: CGFloat

    init(style: TypeStyle) {
        self.style = style
        _scale = ExScaledMetric(wrappedValue: 1, relativeTo: style.textStyle)
    }

    func body(content: Content) -> some View {
        content
            .font(.system(size: style.size * min(scale, 2.2), weight: style.weight, design: style.design))
            .tracking(style.tracking)
            .lineSpacing(max(0, style.lineSpacing))
            .textCase(style == .eyebrow ? .uppercase : nil)
    }
}

/// Large numerals for time values. Scales with Dynamic Type relative to Large Title.
public struct Numeral: View {
    let text: String
    let size: CGFloat
    let weight: Font.Weight
    @ExScaledMetric(relativeTo: .largeTitle) private var scale: CGFloat = 1

    public init(_ text: String, size: CGFloat = 72, weight: Font.Weight = .thin) {
        self.text = text
        self.size = size
        self.weight = weight
    }

    public var body: some View {
        Text(text)
            .font(.system(size: size * min(scale, 1.6), weight: weight, design: .default))
            .monospacedDigit()
            .tracking(-size * 0.03)
            .lineLimit(1)
            .minimumScaleFactor(0.4)
    }
}

/// Small uppercase label used above titles ("TODAY · WEDNESDAY 16").
public struct Eyebrow: View {
    let text: String
    let color: Adaptive
    public init(_ text: String, color: Adaptive = Palette.inkSecondary) {
        self.text = text
        self.color = color
    }
    public var body: some View {
        Text(text).textStyle(.eyebrow).foregroundStyle(color)
            .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Dynamic Type scaling

/// `@ScaledMetric` that also works in macOS snapshots.
///
/// On iOS it is exactly `@ScaledMetric`. macOS has no Dynamic Type, so there
/// `@ScaledMetric` ignores `\.dynamicTypeSize` and snapshots at large sizes
/// would silently look like the default size. On macOS (snapshot tool only)
/// this applies Apple's published point sizes per text style instead.
@propertyWrapper
public struct ExScaledMetric: DynamicProperty {
    @ScaledMetric private var scaled: CGFloat
    @Environment(\.dynamicTypeSize) private var typeSize
    private let base: CGFloat
    private let style: Font.TextStyle

    public init(wrappedValue: CGFloat, relativeTo style: Font.TextStyle = .body) {
        base = wrappedValue
        self.style = style
        _scaled = ScaledMetric(wrappedValue: wrappedValue, relativeTo: style)
    }

    public var wrappedValue: CGFloat {
        #if os(macOS)
        return base * DynamicTypeTable.factor(typeSize, relativeTo: style)
        #else
        return scaled
        #endif
    }
}

/// Apple's iOS text sizes (HIG, "Dynamic Type sizes") from xSmall to AX5.
enum DynamicTypeTable {
    static func points(_ style: Font.TextStyle) -> [CGFloat] {
        switch style {
        case .largeTitle:  return [31, 32, 33, 34, 36, 38, 40, 44, 48, 52, 56, 60]
        case .title:       return [25, 26, 27, 28, 30, 32, 34, 38, 43, 48, 53, 58]
        case .title2:      return [19, 20, 21, 22, 24, 26, 28, 34, 39, 44, 50, 56]
        case .title3:      return [17, 18, 19, 20, 22, 24, 26, 31, 37, 43, 49, 55]
        case .callout:     return [13, 14, 15, 16, 18, 20, 22, 26, 32, 38, 44, 51]
        case .subheadline: return [12, 13, 14, 15, 17, 19, 21, 25, 30, 36, 42, 49]
        case .footnote:    return [12, 12, 12, 13, 15, 17, 19, 23, 27, 33, 38, 44]
        case .caption:     return [11, 11, 11, 12, 14, 16, 18, 22, 26, 32, 37, 43]
        case .caption2:    return [11, 11, 11, 11, 13, 15, 17, 20, 24, 29, 34, 40]
        default:           return [14, 15, 16, 17, 19, 21, 23, 28, 33, 40, 47, 53] // body, headline
        }
    }

    static func index(_ size: DynamicTypeSize) -> Int {
        let all: [DynamicTypeSize] = [.xSmall, .small, .medium, .large, .xLarge, .xxLarge, .xxxLarge,
                                      .accessibility1, .accessibility2, .accessibility3, .accessibility4, .accessibility5]
        return all.firstIndex(of: size) ?? 3
    }

    static func factor(_ size: DynamicTypeSize, relativeTo style: Font.TextStyle) -> CGFloat {
        let p = points(style)
        return p[index(size)] / p[3]
    }
}

extension View {
    /// A fixed design size that still follows Dynamic Type, for text outside the
    /// `TypeStyle` scale (numerals, compact labels). `maxScale` keeps dense rows usable.
    public func scaledFont(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default,
                           relativeTo style: Font.TextStyle = .body, maxScale: CGFloat = 2.2) -> some View {
        modifier(ScaledFontModifier(size: size, weight: weight, design: design, style: style, maxScale: maxScale))
    }
}

private struct ScaledFontModifier: ViewModifier {
    let size: CGFloat
    let weight: Font.Weight
    let design: Font.Design
    let maxScale: CGFloat
    @ExScaledMetric private var scale: CGFloat

    init(size: CGFloat, weight: Font.Weight, design: Font.Design, style: Font.TextStyle, maxScale: CGFloat) {
        self.size = size
        self.weight = weight
        self.design = design
        self.maxScale = maxScale
        _scale = ExScaledMetric(wrappedValue: 1, relativeTo: style)
    }

    func body(content: Content) -> some View {
        content.font(.system(size: size * min(scale, maxScale), weight: weight, design: design))
    }
}
