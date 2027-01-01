import Foundation
import KulvarModel
import KulvarStats
import WidgetKit

/// Where the widgets and the watch get their numbers from.
protocol WidgetOutput: Sendable {
    func write(_ digest: TrainingDigest) throws
    func delete()
    /// Has widgets and the watch look again.
    @MainActor func announce()
}

struct SystemWidgets: WidgetOutput {
    func write(_ digest: TrainingDigest) throws { try WidgetFile.write(digest) }
    func delete() { WidgetFile.delete() }
    func announce() {
        WidgetCenter.shared.reloadAllTimelines()
        #if os(iOS)
            WatchLink.shared.update()
        #endif
    }
}

/// Makes the digest and hands it over. What was begun for an account that is gone by now is thrown away: writing and
/// deleting happen on one actor, which knows whose turn it is.
@MainActor
final class WidgetPublisher {
    private actor Writer {
        let output: any WidgetOutput
        var turn = 0
        init(_ output: any WidgetOutput) { self.output = output }

        func write(_ digest: TrainingDigest, turn: Int) -> Bool {
            guard turn == self.turn else { return false }
            return (try? output.write(digest)) != nil
        }

        func delete(next turn: Int) {
            self.turn = turn
            output.delete()
        }
    }

    private let output: any WidgetOutput
    private let writer: Writer
    private let personal: PersonalDataStore
    private let showsDemo: Bool
    private var session: Session?
    private var turn = 0
    /// Two in a row may finish in another order. Only the newest counts.
    private var request = 0

    /// `showsDemo`: in the simulator the demo is wanted. On a Mac's desktop it would replace the person's own.
    init(_ output: any WidgetOutput, personal: PersonalDataStore, showsDemo: Bool) {
        self.output = output
        self.personal = personal
        self.showsDemo = showsDemo
        writer = Writer(output)
    }

    func open(_ session: Session) { self.session = session }

    func update() async {
        guard let session, !session.isDemo || showsDemo else { return }
        let turn = turn
        request += 1
        let request = request
        guard let activities = try? await session.store.activities() else { return }
        let updated = try? await session.store.date(for: .lastSync)
        let (goals, races) = (personal.goals.all, personal.races.all)
        let language = Bundle.main.preferredLocalizations.first ?? "en"
        #if os(iOS)
            // For the watch. On a Mac the widgets' file lies where other apps can read it.
            let body = personal.body
            let (days, weights, weightGoal) = (body.days, body.showsWeight ? body.trend : nil, body.goal)
        #endif
        let digest = await inBackground {
            let now = Calendar.trainingNow()
            var digest = TrainingDigest(activities: activities, goals: goals, races: races, updated: updated, language: language, now: now)
            #if os(iOS)
                digest.add(days: days, weights: weights, goal: weightGoal, now: now)
            #endif
            return digest
        }
        guard request == self.request, await writer.write(digest, turn: turn), turn == self.turn else { return }
        output.announce()
    }

    /// Nothing about the account is shown after this.
    func close() async {
        guard let session else { return }
        self.session = nil
        guard !session.isDemo || showsDemo else { return }
        turn += 1
        await writer.delete(next: turn)
        output.announce()
    }
}
