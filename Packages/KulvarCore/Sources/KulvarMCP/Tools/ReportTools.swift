import Foundation
import KulvarModel
import KulvarStats
import MCP

// Tools about weeks, months and years.

extension Toolbox {
    static let overview = ToolSpec(
        name: "get_training_overview", title: "Training overview",
        description: """
            Where training stands today: this week and this year against the same days of the last one, form, goals, \
            coming races and the latest activities. Start here for general questions.
            """
    ) { toolbox, _ in
        let activities = toolbox.activities
        let words = toolbox.words
        let week = Period(.week, containing: toolbox.now)
        let year = Period(.year, containing: toolbox.now)
        let weeks = TrainingStats.compare(activities, week, with: week.shifted(by: -1), now: toolbox.now)
        let years = TrainingStats.compare(activities, year, with: year.shifted(by: -1), now: toolbox.now)
        let sports = CalendarWeek.weeks(activities, last: 1, now: toolbox.now)[0].sports
        let form = toolbox.days.last
        let goals = toolbox.source.goals.map { ($0, GoalProgress($0, activities: activities, now: toolbox.now)) }

        let races = toolbox.source.races.upcoming(now: toolbox.now)

        let facts = Facts.object([
            "today": Facts.day(toolbox.now), "source": .string(toolbox.source.name),
            "is_demo_data": toolbox.source.isDemo ? true : nil,
            "last_sync": try await toolbox.source.store.date(for: .lastSync).map { Facts.time(Calendar.trainingNow($0)) },
            "activities_in_total": .int(activities.count),
            "this_week": Facts.totals(weeks.current), "last_week_same_days": Facts.totals(weeks.previous),
            "this_week_by_sport": .object(
                Dictionary(uniqueKeysWithValues: sports.map { ($0.sport.rawValue, Facts.totals($0.totals)) })),
            "this_year": Facts.totals(years.current), "last_year_same_days": Facts.totals(years.previous),
            "form": form.map(Facts.form), "form_meaning": form.map { .string(Words(language: .en).form(Fitness.state($0))) },
            "goals": .array(goals.map(Facts.goal)),
            "coming_races": .array(races.map { Facts.race($0, now: toolbox.now) }),
            "latest_activities": .array(activities.prefix(5).map { Facts.activity($0, load: toolbox.load) }),
        ])
        var view = ViewModel(
            title: words("This week", "Bu hafta"), figure: words.duration(weeks.current.duration),
            sentence: toolbox.change(weeks, .duration, than: words("last week by this day", "geçen haftanın aynı gününe")))
        view.tiles = [
            .init(label: words("This year", "Bu yıl"), value: words.value(years.current.distance, of: .distance)),
            .init(label: words("Last year by now", "Geçen yıl bugün"), value: words.value(years.previous.distance, of: .distance)),
        ]
        if let form { view.tiles.append(.init(label: words("Form", "Form"), value: words.signed(form.form))) }
        for (goal, progress) in goals {
            view.tiles.append(
                .init(
                    label: "\(words("Goal", "Hedef")) · \(words.name(goal.granularity))", value: words.percent(progress.share)))
        }
        if let race = races.first {
            let days = race.daysLeft(now: toolbox.now)
            view.tiles.append(.init(label: race.title, value: words("\(days) days", "\(days) gün")))
        }
        view.rows = activities.prefix(5).map(toolbox.row)
        return Answer(facts, view)
    }

