import SwiftUI
import ExuviaCore

// MARK: - Color

extension Color {
    /// Creates a color from a 0xRRGGBB literal.
    public init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

/// A color that resolves from the SwiftUI environment's color scheme.
/// Using a `ShapeStyle` (instead of dynamic UIColor/NSColor) keeps colors
/// correct everywhere, including `ImageRenderer` snapshots and share cards.
public struct Adaptive: ShapeStyle, Sendable {
    public let light: Color
    public let dark: Color

    public init(light: Color, dark: Color) {
        self.light = light
        self.dark = dark
    }

    public func resolve(in environment: EnvironmentValues) -> Color {
        environment.colorScheme == .dark ? dark : light
    }

    public func color(_ scheme: ColorScheme) -> Color { scheme == .dark ? dark : light }
}

/// The EXUVIA palette.
///
/// Core brand colors: Obsidian #101210, Forest #242C25, Growth #C5E99B,
/// Bone #EEEDE5, Ash #A0A39C. Dark is the primary identity; light mode is an
/// editorial "paper" direction built on Bone with deep Forest ink.
public enum Palette {
    // Brand primitives
    public static let obsidian = Color(hex: 0x101210)
    public static let forest = Color(hex: 0x242C25)
    public static let growth = Color(hex: 0xC5E99B)
    public static let bone = Color(hex: 0xEEEDE5)
    public static let ash = Color(hex: 0xA0A39C)

    // Tonal scales
    public static let obsidian900 = Color(hex: 0x0A0B0A)
    public static let obsidian800 = Color(hex: 0x101210)
    public static let obsidian700 = Color(hex: 0x161916)
    public static let obsidian600 = Color(hex: 0x1C201C)
    public static let forest500 = Color(hex: 0x242C25)
    public static let forest400 = Color(hex: 0x2F3A30)
    public static let forest300 = Color(hex: 0x41503F)
    public static let growth600 = Color(hex: 0x6E8F4E)
    public static let growth500 = Color(hex: 0x9CC46F)
    public static let growth400 = Color(hex: 0xC5E99B)
    public static let growth200 = Color(hex: 0xE3F4CF)
    public static let bone50 = Color(hex: 0xF7F6F0)
    public static let bone100 = Color(hex: 0xEEEDE5)
    public static let bone200 = Color(hex: 0xE2E0D5)
    public static let bone300 = Color(hex: 0xCFCCBF)
    public static let ash500 = Color(hex: 0xA0A39C)
    public static let ash600 = Color(hex: 0x7A7D76)
    public static let ash700 = Color(hex: 0x575A54)
    public static let deepForest = Color(hex: 0x1E3A24)

    // Category & dimension hues — earthy, desaturated, never neon.
    public static let lichen = Color(hex: 0xA9C9A0)
    public static let ember = Color(hex: 0xE08C5A)
    public static let sand = Color(hex: 0xD9B99B)
    public static let mist = Color(hex: 0x9DB4C7)
    public static let moss = Color(hex: 0x8FA876)
    public static let pollen = Color(hex: 0xE2C76E)

    // Semantic
    public static let background = Adaptive(light: bone100, dark: obsidian800)
    public static let backgroundDeep = Adaptive(light: bone200, dark: obsidian900)
    public static let surface = Adaptive(light: bone50, dark: obsidian700)
    public static let surfaceRaised = Adaptive(light: .white, dark: obsidian600)
    public static let forestSurface = Adaptive(light: Color(hex: 0xDCE3D2), dark: forest500)
    public static let ink = Adaptive(light: obsidian800, dark: bone100)
    public static let inkSecondary = Adaptive(light: Color(hex: 0x4D514A), dark: ash500)
    public static let inkTertiary = Adaptive(light: Color(hex: 0x6F726B), dark: ash600)
    public static let hairline = Adaptive(light: Color(hex: 0x101210, opacity: 0.12), dark: Color(hex: 0xEEEDE5, opacity: 0.10))
    public static let hairlineStrong = Adaptive(light: Color(hex: 0x101210, opacity: 0.22), dark: Color(hex: 0xEEEDE5, opacity: 0.2))
    /// Accent for interactive emphasis. In light mode Growth lacks contrast on
    /// Bone, so the accent becomes Deep Forest and Growth is used as a fill.
    public static let accent = Adaptive(light: deepForest, dark: growth400)
    public static let accentFill = Adaptive(light: deepForest, dark: growth400)
    /// Text/icon color placed on `accentFill`.
    public static let onAccent = Adaptive(light: bone50, dark: obsidian800)
    public static let accentSoft = Adaptive(light: Color(hex: 0xC5E99B, opacity: 0.55), dark: Color(hex: 0xC5E99B, opacity: 0.14))
    public static let warning = Adaptive(light: Color(hex: 0x9A5A1E), dark: Color(hex: 0xE7B37A))
    public static let danger = Adaptive(light: Color(hex: 0xA33A2C), dark: Color(hex: 0xE68C7C))
    public static let success = accent
}

extension ActivityCategory {
    public var hue: Color {
        switch self {
        case .mobility: return Palette.lichen
        case .training: return Palette.ember
        case .yoga: return Palette.sand
        case .mind: return Palette.mist
        case .outdoor: return Palette.moss
        case .life: return Palette.pollen
        }
    }
}

extension DimensionKind {
    public var hue: Color {
        switch self {
        case .disconnect: return Palette.growth
        case .body: return Palette.ember
        case .mind: return Palette.mist
        case .life: return Palette.pollen
        }
    }
}

extension TimeBankBucket {
    public var hue: Color {
        switch self {
        case .training: return Palette.ember
        case .mobility: return Palette.lichen
        case .yoga: return Palette.sand
        case .mind: return Palette.mist
        case .outdoor: return Palette.moss
        case .life: return Palette.pollen
        case .offline: return Palette.growth
        }
    }
}

// MARK: - Spacing, radii, layout

public enum Space {
    public static let xxs: CGFloat = 4
    public static let xs: CGFloat = 8
    public static let s: CGFloat = 12
    public static let m: CGFloat = 16
    public static let l: CGFloat = 24
    public static let xl: CGFloat = 32
    public static let xxl: CGFloat = 48
    public static let xxxl: CGFloat = 72
    /// Horizontal screen margin. Content aligns to a 6-column grid inside it.
    public static let margin: CGFloat = 24
}

public enum Radius {
    public static let s: CGFloat = 10
    public static let m: CGFloat = 18
    public static let l: CGFloat = 28
    public static let xl: CGFloat = 36
}

/// Minimum interactive size (Apple HIG: 44pt).
public let minimumTapTarget: CGFloat = 44

// MARK: - Motion

public enum Motion {
    public static let gentle = Animation.spring(response: 0.55, dampingFraction: 0.86)
    public static let snappy = Animation.spring(response: 0.32, dampingFraction: 0.78)
    public static let organic = Animation.spring(response: 0.9, dampingFraction: 0.72)
    public static let fade = Animation.easeInOut(duration: 0.35)
    public static let breath = Animation.easeInOut(duration: 4).repeatForever(autoreverses: true)

    /// Returns `nil` (no animation) when Reduce Motion is on.
    public static func respecting(_ reduceMotion: Bool, _ animation: Animation) -> Animation? {
        reduceMotion ? nil : animation
    }
}
