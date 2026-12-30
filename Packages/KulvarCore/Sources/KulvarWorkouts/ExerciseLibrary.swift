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
    public static func search(_ text: String, part: String? = nil, equipment: String? = nil) -> [Exercise] {
        let words = text.lowercased().split(separator: " ")
        return all.filter { exercise in
            guard part == nil || exercise.part == part, equipment == nil || exercise.equipment == equipment else { return false }
            let content = "\(exercise.name) \(exercise.target) \(exercise.equipment)".lowercased()
            return words.allSatisfy { content.contains($0) }
        }
    }
}
