import KulvarModel
import KulvarStats
import SwiftUI

/// One activity: its numbers right away, then map and charts once the file is read.
struct ActivityDetailView: View {
    var activity: Activity
    @Environment(AppModel.self) private var model
    @State private var content = Content.loading
    @State private var cursor = TrackCursor()

    private enum Content {
        case loading
        case loaded(Track, TrackProfile)
        case noFile
        case failed(SyncFailure)
    }

    var body: some View {
        Page(title: LocalizedStringResource(stringLiteral: activity.name)) {
            header
            SummaryTiles(activity: activity)
            switch content {
            case .loading:
                Card { ProgressView("Loading map and charts").frame(maxWidth: .infinity, minHeight: 220) }
            case .loaded(let track, let profile):
                if profile.hasRoute { RouteMapCard(profile: profile, cursor: cursor) }
                TrackCharts(profile: profile, sport: activity.sport, cursor: cursor)
                if !track.lengths.isEmpty { PoolLengthsCard(lengths: track.lengths) }
                HeartRateZonesCard(seconds: activity.heartRateZoneSeconds)
                if track.laps.count > 1 { LapsCard(laps: track.laps, sport: activity.sport) }
            case .noFile:
                Card { Text("This activity has no recorded file, so there is no map or chart.").foregroundStyle(Theme.secondary) }
            case .failed(let failure):
                Card {
                    Text(failure.message).fixedSize(horizontal: false, vertical: true)
                    Button("Try again") { Task { await load() } }
                }
            }
        }
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
        .task(id: activity.id) { await load() }
        .accessibilityIdentifier("screen-detail")
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: activity.sport.symbol).foregroundStyle(Theme.color(activity.sport))
            Text(
                [Format.dayAndTime(activity.localStart), activity.locationName].compactMap { $0 }
                    .joined(separator: " · ")
            )
            .foregroundStyle(Theme.secondary)
        }
        .font(.subheadline)
    }

    private func load() async {
        content = .loading
        do {
            guard let track = try await model.track(for: activity) else { return content = .noFile }
            let profile = await Task.detached { TrackProfile(track) }.value
            content = .loaded(track, profile)
        } catch where SyncFailure.isCancellation(error) {
        } catch {
            content = .failed(SyncFailure(error))
        }
    }
}

/// The distance or time all views of a track point at. Kept apart so moving it redraws only the markers.
@MainActor @Observable
final class TrackCursor {
    var point: TrackProfile.Point?
}

private struct SummaryTiles: View {
    var activity: Activity

    var body: some View {
        Card {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 128), spacing: 16, alignment: .leading)], alignment: .leading, spacing: 18) {
                if activity.distance > 0 { StatTile(title: "Distance", value: Format.distance(activity)) }
                StatTile(title: "Time", value: Format.clock(activity.duration))
                if let effort = Format.effort(activity.averageSpeed, sport: activity.sport) {
                    StatTile(title: activity.sport == .ride ? "Speed" : "Pace", value: effort)
                }
                if activity.elevationGain > 0 { StatTile(title: "Climb", value: Format.metres(activity.elevationGain)) }
                if let value = activity.averageHeartRate { StatTile(title: "Heart rate", value: "\(Format.whole(value)) bpm") }
                if let value = activity.averagePower { StatTile(title: "Power", value: "\(Format.whole(value)) W") }
                if let value = activity.normalizedPower { StatTile(title: "Normalized power", value: "\(Format.whole(value)) W") }
                if let value = activity.calories, value > 0 { StatTile(title: "Calories", value: "\(Format.whole(value)) kcal") }
                if let value = activity.trainingLoad { StatTile(title: "Training load", value: Format.whole(value)) }
            }
        }
        .accessibilityRegion("summary")
    }
}
