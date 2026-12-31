import KulvarModel
import KulvarStats
import SwiftUI

/// One activity: its numbers right away, then map and charts once the file is read.
struct ActivityDetailView: View {
    var activity: Activity
    @Environment(AppModel.self) private var model
    @State private var content = Content.loading
    @State private var cursor = TrackCursor()
    @State private var readings = Readings()

    private enum Content {
        case loading
        case loaded(Loaded)
        case noFile
        case failed(SyncFailure)
    }

    private struct Loaded {
        var track: Track
        var profile: TrackProfile
        var powerBests: [Int: Double]
        var powerBestsBefore: [Int: Double] = [:]
        var drift: Double?
    }

    var body: some View {
        ScrollViewReader { scroller in
            ScrollView {
                VStack(spacing: Theme.spacing) {
                    ActivityHero(activity: activity, profile: loaded?.profile, cursor: cursor)
                    Group {
                        JournalCard(activity: activity)
                        details(scroller)
                    }
                    .padding(.horizontal, Theme.spacing)
                    .frame(maxWidth: 1240)
                }
                .padding(.bottom, Theme.spacing)
            }
        }
        .background(Theme.background)
        #if os(iOS)
            // The name stands below the map, which reaches to the top of the screen.
            .ignoresSafeArea(edges: .top)
            .navigationTitle(Text(verbatim: ""))
            .navigationBarTitleDisplayMode(.inline)
        #else
            .navigationTitle(activity.name)
        #endif
        .toolbar {
            #if os(iOS)
                // A picture needs no recording, only a moment for the route if there is one.
                if !isLoading { exportItem }
            #else
                if loaded != nil { exportItem }
            #endif
        }
        .task(id: activity.id) { await load() }
        .accessibilityIdentifier("screen-detail")
    }

