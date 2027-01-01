import Foundation
import KulvarModel
import KulvarStats
import KulvarWorkouts
import Observation

/// What was asked to be shown, from a widget, a card, a reminder or another app, until it is.
@MainActor @Observable
final class AppRouter {
    /// The screen a widget or a card asked for.
    var screen: Destination?
    /// What the activities screen should show.
    var filter: ActivityFilter?
    /// The race a reminder was about.
    var race: Race.ID?
    var workout: Workout.ID?
    /// The activity Siri or a search was asked for.
    var activity: Activity?
    /// A file that was sent to Kulvar and has to be read first.
    var file: URL?

    /// Opens the activities screen on a part of the training.
    func showActivities(_ filter: ActivityFilter) {
        self.filter = filter
        screen = .activities
    }

    func showActivity(_ activity: Activity) {
        self.activity = activity
        screen = .activities
    }

    func showRace(_ id: Race.ID) {
        race = id
        screen = .plan
    }

    func showWorkout(_ id: Workout.ID) {
        workout = id
        screen = .plan
    }

    func open(_ url: URL) {
        if url.isFileURL { file = url } else if url.scheme == WidgetFile.scheme { screen = url.host().flatMap(Destination.init) }
    }
}
