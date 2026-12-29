import Foundation
import KulvarModel
import KulvarStats
import MCP

/// What a tool gives back: data for the model, and a view for the person where there is something to see.
struct Answer: Sendable {
    var facts: Value
    var view: ViewModel?

    init(_ facts: Value, _ view: ViewModel? = nil) {
        self.facts = facts
        self.view = view
    }

    static let viewKey = "app.kulvar/view"

    func result() throws -> CallTool.Result {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        // As text too, for assistants that read only that.
        let text = String(decoding: try encoder.encode(facts), as: UTF8.self)
        var meta: Metadata?
        if let view { meta = [Self.viewKey: try Value(encoding: view)] }
        return .structured(facts, content: [.text(text)], meta: meta)
    }
}

struct ToolSpec: Sendable {
    var name: String
    var title: String
    var description: String
    var properties: [String: Value] = [:]
    var required: [String] = []
    var run: @Sendable (Toolbox, Arguments) async throws -> Answer
}

/// The training data as it is for one request, and what most tools need from it.
struct Toolbox: Sendable {
    let source: TrainingSource
    let words: Words
    let now: Date
    let activities: [Activity]
    let load: TrainingLoad
    let days: [Fitness.Day]

    static let tools: [ToolSpec] = [overview, list, activity, samples, volume, compare, form, records, power]

    init(_ source: TrainingSource, words: Words, now: Date) async throws {
        self.source = source
        self.words = words
        self.now = now
        activities = try await source.store.activities()
        load = TrainingLoad(activities)
        days = Fitness.days(activities, load: load, now: now)
    }

    func activities(_ sport: Sport?) -> [Activity] {
        sport.map { sport in activities.filter { $0.sport == sport } } ?? activities
    }
}