    private var exportItem: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            ExportMenu(activity: activity, track: loaded?.track, profile: loaded?.profile)
        }
    }

    private var isLoading: Bool { if case .loading = content { true } else { false } }

    private var loaded: Loaded? {
        if case .loaded(let loaded) = content { loaded } else { nil }
    }

    @ViewBuilder private func details(_ scroller: ScrollViewProxy) -> some View {
        switch content {
        case .loading:
            Columns {
                Card { ProgressView("Loading map and charts").frame(maxWidth: .infinity, minHeight: 220) }
            } side: {
                SummaryTiles(activity: activity, readings: readings)
            }
        case .loaded(let loaded):
            let (track, profile) = (loaded.track, loaded.profile)
            let choose = { (index: Int?) in
                cursor.lap = index
                cursor.lapPoints = index.map { profile.points(in: track.laps[$0]) } ?? []
            }
            VStack(spacing: Theme.spacing) {
                Columns {
                    VStack(spacing: Theme.spacing) {
                        LapBar(laps: track.laps, sport: activity.sport, cursor: cursor, choose: choose)
                        TrackCharts(profile: profile, sport: activity.sport, cursor: cursor)
                    }
                    .background(alignment: .top) { Color.clear.frame(height: 1).id("charts") }
                    if isOnFoot { RunningFormCard(readings: readings, profile: profile, cursor: cursor) }
                    PowerCurveCard(bests: loaded.powerBests, before: loaded.powerBestsBefore)
                    if !track.lengths.isEmpty { PoolLengthsCard(lengths: track.lengths) }
                } side: {
                    SummaryTiles(activity: activity, readings: readings, drift: loaded.drift)
                    if activity.sport == .swim { StrokeCard(readings: readings) }
                    ZonesCard(kind: .heartRate, seconds: activity.heartRateZoneSeconds)
                    ZonesCard(kind: .power, seconds: activity.powerZoneSeconds)
                }
                if track.laps.count > 1 { 
                    LapsCard(laps: track.laps, sport: activity.sport, cursor: cursor) { index in
                        choose(cursor.lap == index ? nil : index)
                        // The page runs under the toolbar, so stop short of its top edge.
                        if cursor.lap != nil { withAnimation { scroller.scrollTo("charts", anchor: UnitPoint(x: 0.5, y: 0.15)) } }
                    }
                }
            }
        case .noFile:
            SummaryTiles(activity: activity, readings: readings)
            if isOnFoot { RunningFormCard(readings: readings, cursor: cursor) }
            if activity.sport == .swim { StrokeCard(readings: readings) }
            Card {
                Text("This activity has no recording, so there is no map or chart.")
                    .foregroundStyle(Theme.secondary)
            }
        case .failed(let failure):
            SummaryTiles(activity: activity, readings: readings)
            Card {
                Text(failure.message(for: model.source)).fixedSize(horizontal: false, vertical: true)
                Button("Try again") { Task { await load() } }
            }
        }
    }

    private var isOnFoot: Bool { activity.sport == .run || activity.sport == .walk }

    private func load() async {
        content = .loading
        readings = await model.readings(of: activity)
        do {
            guard let track = try await model.track(for: activity) else { return content = .noFile }
            let sport = activity.sport
            var loaded = await Task.detached {
                Loaded(
                    track: track, profile: TrackProfile(track), powerBests: PowerCurve.bests(of: track),
                    drift: AerobicDrift.value(of: track, sport: sport))
            }.value
            readings.fill(from: loaded.track, sport: sport)
            if !loaded.powerBests.isEmpty { loaded.powerBestsBefore = await model.powerBests(before: activity) }
            content = .loaded(loaded)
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
    /// The chosen lap and its stretch of the track.
    var lap: Int?
    var lapPoints: [TrackProfile.Point] = []
}

/// What did not make it into the hero.
private struct SummaryTiles: View {
    var activity: Activity
    var readings: Readings
    var drift: Double?

    var body: some View {
        Card("Details", subtitle: readings.benefitTitle) {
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
                if let value = activity.maxHeartRate {
                    StatTile(title: "Highest heart rate", value: "\(Format.whole(value)) bpm")
                }
                if let value = activity.averagePower { StatTile(title: "Power", value: "\(Format.whole(value)) W") }
                if let value = activity.normalizedPower {
                    StatTile(title: "Normalized power", value: "\(Format.whole(value)) W")
                }
                if let value = readings.maxPower { StatTile(title: "Highest power", value: "\(Format.whole(value)) W") }
                if activity.sport == .ride, let value = readings.cadence {
                    StatTile(title: "Cadence", value: "\(Format.whole(value)) rpm")
                }
                if let value = readings.intensity {
                    StatTile(title: "Intensity", value: value.formatted(.number.precision(.fractionLength(2))))
                }
                if let value = readings.stressScore { StatTile(title: "Stress score", value: Format.whole(value)) }
                if activity.elevationGain > 0, let value = Format.effort(readings.flatSpeed, sport: activity.sport) {
                    StatTile(title: "Pace on the flat", value: value)
                }
                if let value = readings.sets { StatTile(title: "Sets", value: "\(value)") }
                if let value = readings.repetitions { StatTile(title: "Repetitions", value: "\(value)") }
                if let value = activity.calories, value > 0 {
                    StatTile(title: "Calories", value: "\(Format.whole(value)) kcal")
                }
                if let value = activity.trainingLoad { StatTile(title: "Training load", value: Format.whole(value)) }
                if let value = readings.aerobicEffect { StatTile(title: "Aerobic effect", value: Format.tenths(value)) }
                if let value = readings.anaerobicEffect { StatTile(title: "Anaerobic effect", value: Format.tenths(value)) }
                if let value = activity.vo2Max { StatTile(title: "VO₂ max", value: Format.whole(value)) }
                if let value = readings.respiration {
                    StatTile(title: "Breaths a minute", value: Format.whole(value))
                }
                if let value = readings.temperature { StatTile(title: "Temperature", value: Format.degrees(value)) }
                if let drift { StatTile(title: "Heart rate drift", value: Format.percent(drift)) }
            }
            if drift != nil {
                Text(activity.sport == .ride
                    ? "Drift is how much less power each heartbeat gave in the second half. Under 5% is a steady effort."
                    : "Drift is how much less speed each heartbeat gave in the second half. Under 5% is a steady effort.")
                    .font(.caption)
                    .foregroundStyle(Theme.secondary)
            }
        }
        .accessibilityRegion("summary")
    }
}
