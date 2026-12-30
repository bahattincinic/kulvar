import Foundation

/// A swimming exercise that isolates one part of a stroke.
public struct Drill: Identifiable, Decodable, Equatable, Hashable, Sendable {
    public var id: String
    public var stroke: Stroke
    public var focus: Focus
    /// 1 for beginners to 3 for experienced swimmers.
    public var level: Int
    public var equipment: [Equipment]
    public var name: Words
    public var aim: Words
    public var steps: Lists
    /// The mistake to look out for.
    public var watch: Words

    public enum Stroke: String, CaseIterable, Decodable, Sendable { case freestyle, backstroke, breaststroke, butterfly, any }
    public enum Focus: String, CaseIterable, Decodable, Sendable {
        case body, kick, catching = "catch", recovery, rotation, timing, breathing, openWater, turns
    }
    public enum Equipment: String, CaseIterable, Decodable, Sendable { case board, buoy, fins, snorkel }

    public struct Words: Decodable, Equatable, Hashable, Sendable {
        public var en: String
        public var tr: String
        public func text(turkish: Bool) -> String { turkish ? tr : en }
    }

    public struct Lists: Decodable, Equatable, Hashable, Sendable {
        public var en: [String]
        public var tr: [String]
        public func text(turkish: Bool) -> [String] { turkish ? tr : en }
    }
}

public enum DrillLibrary {
    public static let all: [Drill] = {
        guard let url = Bundle.module.url(forResource: "drills", withExtension: "json"),
            let drills = try? JSONDecoder().decode([Drill].self, from: Data(contentsOf: url))
        else { return [] }
        return drills
    }()

    private static let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    public static subscript(id: String) -> Drill? { byID[id] }
}
