import KulvarModel
import SwiftUI

/// Colours and shapes. Sport colours were checked for contrast and colour-blind separation on `card`,
/// in the order of `Sport.allCases`; keep that order when stacking them.
enum Theme {
    static let background = Color(hex: 0x0D0F12)
    static let card = Color(hex: 0x16191E)
    static let raised = Color(hex: 0x22262D)
    static let line = Color(hex: 0x2B3038)
    static let text = Color(hex: 0xF2F4F7)
    static let secondary = Color(hex: 0x9AA3AF)
    static let accent = Color(hex: 0xE76624)
    static let good = Color(hex: 0x0AAC23)
    static let heart = Color(hex: 0xEB6263)
    static let power = Color(hex: 0x9887EF)
    static let speed = Color(hex: 0x338CED)

    static let corner: CGFloat = 16
    static let spacing: CGFloat = 16

    static func color(_ sport: Sport) -> Color {
        switch sport {
        case .run: Color(hex: 0xE76624)
        case .ride: Color(hex: 0x338CED)
        case .swim: Color(hex: 0x00A888)
        case .strength: Color(hex: 0xD28E05)
        case .multisport: Color(hex: 0xE24D8B)
        case .walk: Color(hex: 0x0AAC23)
        case .other: Color(hex: 0x9887EF)
        }
    }

    /// One hue from dark to light, for the training calendar. Index 0 is a rest day.
    static let intensity = [0x1F2329, 0x5A2C14, 0x93441B, 0xCF5C21, 0xF79A66].map { Color(hex: $0) }

    /// Cool downhill, neutral on the flat, warm uphill.
    static func color(gradient: Double?) -> Color { gradientSteps[gradientStep(gradient)].color }

    static func gradientStep(_ gradient: Double?) -> Int {
        gradientSteps.lastIndex { (gradient ?? 0) >= $0.from } ?? 0
    }

    static let gradientSteps: [(from: Double, color: Color)] = [
        (-.infinity, Color(hex: 0x338CED)), (-0.06, Color(hex: 0x84B9F3)), (-0.02, Color(hex: 0xC9CED6)),
        (0.02, Color(hex: 0xF2B28A)), (0.05, Color(hex: 0xEE8147)), (0.09, Color(hex: 0xE5484D)),
    ]
}

extension Color {
    init(hex: Int) {
        self.init(
            .sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255)
    }
}

extension Font {
    /// Wide, heavy figures for the numbers a screen is about.
    static func figure(_ size: CGFloat) -> Font { .system(size: size, weight: .bold).width(.expanded) }
}
