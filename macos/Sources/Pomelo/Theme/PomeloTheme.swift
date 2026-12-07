import AppKit
import PomeloCoreKit
import SwiftUI

public struct PomeloPalette: Sendable {
    public let isDark: Bool
    public let bgPage: Color
    public let bgCard: Color
    public let bgCardSoft: Color
    public let bgCardHover: Color
    public let borderSubtle: Color
    public let textPrimary: Color
    public let textSecondary: Color
    public let textMuted: Color
    public let accentMint: Color
    public let accentMintDark: Color
    public let accentMintBg: Color
    public let accentYellow: Color
    public let accentYellowText: Color
    public let accentYellowBg: Color
    public let accentBlue: Color
    public let accentBlueBg: Color
    public let accentPurple: Color
    public let accentPurpleBg: Color
    public let accentCoral: Color
    public let accentCoralBg: Color

    public static let light = PomeloPalette(
        isDark: false,
        bgPage: Color(red: 0.969, green: 0.973, blue: 0.980),         // #F7F8FA
        bgCard: Color.white.opacity(0.88),
        bgCardSoft: Color(red: 0.933, green: 0.945, blue: 0.965).opacity(0.85), // #EEF1F6
        bgCardHover: Color(red: 0.898, green: 0.918, blue: 0.949),    // #E5EAF2
        borderSubtle: Color.black.opacity(0.08),
        textPrimary: Color(red: 0.094, green: 0.102, blue: 0.122),    // #181A1F
        textSecondary: Color(red: 0.322, green: 0.341, blue: 0.388),  // #525763
        textMuted: Color(red: 0.482, green: 0.506, blue: 0.565),      // #7B8190
        accentMint: Color(red: 0.357, green: 0.725, blue: 0.549),     // #5BB98C
        accentMintDark: Color(red: 0.263, green: 0.620, blue: 0.447), // #439E72
        accentMintBg: Color(red: 0.357, green: 0.725, blue: 0.549).opacity(0.16),
        accentYellow: Color(red: 0.957, green: 0.722, blue: 0.376),   // #F4B860
        accentYellowText: Color(red: 0.549, green: 0.345, blue: 0.031), // #8C5808
        accentYellowBg: Color(red: 0.957, green: 0.722, blue: 0.376).opacity(0.22),
        accentBlue: Color(red: 0.420, green: 0.659, blue: 0.961),     // #6BA8F5
        accentBlueBg: Color(red: 0.494, green: 0.714, blue: 1.000).opacity(0.18),
        accentPurple: Color(red: 0.620, green: 0.510, blue: 0.820),   // #9E82D1
        accentPurpleBg: Color(red: 0.702, green: 0.616, blue: 0.859).opacity(0.20),
        accentCoral: Color(red: 0.910, green: 0.455, blue: 0.420),    // #E8746B
        accentCoralBg: Color(red: 0.949, green: 0.545, blue: 0.510).opacity(0.18)
    )

    public static let dark = PomeloPalette(
        isDark: true,
        bgPage: Color(red: 0.071, green: 0.075, blue: 0.086),         // #121316
        bgCard: Color(red: 0.145, green: 0.153, blue: 0.173),         // #25272C
        bgCardSoft: Color(red: 0.173, green: 0.184, blue: 0.212),     // #2C2F36
        bgCardHover: Color(red: 0.208, green: 0.220, blue: 0.251),    // #353840
        borderSubtle: Color.white.opacity(0.08),
        textPrimary: Color(red: 0.945, green: 0.949, blue: 0.965),    // #F1F2F6
        textSecondary: Color(red: 0.635, green: 0.651, blue: 0.690),  // #A2A6B0
        textMuted: Color(red: 0.443, green: 0.459, blue: 0.502),      // #717580
        accentMint: Color(red: 0.365, green: 0.808, blue: 0.612),     // #5DCE9C
        accentMintDark: Color(red: 0.365, green: 0.808, blue: 0.612),
        accentMintBg: Color(red: 0.365, green: 0.808, blue: 0.612).opacity(0.16),
        accentYellow: Color(red: 0.961, green: 0.761, blue: 0.439),   // #F5C270
        accentYellowText: Color(red: 0.961, green: 0.761, blue: 0.439),
        accentYellowBg: Color(red: 0.961, green: 0.761, blue: 0.439).opacity(0.16),
        accentBlue: Color(red: 0.494, green: 0.722, blue: 1.000),     // #7EB8FF
        accentBlueBg: Color(red: 0.494, green: 0.722, blue: 1.000).opacity(0.15),
        accentPurple: Color(red: 0.725, green: 0.659, blue: 0.941),   // #B9A8F0
        accentPurpleBg: Color(red: 0.725, green: 0.659, blue: 0.941).opacity(0.16),
        accentCoral: Color(red: 0.961, green: 0.545, blue: 0.510),    // #F58B82
        accentCoralBg: Color(red: 0.961, green: 0.545, blue: 0.510).opacity(0.16)
    )