    static let volume = ToolSpec(
        name: "get_volume", title: "Training volume",
        description: """
            Totals for each of the last weeks, months or years: sessions, time, distance, climb, training load and time in \
            heart rate zones, with a split by sport. Rest weeks are included. The last period is still running.
            """,
        properties: [
            "granularity": Schema.choice(Granularity.self, "Length of a period. Default: week."),
            "count": Schema.integer(1...104, "How many periods, ending with the current one. Default: 12."),
            "sport": Schema.choice(Sport.self, "Only this sport. Default: all."),
            "metric": Schema.choice(Metric.self, "What the chart shows. All of them are in the data. Default: duration."),
        ]
    ) { toolbox, arguments in
        let words = toolbox.words
        let granularity = try arguments.choice("granularity", Granularity.self) ?? .week
        let count = try arguments.integer("count", default: 12, in: 1...104)
        let sport = try arguments.choice("sport", Sport.self)
        let metric = try arguments.choice("metric", Metric.self) ?? .duration
        let activities = toolbox.activities(sport)
        let volume = TrainingStats.volume(activities, by: granularity, last: count, now: toolbox.now)
        let byPeriod = Dictionary(grouping: volume.buckets, by: \.period)
        let done = Dictionary(grouping: activities) { Period(granularity, containing: $0.localStart) }

        let facts = Facts.object([
            "granularity": .string(granularity.rawValue), "sport": .string(sport?.rawValue ?? "all"),
            "periods": .array(
                volume.periods.map { period in
                    let group = done[period] ?? []
                    return Facts.object([
                        "start": Facts.day(period.start), "is_running": period.contains(toolbox.now) ? true : nil,
                        "total": Facts.totals(Totals(group)),
                        "training_load": Facts.number(group.reduce(0) { $0 + (toolbox.load.values[$1.id] ?? 0) }),
                        "hr_zone_s": Facts.zones(Facts.sumZones(group)),
                        "by_sport": sport == nil
                            ? .object(
                                Dictionary(
                                    uniqueKeysWithValues: (byPeriod[period] ?? []).map {
                                        ($0.sport.rawValue, Facts.totals($0.totals))
                                    })) : nil,
                    ])
                }),
        ])

        // The running period would pull the average down.
        let finished = volume.periods.filter { !$0.contains(toolbox.now) }
        let sum = finished.reduce(0) { $0 + Totals(done[$1] ?? [])[metric] }
        var view = ViewModel(
            title: "\(words("Volume", "Hacim")) · \(words.name(metric))",
            figure: words.value(finished.isEmpty ? 0 : sum / Double(finished.count), of: metric),
            sentence: words(
                "on an average \(words.name(granularity).lowercased())", "ortalama bir \(words.name(granularity).lowercased())"))
        view.controls = Granularity.allCases.map { choice in
            var call = ["granularity": choice.rawValue, "metric": metric.rawValue, "count": choice == .year ? "5" : "12"]
            call["sport"] = sport?.rawValue
            return .init(
                label: words.name(choice), isSelected: choice == granularity, call: .init(tool: "get_volume", arguments: call))
        }
        let labels = volume.periods.map(words.title)
        let sports = Sport.allCases.filter { sport in volume.buckets.contains { $0.sport == sport } }
        view.charts = [
            .init(
                kind: .bars, labels: labels,
                series: sports.map { sport in
                    .init(
                        name: words.name(sport), color: Palette.color(sport),
                        values: volume.periods.map { period in
                            Self.scaled(byPeriod[period]?.first { $0.sport == sport }?.totals[metric] ?? 0, metric)
                        })
                }, format: metric == .duration ? .duration : .number, unit: Self.unit(metric))
        ]
        return Answer(facts, view)
    }

