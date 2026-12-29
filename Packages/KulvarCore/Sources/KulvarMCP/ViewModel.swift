import KulvarModel

/// What `view.html` draws next to an answer. The tools decide what is shown; the page only knows how to draw it.
struct ViewModel: Encodable, Sendable {
    var title: String
    var figure: String?
    var sentence: String?
    var controls: [Control] = []
    var tiles: [Tile] = []
    /// The shape of a route: x, y and gradient step for each point, without where on Earth it is.
    var route: [[Double]]?
    var charts: [Chart] = []
    var rows: [Row] = []
    var note: String?

    struct Tile: Encodable, Sendable { var label, value: String }

    /// Runs a tool again from the view.
    struct Call: Encodable, Sendable {
        var tool: String
        var arguments: [String: String]
    }

    struct Control: Encodable, Sendable {
        var label: String
        var isSelected: Bool
        var call: Call
    }

    struct Chart: Encodable, Sendable {
        enum Kind: String, Encodable { case bars, lines, area }
        /// How the page writes a value.
        enum Format: String, Encodable { case number, duration, pace }

        var title: String?
        var kind: Kind
        var labels: [String]
        var series: [Series]
        var format = Format.number
        var unit = ""
        /// Lines about heart rate or altitude say nothing from zero.
        var startsAtZero = true
    }

    struct Series: Encodable, Sendable {
        var name: String
        var color: String
        var values: [Double?]
    }

    struct Row: Encodable, Sendable {
        var title: String
        var detail: String
        var value: String
        var color: String?
        var call: Call?
    }
}

/// The app's colours, checked for contrast and colour-blind separation on the card colour.
enum Palette {
    static let accent = "#E76624", blue = "#338CED", red = "#EB6263", violet = "#9887EF", grey = "#9AA3AF"

    static func color(_ sport: Sport) -> String {
        switch sport {
        case .run: accent
        case .ride: blue
        case .swim: "#00A888"
        case .strength: "#D28E05"
        case .multisport: "#E24D8B"
        case .walk: "#0AAC23"
        case .other: violet
        }
    }

    /// Matches `gradientColors` in view.html.
    static func gradientStep(_ gradient: Double?) -> Double {
        Double([-0.06, -0.02, 0.02, 0.05, 0.09].count { (gradient ?? 0) >= $0 })
    }
}
