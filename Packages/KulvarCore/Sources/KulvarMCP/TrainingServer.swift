import Foundation
import KulvarModel
import MCP

/// Puts the tools, their view and the ready-made questions behind the Model Context Protocol.
public enum TrainingServer {
    static let viewURI = "ui://kulvar/view.html"

    private static let instructions = """
        Kulvar holds the user's own training history: runs, rides, swims and more. get_training_overview names where it comes from. All tools only read.
        - Start with get_training_overview for general questions. Look at the data before giving advice.
        - Times are local wall-clock times and weeks start on Monday. Field names carry their unit: _s is seconds.
        - Where training_load_is_estimated is true, Kulvar worked the load out from heart rate zones or time.
        - Fields that are missing were not recorded. Say so rather than guess.
        - Where a tool has a view, the user already sees its chart: explain it instead of repeating the numbers.
        - This is training data, not medical data. Pain, illness or odd heart rates are for a doctor.
        """

    /// `source` is asked for every request, so turning access off works at once. It throws a `Refusal` to say no.
    public static func make(
        version: String, language: ViewLanguage, now: @escaping @Sendable () -> Date = { Calendar.trainingNow() },
        source: @escaping @Sendable () async throws -> TrainingSource
    ) async throws -> Server {
        let server = Server(
            info: Implementation(name: "kulvar", version: version, title: "Kulvar"), instructions: instructions)
        let html = try String(contentsOf: Bundle.module.url(forResource: "view", withExtension: "html")!, encoding: .utf8)
            .replacingOccurrences(of: "{{language}}", with: language.rawValue)
        // Without a content policy of its own the page may not load anything from the internet, and it does not need to.
        let view = try UIResource(
            uri: viewURI, name: "view", html: html, title: "Kulvar", ui: UIResourceMetadata(prefersBorder: false))
        await server.serveAppResources([view])

        for spec in Toolbox.tools {
            var tool = Tool(
                name: spec.name, description: spec.description,
                inputSchema: Schema.object(spec.properties, required: spec.required), title: spec.title,
                annotations: [.readOnly, .idempotent, .openWorld(false)])
            if spec.name != Toolbox.samples.name { tool.ui = UIToolMetadata(resourceURI: viewURI) }
            await server.addTool(tool) { arguments, _ in
                let unknown = Set(arguments.keys).subtracting(spec.properties.keys)
                guard unknown.isEmpty else {
                    throw Refusal("\(spec.name) does not have: \(unknown.sorted().joined(separator: ", ")).")
                }
                let toolbox = try await Toolbox(try await source(), words: Words(language: language), now: now())
                return try await spec.run(toolbox, Arguments(values: arguments)).result()
            }
        }
        for question in questions {
            await server.addPrompt(Prompt(name: question.name, title: question.title(language), description: nil)) { _, _ in
                GetPrompt.Result(messages: [.user(.text(question.text(language)))])
            }
        }
        return server
    }

    private struct Question: Sendable {
        var name: String
        var titles: (String, String)
        var texts: (String, String)
        func title(_ language: ViewLanguage) -> String { language == .tr ? titles.1 : titles.0 }
        func text(_ language: ViewLanguage) -> String { language == .tr ? texts.1 : texts.0 }
    }

    private static let questions = [
        Question(
            name: "weekly_review", titles: ("Review my week", "Haftamı değerlendir"),
            texts: (
                "Review my last seven days of training with Kulvar. What went well, how did the load change against the weeks before, and what is the one thing to change next week?",
                "Kulvar ile son yedi günlük antrenmanımı değerlendir. Ne iyi gitti, yük önceki haftalara göre nasıl değişti ve gelecek hafta değiştirmem gereken tek şey ne?"
            )),
        Question(
            name: "plan_next_week", titles: ("Plan my next week", "Gelecek haftamı planla"),
            texts: (
                "Plan my next seven days of training. Look at my form, the last six weeks of volume and my goals in Kulvar first. Ask me about fixed days and races before you write the plan, and say why each hard day is where it is.",
                "Önümüzdeki yedi günlük antrenmanımı planla. Önce Kulvar'daki formuma, son altı haftanın hacmine ve hedeflerime bak. Planı yazmadan önce sabit günlerimi ve yarışlarımı sor, her zor günün neden orada olduğunu söyle."
            )),
        Question(
            name: "last_activity", titles: ("Analyse my last activity", "Son aktivitemi incele"),
            texts: (
                "Analyse my latest activity in Kulvar: pacing, heart rate and power over time, and how it compares with similar ones from the last months.",
                "Kulvar'daki son aktivitemi incele: tempo, nabız ve gücün zaman içindeki değişimi ve son aylardaki benzerlerine göre durumu."
            )),
    ]
}
