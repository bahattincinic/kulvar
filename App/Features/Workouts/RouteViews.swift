import KulvarModel
import KulvarStats
import KulvarStorage
import KulvarWorkouts
import SwiftUI

/// Opens the editor that fits: the map for a route, the form for everything else.
struct EditorCover: ViewModifier {
    @Binding var workout: Workout?

    private func only(_ isRoute: Bool) -> Binding<Workout?> {
        Binding {
            workout.flatMap { ($0.route != nil) == isRoute ? $0 : nil }
        } set: {
            if $0 == nil { workout = nil }
        }
    }

    func body(content: Content) -> some View {
        content
            .sheet(item: only(false)) { WorkoutEditor(workout: $0) }
            #if os(iOS)
                .fullScreenCover(item: only(true)) { RoutePlanner(workout: $0) }
            #else
                .sheet(item: only(true)) { RoutePlanner(workout: $0).frame(minWidth: 900, idealWidth: 1100, minHeight: 620, idealHeight: 780) }
            #endif
    }
}

/// Reads a file that was chosen or sent, and says so when there is nothing in it.
struct FileReceiver: ViewModifier {
    @Environment(AppRouter.self) private var router
    @Environment(TransferService.self) private var transfer
    @State private var failure: LocalizedStringResource?
    @State private var backup: URL?

    func body(content: Content) -> some View {
        content
            .modifier(ImportQuestion(file: $backup))
            .task(id: router.file) {
                guard let url = router.file else { return }
                if url.pathExtension == TransferFile.fileExtension {
                    (backup, router.file) = (url, nil)
                    return
                }
                do {
                    try await transfer.receive(url)
                } catch WorkoutFiles.Failure.empty {
                    failure = "It has no route and no steps."
                } catch {
                    failure = "Kulvar opens its own workouts and GPX, FIT and ZWO files."
                }
                router.file = nil
            }
            .alert(
                "This file could not be opened",
                isPresented: Binding {
                    failure != nil
                } set: {
                    if !$0 { failure = nil }
                }
            ) {
            } message: {
                if let failure { Text(failure) }
            }
    }
}

/// The page of a route: the map, the heights, the climbs and how long it takes.
struct RouteSections: View {
    var workout: Workout
    var route: Route
    @Environment(TrainingStore.self) private var training
    @Environment(PersonalDataStore.self) private var personal
    @Environment(\.isWideLayout) private var isWide
    @State private var cursor = TrackCursor()
    @State private var isLarge = false
    @State private var loaded: Loaded?

    private struct Loaded {
        var track: TrackProfile
        var profile: RouteProfile
        var climbs: [RouteProfile.Climb]
    }

    private var terrain: Route.Terrain { route.terrain ?? (workout.sport == .ride ? .road : .run) }
    private var speed: Double { route.speed ?? training.usualSpeed(on: terrain) }

    var body: some View {
        Group {
            if let loaded { content(loaded) } else { Color.clear.frame(height: 300) }
        }
        .task(id: route) {
            let (route, speed, isRide) = (route, speed, terrain.isRide)
            let loaded = await inBackground {
                let profile = RouteProfile(route)
                return Loaded(track: TrackProfile(route.track(speed: speed)), profile: profile, climbs: profile.climbs(isRide: isRide))
            }
            if !Task.isCancelled { self.loaded = loaded }
        }
    }