    static let compare = ToolSpec(
        name: "compare_periods", title: "Compare periods",
        description: """
            Two weeks, months or years side by side. When one of them is still running, both are cut to the same number \
            of days, so the comparison is fair.
            """,
        properties: [
            "granularity": Schema.choice(Granularity.self, "Length of the periods. Default: year."),
            "current": Schema.day("Any day in the first period. Default: today."),
            "previous": Schema.day("Any day in the period to compare with. Default: the period before."),
            "sport": Schema.choice(Sport.self, "Only this sport. Default: all."),
            "metric": Schema.choice(Metric.self, "What the chart shows. All of them are in the data. Default: distance."),
        ]
    ) { toolbox, arguments in
        let words = toolbox.words
        let granularity = try arguments.choice("granularity", Granularity.self) ?? .year
        let sport = try arguments.choice("sport", Sport.self)
        let metric = try arguments.choice("metric", Metric.self) ?? .distance
        let current = Period(granularity, containing: try arguments.day("current") ?? toolbox.now)
        let previous = try arguments.day("previous").map { Period(granularity, containing: $0) } ?? current.shifted(by: -1)
        let activities = toolbox.activities(sport)
        let result = TrainingStats.compare(activities, current, with: previous, now: toolbox.now)
        let lengths = [current.elapsed(like: previous, at: toolbox.now), previous.elapsed(like: current, at: toolbox.now)]

        let facts = Facts.object([
            "granularity": .string(granularity.rawValue), "sport": .string(sport?.rawValue ?? "all"),
            "current": ["from": Facts.day(lengths[0].start), "to": Facts.day(lengths[0].end - 1), "total": Facts.totals(result.current)],
            "previous": ["from": Facts.day(lengths[1].start), "to": Facts.day(lengths[1].end - 1), "total": Facts.totals(result.previous)],
            "change": .object(
                Dictionary(
                    uniqueKeysWithValues: Metric.allCases.compactMap { metric in
                        Facts.number(result.change(metric).map { $0 * 100 }).map { ("\(metric.rawValue)_percent", $0) }
                    })),
        ])
        var view = ViewModel(
            title: [sport.map(words.name), words.title(current)].compactMap(\.self).joined(separator: " · "),
            figure: words.value(result.current[metric], of: metric),
            sentence: toolbox.change(result, metric, than: words(words.title(previous), "\(words.title(previous)) dönemine")))
        view.controls = Metric.allCases.map { choice in
            var call = [
                "granularity": granularity.rawValue, "metric": choice.rawValue,
                "current": words.date(current.start, "yyyy-MM-dd"), "previous": words.date(previous.start, "yyyy-MM-dd"),
            ]
            call["sport"] = sport?.rawValue
            return .init(
                label: words.name(choice), isSelected: choice == metric, call: .init(tool: "compare_periods", arguments: call))
        }
        let lines = [current, previous].map { TrainingStats.cumulative(activities, metric: metric, in: $0, now: toolbox.now) }
        let length = lines.map(\.count).max() ?? 0
        // A year has more days than the chart has pixels to spare.
        let step = max(length / 120, 1)
        let days = Array(stride(from: 0, to: length, by: step))
        view.charts = [
            .init(
                kind: .lines,
                labels: days.map { day in
                    let date = current.start.addingTimeInterval(Double(day) * 86_400)
                    return granularity == .week ? words.date(date, "EEE") : words.date(date, "d MMM")
                },
                series: zip([current, previous], lines).enumerated().map { index, line in
                    .init(
                        name: words.title(line.0), color: index == 0 ? Palette.accent : Palette.grey,
                        values: days.map { $0 < line.1.count ? Self.scaled(line.1[$0].value, metric) : nil })
                }, format: metric == .duration ? .duration : .number, unit: Self.unit(metric))
        ]
        return Answer(facts, view)
    }

