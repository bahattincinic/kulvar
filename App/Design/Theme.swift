import KulvarModel
import SwiftUI

/// Colours and shapes, for light and dark. Sport colours were checked for contrast and colour-blind separation on
/// `card`, in the order of `Sport.allCases`; keep that order when stacking them.
enum Theme {
    static let background = Color(light: 0xF5F5F6, dark: 0x101113)
    static let card = Color(light: 0xFFFFFF, dark: 0x1A1C20)
    static let raised = Color(light: 0xEFF0F3, dark: 0x2A2D32)
    static let line = Color(light: 0xE5E5E8, dark: 0x2B2D32)
    static let text = Color(light: 0x191A1D, dark: 0xF6F6F7)
    static let secondary = Color(light: 0x6C7079, dark: 0xA4A6B0)
    /// The empty part of a bar.
    static let groove = Color(light: 0xEEEFF2, dark: 0x34363C)
    /// The chosen part of a segmented control.
    static let segment = Color(light: 0xFFFFFF, dark: 0x43464D)
    /// The orange of the mark. Too bright for text on white; that is what `accent` is for.
    static let brand = Color(hex: 0xFF581F)
    static let accent = Color(light: 0xCA3A05, dark: 0xFF7643)
    static let good = Color(light: 0x108058, dark: 0x65D2A6)
    static let heart = Color(light: 0xD93A5B, dark: 0xF2637D)
    static let power = Color(light: 0x7A55D0, dark: 0xA58AF2)
    static let speed = Color(light: 0x3374DB, dark: 0x5B93F5)

    static let corner: CGFloat = 17
    static let spacing: CGFloat = 16

    static func color(_ sport: Sport) -> Color {
        switch sport {
        case .run: Color(light: 0xD93A5B, dark: 0xF2637D)
        case .ride: Color(light: 0x3374DB, dark: 0x5B93F5)
        case .swim: Color(light: 0x00A08F, dark: 0x1BB09B)
        case .strength: Color(light: 0xC97A00, dark: 0xCF9026)
        case .multisport: Color(light: 0x8A4FD0, dark: 0xA274EE)
        case .walk: Color(light: 0x4F9A2B, dark: 0x62AD3C)
        case .yoga: Color(light: 0xD94CBD, dark: 0xF224AE)
        case .pilates: Color(light: 0x8C6515, dark: 0xBF5E1D)
        case .dance: Color(light: 0x8C4D80, dark: 0xAE24F2)
        case .other: Color(light: 0x7A86C9, dark: 0xC46FA8)
        }
    }

    /// One hue that moves away from the card as days get longer. Index 0 is a rest day.
    static let intensity = [
        Color(light: 0xEEEFF2, dark: 0x25272C), Color(light: 0xFFD3C0, dark: 0x5A2712), Color(light: 0xFFA682, dark: 0x9A3D17),
        Color(light: 0xFF6A33, dark: 0xE05420), Color(light: 0xB93404, dark: 0xFFA27C),
    ]

    /// Cool downhill, neutral on the flat, warm uphill.
    static func color(gradient: Double?) -> Color { gradientSteps[gradientStep(gradient)].color }

    static func gradientStep(_ gradient: Double?) -> Int {
        gradientSteps.lastIndex { (gradient ?? 0) >= $0.from } ?? 0
    }

    static let gradientSteps: [(from: Double, color: Color)] = [
        (-.infinity, Color(hex: 0x338CED)), (-0.06, Color(light: 0x6BA6E8, dark: 0x84B9F3)),
        (-0.02, Color(light: 0xA3A9B4, dark: 0xC9CED6)), (0.02, Color(light: 0xF0A070, dark: 0xF2B28A)),
        (0.05, Color(hex: 0xEE8147)), (0.09, Color(hex: 0xE5484D)),
    ]
}

extension Color {
    init(hex: Int) {
        self.init(
            .sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255)
    }

    init(light: Int, dark: Int) {
        #if os(macOS)
            self.init(
                nsColor: NSColor(name: nil) { appearance in
                    NSColor(Color(hex: appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light))
                })
        #elseif os(watchOS)
            // A watch is always dark.
            self.init(hex: dark)
        #else
            self.init(uiColor: UIColor { UIColor(Color(hex: $0.userInterfaceStyle == .dark ? dark : light)) })
        #endif
    }
}

extension Font {
    /// Heavy figures for the numbers a screen is about.
    static func figure(_ size: CGFloat) -> Font { .system(size: size, weight: .bold) }
}