    @ViewBuilder private func content(_ loaded: Loaded) -> some View {
        RouteMap(profile: loaded.track, cursor: cursor, isLarge: $isLarge, notes: places)
            .frame(height: isWide ? 400 : 290)
            .clipShape(.rect(cornerRadius: Theme.corner))
        Card {
            HStack(alignment: .top) {
                StatTile(title: "Distance", value: Format.kilometres(route.length))
                if !loaded.profile.samples.isEmpty { StatTile(title: "Climb", value: Format.metres(loaded.profile.gain)) }
                StatTile(title: "Time", value: Format.hours(loaded.profile.duration(speed: speed, terrain: terrain)))
            }
            .accessibilityRegion("route-numbers")
            Divider().overlay(Theme.line)
            Stepper {
                VStack(alignment: .leading, spacing: 1) {
                    Text(terrain.isRide ? "Your speed on the flat" : "Your pace on the flat")
                    Text(Format.effort(speed, sport: terrain.sport) ?? "–").font(.subheadline).foregroundStyle(Theme.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } onIncrement: {
                change(by: 1)
            } onDecrement: {
                change(by: -1)
            }
            .accessibilityIdentifier("route-speed")
        }
        if loaded.track.hasAltitude {
            Card {
                TrackChart(title: "Elevation", profile: loaded.track, cursor: cursor, style: .elevation, value: \.altitude, format: Format.metres)
                GradientLegend()
            }
        }
        if !loaded.climbs.isEmpty {
            Card("Climbs", symbol: "mountain.2") {
                ForEach(Array(loaded.climbs.enumerated()), id: \.offset) { index, climb in
                    if index > 0 { Divider().overlay(Theme.line) }
                    HStack(spacing: 12) {
                        Capsule().fill(Theme.color(gradient: climb.gradient)).frame(width: 4, height: 38)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(Format.kilometres(climb.length)) at \(Format.share(climb.gradient))").fontWeight(.semibold)
                            Text("From \(Format.kilometres(climb.start)) · \(Format.metres(climb.gain)) up").font(.subheadline).foregroundStyle(Theme.secondary)
                        }
                        Spacer(minLength: 0)
                        if let category = climb.category {
                            Text(verbatim: category == "HC" ? category : "Cat \(category)").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        if !route.notes.isEmpty {
            Card("Along the way", symbol: "mappin.and.ellipse") {
                ForEach(route.notes, id: \.self) { note in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(Format.kilometres(note.distance)).foregroundStyle(Theme.secondary).monospacedDigit()
                        Text(note.text)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private var places: [Route.Point] { route.notes.compactMap { route.point(at: $0.distance) } }

    private func change(by step: Double) {
        var workout = workout
        // Up is faster: a higher speed, but fewer seconds for a kilometre.
        workout.route?.speed =
            terrain.isRide
            ? max(5, (speed * 3.6).rounded() + step) / 3.6 : 1000 / min(900, max(150, (1000 / speed / 5).rounded() * 5 - step * 5))
        personal.workouts.save(workout)
    }
}

/// The shape of a route over its heights, for a list.
struct RouteThumbnail: View {
    var route: Route

    var body: some View {
        HStack(spacing: 16) {
            RouteShape(points: route.points).stroke(Theme.accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                .padding(3).frame(width: 76)
            HeightStrip(profile: RouteProfile(Route(points: route.points.thinned(to: 160))))
        }
        .frame(height: 58)
        .accessibilityHidden(true)
    }
}

extension [Route.Point] {
    /// Evenly, for small pictures.
    func thinned(to most: Int) -> [Route.Point] {
        guard count > most else { return self }
        return (0..<most).map { self[$0 * (count - 1) / (most - 1)] }
    }
}

private struct RouteShape: Shape {
    var points: [Route.Point]

    func path(in rect: CGRect) -> Path {
        let points = points.thinned(to: 300)
        guard let first = points.first else { return Path() }
        let squeeze = cos(first.latitude * .pi / 180)
        let flat = points.map { CGPoint(x: $0.longitude * squeeze, y: -$0.latitude) }
        let (left, right) = (flat.map(\.x).min()!, flat.map(\.x).max()!), (top, bottom) = (flat.map(\.y).min()!, flat.map(\.y).max()!)
        let scale = Swift.min(rect.width / Swift.max(right - left, 1e-6), rect.height / Swift.max(bottom - top, 1e-6))
        return Path { path in
            path.addLines(
                flat.map {
                    CGPoint(x: rect.midX + ($0.x - (left + right) / 2) * scale, y: rect.midY + ($0.y - (top + bottom) / 2) * scale)
                })
        }
    }
}

/// Heights in the colours of their gradient, without numbers.
struct HeightStrip: View {
    var profile: RouteProfile

    var body: some View {
        Canvas { context, size in
            let samples = profile.samples
            guard samples.count > 1, let low = samples.map(\.altitude).min(), let high = samples.map(\.altitude).max() else { return }
            // Flat routes stay flat: at least 60 metres fill the height.
            let scale = (size.height - 6) / max(high - low, 60)
            func spot(_ sample: RouteProfile.Sample) -> CGPoint {
                CGPoint(x: sample.distance / profile.length * size.width, y: size.height - 4 - (sample.altitude - low) * scale)
            }
            for (from, to) in zip(samples, samples.dropFirst()) {
                let (a, b) = (spot(from), spot(to))
                var path = Path()
                path.addLines([CGPoint(x: a.x, y: size.height), a, CGPoint(x: b.x + 0.5, y: b.y), CGPoint(x: b.x + 0.5, y: size.height)])
                context.fill(path, with: .color(Theme.color(gradient: from.gradient).opacity(0.75)))
            }
        }
        .accessibilityHidden(true)
    }
}
