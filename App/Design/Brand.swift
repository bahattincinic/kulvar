import SwiftUI

/// The mark: a K that leans into the bend.
struct KMark: Shape {
    /// On a grid of 34 by 30.
    static let polygons: [[(CGFloat, CGFloat)]] = [
        [(9, 2), (16, 2), (7, 28), (0, 28)],
        [(19, 2), (26, 2), (17, 14), (23, 28), (15, 28), (10, 15)],
        [(29, 2), (34, 2), (24, 15), (29, 28), (25, 28), (19, 14)],
    ]

    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width / 34, rect.height / 30)
        let origin = CGPoint(x: rect.midX - 17 * scale, y: rect.midY - 15 * scale)
        return Path { path in
            for polygon in Self.polygons {
                path.addLines(polygon.map { CGPoint(x: origin.x + $0.0 * scale, y: origin.y + $0.1 * scale) })
                path.closeSubpath()
            }
        }
    }
}

/// The mark with the name.
struct Wordmark: View {
    var body: some View {
        HStack(spacing: 7) {
            KMark().fill(Theme.brand).frame(width: 27, height: 24)
            Text(verbatim: "Kulvar").font(.system(size: 19, weight: .bold)).tracking(-0.5).foregroundStyle(Theme.text)
        }
        .fixedSize()
        .accessibilityElement(children: .combine)
    }
}

/// A running track at night, behind figures in white. It is dark in both themes.
struct TrackBackground: View {
    var body: some View {
        Color(hex: 0x18191D)
            .overlay(alignment: .leading) { Image("Track").resizable().scaledToFill() }
            .clipped()
            .accessibilityHidden(true)
    }
}