    public static func forScheme(_ colorScheme: ColorScheme) -> PomeloPalette {
        colorScheme == .dark ? .dark : .light
    }

    public func delayColor(for delay: Int?) -> Color {
        guard let delay else { return textMuted }
        if delay <= 0 { return accentCoral }
        if delay < 150 { return accentMintDark }
        if delay < 300 { return accentYellowText }
        return accentCoral
    }

    public func protocolColors(for tag: String) -> (bg: Color, fg: Color) {
        switch tag.uppercased() {
        case "VLESS", "VMESS":
            return (accentBlueBg, accentBlue)
        case "HY2", "HY", "TUIC":
            return (accentPurpleBg, accentPurple)
        case "TROJAN", "WG":
            return (accentYellowBg, accentYellowText)
        case "SS", "SSR", "DIRECT":
            return (accentMintBg, accentMintDark)
        case "REJECT":
            return (accentCoralBg, accentCoral)
        default:
            return (bgCardSoft, textSecondary)
        }
    }
}

private struct PomeloPaletteKey: EnvironmentKey {
    static let defaultValue: PomeloPalette = .light
}

extension EnvironmentValues {
    public var pomeloPalette: PomeloPalette {
        get { self[PomeloPaletteKey.self] }
        set { self[PomeloPaletteKey.self] = newValue }
    }
}

extension ThemePreference {
    public var preferredColorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// Seamless ambient canvas (zero quadrant seams) that adapts cleanly between
/// Warm Cream Light and Crisp Deep Obsidian Dark.
public struct PomeloAmbientCanvas: View {
    @Environment(\.pomeloPalette) private var palette
    public let isConnected: Bool

    public init(isConnected: Bool) {
        self.isConnected = isConnected
    }

    public var body: some View {
        ZStack {
            if palette.isDark {
                LinearGradient(
                    colors: [
                        Color(red: 0.071, green: 0.075, blue: 0.086), // #121316
                        Color(red: 0.090, green: 0.098, blue: 0.118), // #17191E
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                RadialGradient(
                    colors: [
                        isConnected
                            ? Color(red: 0.25, green: 0.80, blue: 0.58).opacity(0.11)
                            : Color.accentColor.opacity(0.07),
                        Color.clear,
                    ],
                    center: UnitPoint(x: 0.5, y: 0.04),
                    startRadius: 10,
                    endRadius: 680
                )
            } else {
                LinearGradient(
                    colors: [
                        Color(red: 0.973, green: 0.976, blue: 0.988), // #F8F9FC
                        Color(red: 0.945, green: 0.957, blue: 0.976), // #F1F4F9
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                RadialGradient(
                    colors: [
                        isConnected
                            ? Color(red: 0.357, green: 0.725, blue: 0.549).opacity(0.12)
                            : Color.accentColor.opacity(0.08),
                        Color.clear,
                    ],
                    center: UnitPoint(x: 0.5, y: 0.06),
                    startRadius: 10,
                    endRadius: 640
                )
            }
        }
        .animation(.easeInOut(duration: 0.65), value: isConnected)
        .ignoresSafeArea()
    }
}
