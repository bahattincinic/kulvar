import Foundation

/// An exercise with its instructions. Texts by Hasan Emir Yıldırım, MIT License; see `exercises-license.txt`.
public struct Exercise: Identifiable, Decodable, Equatable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var part: String
    public var equipment: String
    public var target: String
    public var secondary: [String]
    public var steps: Drill.Lists
}

/// What an exercise needs, in the few kinds people choose by.
public enum Equipment: String, CaseIterable, Sendable {
    case body, dumbbell, barbell, kettlebell, cable, band, machine, other

    init(_ equipment: String) {
        self =
            switch equipment {
            case "body weight", "assisted": .body
            case "dumbbell": .dumbbell
            case "barbell", "ez barbell", "olympic barbell", "trap bar": .barbell
            case "kettlebell": .kettlebell
            case "cable", "rope": .cable
            case "band", "resistance band": .band
            case "leverage machine", "smith machine", "sled machine", "upper body ergometer", "skierg machine", "stationary bike",
                "elliptical machine", "stepmill machine":
                .machine
            default: .other
            }
    }
}

extension Exercise {
    public var gear: Equipment { Equipment(equipment) }
}

public enum ExerciseLibrary {
    public static let all: [Exercise] = {
        guard let url = Bundle.module.url(forResource: "exercises", withExtension: "json"),
            let exercises = try? JSONDecoder().decode([Exercise].self, from: Data(contentsOf: url))
        else { return [] }
        return exercises.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }()

    private static let byID = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

    public static subscript(id: String) -> Exercise? { byID[id] }

    /// Every word has to appear in the name, the muscle or the equipment.
    public static func search(_ text: String, muscle: Muscle? = nil, gear: Equipment? = nil) -> [Exercise] {
        let words = text.lowercased().split(separator: " ")
        return all.filter { exercise in
            guard gear == nil || exercise.gear == gear, muscle == nil || exercise.muscles.first == muscle else { return false }
            let content = "\(exercise.name) \(exercise.target) \(exercise.equipment)".lowercased()
            return words.allSatisfy { content.contains($0) }
        }
    }
}
