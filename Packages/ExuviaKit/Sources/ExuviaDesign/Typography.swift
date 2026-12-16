import SwiftUI

/// EXUVIA typography.
///
/// - Editorial display: the system serif (New York), light weight, for headlines.
/// - Interface: SF Pro, for everything functional.
/// - Numerals: SF Pro Thin with tabular digits — time is the hero of the product.
/// Every style scales with Dynamic Type through `@ScaledMetric`.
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
    @ScaledMetric private var scale: CGFloat = 1

    init(style: TypeStyle) {
        self.style = style
        _scale = ScaledMetric(wrappedValue: 1, relativeTo: style.textStyle)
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
    @ScaledMetric(relativeTo: .largeTitle) private var scale: CGFloat = 1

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