    static let form = ToolSpec(
        name: "get_form", title: "Fitness and form",
        description: """
            Fitness (42-day average of training load), fatigue (7-day average) and form (the gap between them as the day \
            began) for each of the last days. Use it to judge how hard someone can train or whether they are ready to race. \
            It knows nothing about sleep, stress or illness.
            """,
        properties: ["days": Schema.integer(7...730, "How many days, ending today. Default: 90.")]
    ) { toolbox, arguments in
        let words = toolbox.words
        let count = try arguments.integer("days", default: 90, in: 7...730)
        guard let today = toolbox.days.last else { throw Refusal.notConnected }
        let days = Array(toolbox.days.suffix(count))
        // A long range is given week by week: enough for the trend and far less to read.
        let step = count > 120 ? 7 : 1
        let given = days.reversed().enumerated().filter { $0.offset % step == 0 }.map(\.element).reversed()

        let facts = Facts.object([
            "today": Facts.form(today), "meaning": .string(Words(language: .en).form(Fitness.state(today))),
            "fitness_change_last_7_days": Facts.number(
                today.fitness - (toolbox.days.dropLast(7).last ?? today).fitness, digits: 1),
            "activities_with_estimated_load": .int(toolbox.load.estimated.count),
            "activities_in_total": .int(toolbox.activities.count), "days_between_entries": .int(step),
            "days": .array(given.map(Facts.form)),
        ])
        var view = ViewModel(title: "Form", figure: words.signed(today.form), sentence: words.form(Fitness.state(today)))
        view.controls = [(90, words("3 months", "3 ay")), (180, words("6 months", "6 ay")), (365, words("1 year", "1 yıl"))]
            .map { days, label in
                .init(label: label, isSelected: days == count, call: .init(tool: "get_form", arguments: ["days": "\(days)"]))
            }
        view.tiles = [
            .init(label: words("Fitness", "Kondisyon"), value: words.number(today.fitness)),
            .init(label: words("Fatigue", "Yorgunluk"), value: words.number(today.fatigue)),
        ]
        let shown = days.enumerated().filter { ($0.offset - days.count + 1) % max(days.count / 180, 1) == 0 }.map(\.element)
        let labels = shown.map { words.date($0.date, "d MMM") }
        view.charts = [
            .init(
                kind: .lines, labels: labels,
                series: [
                    .init(name: words("Fitness", "Kondisyon"), color: Palette.blue, values: shown.map { $0.fitness.rounded() }),
                    .init(name: words("Fatigue", "Yorgunluk"), color: Palette.red, values: shown.map { $0.fatigue.rounded() }),
                ]),
            .init(
                title: "Form", kind: .area, labels: labels,
                series: [.init(name: "Form", color: Palette.blue, values: shown.map { $0.form.rounded() })]),
        ]
        if !toolbox.load.estimated.isEmpty {
            view.note = words(
                "The training load of \(toolbox.load.estimated.count) of \(toolbox.activities.count) activities is estimated.",
                "\(toolbox.activities.count) aktivitenin \(toolbox.load.estimated.count) tanesinde antrenman yükü tahminidir.")
        }
        return Answer(facts, view)
    }

    private static func scaled(_ value: Double, _ metric: Metric) -> Double {
        metric == .distance ? (value / 100).rounded() / 10 : value.rounded()
    }

    private static func unit(_ metric: Metric) -> String {
        switch metric {
        case .distance: "km"
        case .elevation: "m"
        case .duration, .count: ""
        }
    }

    /// "12 % more than last week by this day".
    private func change(_ comparison: TrainingStats.Comparison, _ metric: Metric, than other: String) -> String? {
        guard let change = comparison.change(metric) else { return nil }
        guard abs(change) >= 0.005 else { return words("The same as \(other)", "\(other) göre aynı").capitalizedFirst }
        let size = words.percent(abs(change))
        let sentence =
            change > 0
            ? words("\(size) more than \(other)", "\(other) göre \(size) fazla")
            : words("\(size) less than \(other)", "\(other) göre \(size) az")
        return sentence.capitalizedFirst
    }
}

extension String {
    fileprivate var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

extension Facts {
    static func race(_ race: Race, now: Date) -> Value {
        object([
            "title": .string(race.title), "date": day(race.day), "days_left": .int(race.daysLeft(now: now)),
            "type": .string(race.kind.rawValue), "sport": .string(race.sport.rawValue),
            "note": race.note.isEmpty ? nil : .string(race.note), "goals": .array(race.goals.map(Value.string)),
            "place": race.place.isEmpty ? nil : .string(race.place),
            "checklist": race.tasks.isEmpty
                ? nil
                : .array(
                    race.tasks.map {
                        object(["task": .string($0.title), "done": .bool($0.isDone), "reminder": $0.reminder.map { day($0) }])
                    }),
        ])
    }

    static func goal(_ goal: Goal, _ progress: GoalProgress) -> Value {
        func amount(_ value: Double) -> Value? {
            goal.metric == .distance ? number(value / 1000, digits: 1) : number(value)
        }
        let unit =
            switch goal.metric {
            case .distance: "km"
            case .duration: "seconds"
            case .elevation: "m"
            case .count: "sessions"
            }
        return object([
            "every": .string(goal.granularity.rawValue), "sport": .string(goal.sport?.rawValue ?? "all"),
            "metric": .string(goal.metric.rawValue), "unit": .string(unit), "target": amount(goal.target),
            "done": amount(progress.done), "expected_at_even_pace": amount(progress.expected),
            "period_ends": day(progress.period.interval.end - 1),
        ])
    }
}
