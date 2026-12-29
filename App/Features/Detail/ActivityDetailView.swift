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
        ScrollView {
            VStack(spacing: Theme.spacing) {
                ActivityHero(activity: activity, profile: profile, cursor: cursor)
                details
                    .padding(.horizontal, Theme.spacing)
                    .frame(maxWidth: 1240)
            }
            .padding(.bottom, Theme.spacing)
        }
        .ignoresSafeArea(edges: .top)
        .background(Theme.background)
        .navigationTitle(activity.name)
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .principal) { Text(verbatim: "") } }
        #endif
        .task(id: activity.id) { await load() }
        .accessibilityIdentifier("screen-detail")
    }

    private var profile: TrackProfile? {
        if case .loaded(_, let profile) = content { profile } else { nil }
    }

    @ViewBuilder private var details: some View {
        switch content {
        case .loading:
            Columns {
                Card { ProgressView("Loading map and charts").frame(maxWidth: .infinity, minHeight: 220) }
            } side: {
                SummaryTiles(activity: activity)
            }
        case .loaded(let track, let profile):
            VStack(spacing: Theme.spacing) {
                Columns {
                    TrackCharts(profile: profile, sport: activity.sport, cursor: cursor)
                    if !track.lengths.isEmpty { PoolLengthsCard(lengths: track.lengths) }
                } side: {
                    SummaryTiles(activity: activity)
                    HeartRateZonesCard(seconds: activity.heartRateZoneSeconds)
                }
                if track.laps.count > 1 { LapsCard(laps: track.laps, sport: activity.sport) }
            }
        case .noFile:
            SummaryTiles(activity: activity)
            Card {
                Text("This activity has no recorded file, so there is no map or chart.")
                    .foregroundStyle(Theme.secondary)
            }
        case .failed(let failure):
            SummaryTiles(activity: activity)
            Card {
                Text(failure.message).fixedSize(horizontal: false, vertical: true)
                Button("Try again") { Task { await load() } }
            }
        }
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

/// What did not make it into the hero.
private struct SummaryTiles: View {
    var activity: Activity

    var body: some View {
        Card("Details") {
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 128), spacing: 16, alignment: .leading)],
                alignment: .leading, spacing: 18
            ) {
                if activity.elevationGain > 0 {
                    StatTile(title: "Climb", value: Format.metres(activity.elevationGain))
                }
                if let value = activity.averageHeartRate {
                    StatTile(title: "Heart rate", value: "\(Format.whole(value)) bpm")
                }
                if let value = activity.averagePower { StatTile(title: "Power", value: "\(Format.whole(value)) W") }
                if let value = activity.normalizedPower {
                    StatTile(title: "Normalized power", value: "\(Format.whole(value)) W")
                }
                if let value = activity.calories, value > 0 {
                    StatTile(title: "Calories", value: "\(Format.whole(value)) kcal")
                }
                if let value = activity.trainingLoad { StatTile(title: "Training load", value: Format.whole(value)) }
            }
        }
        .accessibilityRegion("summary")
    }
}
