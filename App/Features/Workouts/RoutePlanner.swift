import KulvarModel
import KulvarWorkouts
import MapKit
import SwiftUI

/// Draws a route on the map: tap to go on, drag to change, or ask for a loop of a certain length.
struct RoutePlanner: View {
    var workout: Workout
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.isWideLayout) private var isWide

    @State private var draft: RouteDraft
    @State private var original: [Route.Point]
    @State private var camera = MapCameraPosition.automatic
    @State private var region: MKCoordinateRegion?
    @State private var selected: RouteDraft.Pin.ID?
    @State private var dragged: (id: RouteDraft.Pin.ID, place: Route.Point)?
    /// The line with its heights, once they are read.
    @State private var measured: Route?
    @State private var profile: RouteProfile?
    @State private var loops: LoopSearch?
    @State private var title: String
    @State private var search = ""
    @State private var asksForTitle = false
    @State private var asksToLeave = false
    @State private var foundNothing = false

    private struct LoopSearch {
        var kilometres: Double
        var found: [[Route.Point]] = []
        var profiles: [RouteProfile] = []
        var active = 0
        /// Counts the searches: each looks in other directions.
        var turn = 0
        var isLooking = false
    }

    init(workout: Workout) {
        self.workout = workout
        let draft = workout.route.flatMap { $0.points.count > 1 ? RouteDraft($0) : nil } ?? RouteDraft(terrain: workout.route?.terrain ?? .run)
        _draft = State(initialValue: draft)
        _original = State(initialValue: draft.points)
        _title = State(initialValue: workout.title)
    }

    private var speed: Double { workout.route?.speed ?? model.usualSpeed(on: draft.terrain) }

    var body: some View {
        NavigationStack {
            map
                .overlay(alignment: .top) { searchField }
                .safeAreaInset(edge: .bottom, spacing: 0) { panel }
                .toolbar { toolbar }
                .navigationTitle(isNew ? "New route" : "Edit route")
                #if os(iOS)
                    .navigationBarTitleDisplayMode(.inline)
                #endif
        }
        .task { await showStart() }
        .task(id: draft.next?.id) {
            guard let next = draft.next else { return }
            let way = try? await model.workouts.finder.way(from: next.start, to: next.end, on: draft.terrain)
            // Asked for something else by now.
            if !Task.isCancelled { draft.fill(next.id, with: way) }
        }
        .task(id: draft.legs.filter { $0.state == .found }.map(\.id)) { await measure() }
        .task(id: loops?.turn) { await lookForLoops() }
        .interactiveDismissDisabled(draft.canUndo)
        .alert("Name of the route", isPresented: $asksForTitle) {
            TextField("Name", text: $title).accessibilityIdentifier("route-name")
            Button("Save", action: save)
            Button("Cancel", role: .cancel) {}
        }
        .alert("No place with this name", isPresented: $foundNothing) {}
        .accessibilityIdentifier("screen-planner")
    }

    private var isNew: Bool { model.workouts[workout.id] == nil }

    // MARK: Map

    private var map: some View {
        MapReader { proxy in
            GeometryReader { frame in
                Map(position: $camera, interactionModes: [.pan, .zoom]) {
                    line
                    if loops == nil { pins(proxy) }
                    #if os(iOS)
                        UserAnnotation()
                    #endif
                }
                .mapStyle(.standard(elevation: .flat, emphasis: .muted))
                .mapControls { MapScaleView() }
                .onMapCameraChange { region = $0.region }
                .onTapGesture { spot in tap(spot, proxy, height: frame.size.height) }
                .coordinateSpace(.named("map"))
                .accessibilityIdentifier("planner-map")
            }
        }
    }

    @MapContentBuilder private var line: some MapContent {
        if let loops {
            ForEach(Array(loops.found.enumerated()), id: \.offset) { index, points in
                if index != loops.active { MapPolyline(coordinates: points.map(\.coordinate)).stroke(Theme.secondary.opacity(0.7), lineWidth: 4) }
            }
            if loops.found.indices.contains(loops.active) { strong(loops.found[loops.active]) }
        } else {
            ForEach(draft.legs) { leg in
                if leg.state == .found { strong(leg.points) } else {
                    MapPolyline(coordinates: leg.points.map(\.coordinate))
                        .stroke(leg.state == .failed ? Theme.heart : Theme.secondary, style: StrokeStyle(lineWidth: 3, dash: [6, 7]))
                }
            }
        }
    }

    @MapContentBuilder private func strong(_ points: [Route.Point]) -> some MapContent {
        MapPolyline(coordinates: points.map(\.coordinate)).stroke(.white, style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
        MapPolyline(coordinates: points.map(\.coordinate)).stroke(Theme.accent, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
    }

    private func pins(_ proxy: MapProxy) -> some MapContent {
        ForEach(Array(draft.pins.enumerated()), id: \.element.id) { index, pin in
            Annotation("Pin", coordinate: (dragged?.id == pin.id ? dragged!.place : pin.point).coordinate) {
                let isEnd = index == 0 || index == draft.pins.count - 1
                Circle().fill(index == 0 ? Theme.good : isEnd ? Theme.accent : .white)
                    .strokeBorder(selected == pin.id ? Theme.text : isEnd ? .white : Theme.accent, lineWidth: 3)
                    .frame(width: isEnd ? 20 : 15, height: isEnd ? 20 : 15)
                    .scaleEffect(selected == pin.id ? 1.35 : 1)
                    .overlay(alignment: .top) {
                        if !draft.note(at: pin.id).isEmpty { Image(systemName: "text.bubble.fill").foregroundStyle(Theme.speed).offset(y: -20) }
                    }
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
                    .highPriorityGesture(
                        DragGesture(minimumDistance: 5, coordinateSpace: .named("map"))
                            .onChanged { value in
                                if let place = proxy.convert(value.location, from: .named("map")) { dragged = (pin.id, Route.Point(place)) }
                            }
                            .onEnded { _ in
                                if let dragged { draft.move(dragged.id, to: dragged.place) }
                                dragged = nil
                            })
                    .accessibilityLabel(index == 0 ? "Start" : "Point \(index + 1)")
            }
            .annotationTitles(.hidden)
        }
    }

    private func tap(_ spot: CGPoint, _ proxy: MapProxy, height: CGFloat) {
        guard loops == nil, let coordinate = proxy.convert(spot, from: .local) else { return }
        let place = Route.Point(coordinate)
        let scale = (region?.span.latitudeDelta ?? 0.02) * 111_195 / max(height, 1)
        if let near = draft.pins.min(by: { $0.point.distance(to: place) < $1.point.distance(to: place) }), near.point.distance(to: place) < 20 * scale {
            selected = selected == near.id ? nil : near.id
        } else if selected != nil {
            selected = nil
        } else if let pin = draft.insert(near: place, within: 12 * scale) {
            selected = pin
        } else {
            draft.add(place)
        }
    }

    private func showStart() async {
        if original.count > 1 {
            show(original)
        } else if let place = await model.usualPlace(), draft.pins.isEmpty {
            camera = .region(MKCoordinateRegion(center: place, latitudinalMeters: 4000, longitudinalMeters: 4000))
        }
    }

    private func show(_ points: [Route.Point]) {
        let box = points.map { MKMapRect(origin: MKMapPoint($0.coordinate), size: MKMapSize(width: 1, height: 1)) }.reduce(MKMapRect.null) { $0.union($1) }
        // More room at the top, where the search field lies over the map.
        let room = box.insetBy(dx: -box.width * 0.12, dy: -box.height * 0.08)
        camera = .rect(MKMapRect(x: room.minX, y: room.minY - box.height * 0.25, width: room.width, height: room.height + box.height * 0.25))
    }

    // MARK: Search

    private var searchField: some View {
        HStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.secondary)
                TextField("Find a place", text: $search).textFieldStyle(.plain).onSubmit { Task { await find() } }.submitLabel(.search)
                    .accessibilityIdentifier("find-place")
            }
            .padding(.horizontal, 14).frame(height: 44)
            .background(.regularMaterial, in: .capsule)
            #if os(iOS)
                LocationButton { camera = .region(MKCoordinateRegion(center: $0, latitudinalMeters: 3000, longitudinalMeters: 3000)) }
            #endif
        }
        .frame(maxWidth: 460)
        .padding(12)
    }

    private func find() async {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = search
        if let region { request.region = region }
        guard !search.isEmpty else { return }
        guard let answer = try? await MKLocalSearch(request: request).start(), !answer.mapItems.isEmpty else { return foundNothing = true }
        camera = .region(answer.boundingRegion)
    }

    // MARK: Panel

    private var panel: some View {
        VStack(alignment: .leading, spacing: 14) {
            if loops != nil { loopPanel } else { drawPanel }
        }
        .padding(16)
        .frame(maxWidth: 620)
        .background(Theme.card, in: .rect(cornerRadius: 22))
        .shadow(color: .black.opacity(0.18), radius: 14, y: 4)
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var drawPanel: some View {
        if draft.pins.count < 2 {
            Text(draft.pins.isEmpty ? "Tap the map where you want to start, or let Kulvar find a loop." : "Tap where you want to go next.")
                .foregroundStyle(Theme.secondary).fixedSize(horizontal: false, vertical: true)
        } else if draft.hasFailed {
            HStack {
                Text("No way was found for a part of the route.").fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button("Try again") { draft.retry() }
                Button("Straight line") { draft.straightenFailed() }
            }
            .buttonStyle(.bordered)
        } else {
            HStack(alignment: .center, spacing: 14) {
                numbers(draft.points.length, profile)
                if draft.isLooking { ProgressView().controlSize(.small) }
            }
            .accessibilityRegion("planner-numbers")
            if let profile, !profile.samples.isEmpty { HeightStrip(profile: profile).frame(height: 34) }
        }
        if let selected { pinFields(selected) } else { tools }
    }

    @ViewBuilder private func numbers(_ length: Double, _ profile: RouteProfile?) -> some View {
        FigureText(Format.kilometres(length), size: 26)
        Spacer(minLength: 0)
        if let profile {
            if !profile.samples.isEmpty { Label(Format.metres(profile.gain), systemImage: "arrow.up.right") }
            Label(Format.hours(profile.duration(speed: speed, terrain: draft.terrain)), systemImage: "clock")
        }
    }

    private var tools: some View {
        HStack(spacing: 8) {
            MenuPill(label: "Kind of route", selection: Binding { draft.terrain } set: { draft.setTerrain($0) }, options: Route.Terrain.allCases, identifier: "terrain") {
                String(localized: $0.title)
            }
            Button { loops = LoopSearch(kilometres: draft.terrain.usualLengths[1]) } label: { Label("Loop", systemImage: "point.topleft.down.to.point.bottomright.curvepath").labelStyle(.titleAndIcon) }
                .buttonStyle(.bordered).buttonBorderShape(.capsule).accessibilityIdentifier("loops")
            Spacer(minLength: 0)
            Button("Undo", systemImage: "arrow.uturn.backward") { draft.undo() }.disabled(!draft.canUndo).accessibilityIdentifier("undo")
            Menu("More", systemImage: "ellipsis") {
                Button("Redo", systemImage: "arrow.uturn.forward") { draft.redo() }.disabled(!draft.canRedo)
                Section {
                    Button("Back to the start", systemImage: "arrow.trianglehead.clockwise") { draft.closeLoop() }
                    Button("Same way back", systemImage: "arrow.left.arrow.right") { draft.goBack() }.disabled(draft.route == nil)
                    Button("Turn around", systemImage: "arrow.up.arrow.down") { draft.reverse() }.disabled(draft.route == nil)
                }
                .disabled(draft.pins.count < 2)
                Toggle("Follow roads and paths", isOn: $draft.followsRoads)
                Button("Clear the map", systemImage: "trash", role: .destructive) { draft.clear() }.disabled(draft.pins.isEmpty)
            }
            .accessibilityIdentifier("route-more")
        }
        .labelStyle(.adaptive)
    }

    private func pinFields(_ pin: RouteDraft.Pin.ID) -> some View {
        HStack(spacing: 10) {
            PinNote(text: draft.note(at: pin), isPlaced: draft.route != nil) { draft.setNote($0, at: pin) }.id(pin)
            Button("Remove point", systemImage: "trash", role: .destructive) {
                draft.remove(pin)
                selected = nil
            }
            .labelStyle(.iconOnly)
            Button("Done") { selected = nil }.fontWeight(.semibold)
        }
    }

    // MARK: Loops

    @ViewBuilder private var loopPanel: some View {
        if let loops {
            HStack {
                Text("Loop of").font(.headline)
                Spacer()
                Button("Close", systemImage: "xmark") { self.loops = nil }.labelStyle(.iconOnly).foregroundStyle(Theme.secondary)
            }
            HStack(spacing: 8) {
                Stepper(value: Binding { loops.kilometres } set: { self.loops?.kilometres = $0 }, in: 1...200) {
                    FigureText("\(Format.whole(loops.kilometres)) km", size: 26)
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(draft.terrain.usualLengths, id: \.self) { length in
                        FilterChip(title: "\(Format.whole(length)) km", isSelected: loops.kilometres == length) { self.loops?.kilometres = length }
                    }
                }
            }
            if loops.found.isEmpty {
                Text(
                    loops.isLooking ? "Looking for quiet ways…" : loops.turn > 0 ? "No loop was found here. Try another length or place."
                        : draft.pins.isEmpty ? "It starts in the middle of the map." : "It starts at your first point."
                )
                .font(.subheadline).foregroundStyle(Theme.secondary)
            } else {
                HStack(spacing: 8) {
                    ForEach(Array(loops.profiles.enumerated()), id: \.offset) { index, profile in
                        Button { self.loops?.active = index } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(Format.kilometres(profile.length)).fontWeight(.semibold)
                                Text("↑ \(Format.metres(profile.gain))").font(.subheadline).foregroundStyle(Theme.secondary)
                                Text(Format.hours(profile.duration(speed: speed, terrain: draft.terrain))).font(.subheadline).foregroundStyle(Theme.secondary)
                            }
                            .lineLimit(1).minimumScaleFactor(0.7)
                            .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                            .background(Theme.raised.opacity(0.6), in: .rect(cornerRadius: 12))
                            .overlay { if index == loops.active { RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.accent, lineWidth: 2) } }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(index == loops.active ? .isSelected : [])
                        .accessibilityIdentifier("loop")
                    }
                }
            }
            HStack(spacing: 10) {
                Button {
                    self.loops?.found = []
                    self.loops?.profiles = []
                    self.loops?.active = 0
                    self.loops?.isLooking = true
                    self.loops?.turn += 1
                } label: {
                    HStack {
                        if loops.isLooking { ProgressView().controlSize(.small) }
                        Text(loops.turn == 0 ? "Find loops" : "Others")
                    }
                    .frame(maxWidth: .infinity, minHeight: 30)
                }
                .buttonStyle(.bordered).disabled(loops.isLooking).accessibilityIdentifier("find-loops")
                if !loops.found.isEmpty {
                    Button {
                        draft.replace(with: loops.found[loops.active])
                        self.loops = nil
                    } label: {
                        Text("Use this loop").fontWeight(.semibold).foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 30)
                    }
                    .buttonStyle(.borderedProminent).accessibilityIdentifier("use-loop")
                }
            }
        }
    }

    private func lookForLoops() async {
        guard let search = loops, search.turn > 0 else { return }
        guard let start = draft.pins.first?.point ?? region.map({ Route.Point($0.center) }) else {
            loops?.isLooking = false
            return
        }
        // Each search turns the compass, so that asking again gives other roads.
        let stream = model.workouts.finder.loops(from: start, metres: search.kilometres * 1000, on: draft.terrain, turned: 20 + Double(search.turn - 1) * 47)
        for await loop in stream {
            guard !Task.isCancelled else { return }
            loops?.found.append(loop)
            loops?.profiles.append(RouteProfile(Route(points: loop)))
            show(loops?.found.flatMap { $0 } ?? [])
        }
        if !Task.isCancelled { loops?.isLooking = false }
    }

    // MARK: Saving

    private func measure() async {
        let points = draft.points
        guard points.count > 1 else {
            (measured, profile) = (nil, nil)
            return
        }
        let route = Route(points: await model.workouts.finder.withHeights(points))
        let profile = await Task.detached { RouteProfile(route) }.value
        guard !Task.isCancelled else { return }
        (measured, self.profile) = (route, profile)
    }

    private func save() {
        guard var route = draft.route else { return }
        // The same line, but with the heights of its straight parts.
        if let measured, measured.points.count == route.points.count { route.points = measured.points }
        route.speed = workout.route?.speed
        var workout = workout
        workout.route = route
        workout.sport = route.terrain?.sport ?? .run
        title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        workout.title = title.isEmpty ? defaultTitle : title
        model.workouts.save(workout)
        dismiss()
    }

    private var defaultTitle: String { String(localized: "\(Format.kilometres(draft.points.length)) route") }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Cancel") { if draft.canUndo { asksToLeave = true } else { dismiss() } }
                .accessibilityIdentifier("cancel-route")
                .confirmationDialog("Discard your changes?", isPresented: $asksToLeave, titleVisibility: .visible) {
                    Button("Discard changes", role: .destructive) { dismiss() }
                }
        }
        ToolbarItem(placement: .confirmationAction) {
            Button("Save") {
                if title.isEmpty { title = defaultTitle }
                asksForTitle = true
            }
            .disabled(draft.route == nil || loops != nil)
            .accessibilityIdentifier("save-route")
        }
    }
}

/// Written at the end, so that typing does not fill the history.
private struct PinNote: View {
    @State var text: String
    var isPlaced: Bool
    var save: (String) -> Void
    @FocusState private var isFocused: Bool

    var body: some View {
        TextField("Note, such as water or a gel", text: $text)
            .textFieldStyle(.roundedBorder)
            .focused($isFocused)
            .disabled(!isPlaced)
            .onSubmit { save(text) }
            .onChange(of: isFocused) { if !isFocused { save(text) } }
            .accessibilityIdentifier("pin-note")
    }
}

/// Titles where there is room for them, only symbols on a phone.
private struct AdaptiveLabels: LabelStyle {
    @Environment(\.isWideLayout) private var isWide

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon
            if isWide { configuration.title }
        }
        .frame(minHeight: 26)
        .contentShape(.rect)
    }
}

extension LabelStyle where Self == AdaptiveLabels {
    fileprivate static var adaptive: AdaptiveLabels { AdaptiveLabels() }
}

#if os(iOS)
    import CoreLocation

    /// Goes to where someone is. They are asked the first time, and nothing is kept.
    private struct LocationButton: View {
        var go: (CLLocationCoordinate2D) -> Void
        @State private var isLooking = false
        @State private var isRefused = false

        var body: some View {
            Button { isLooking = true } label: {
                Group { if isLooking { ProgressView() } else { Image(systemName: "location") } }
                    .frame(width: 44, height: 44).background(.regularMaterial, in: .circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Where I am")
            .task(id: isLooking) {
                guard isLooking else { return }
                defer { isLooking = false }
                let session = CLServiceSession(authorization: .whenInUse)
                defer { session.invalidate() }
                do {
                    for try await update in CLLocationUpdate.liveUpdates() {
                        if update.authorizationDenied || update.authorizationDeniedGlobally || update.authorizationRestricted { return isRefused = true }
                        if let location = update.location { return go(location.coordinate) }
                    }
                } catch {}
            }
            .alert("Kulvar may not see where you are", isPresented: $isRefused) {
            } message: {
                Text("You can allow it in the Settings app, or search for a place.")
            }
        }
    }
#endif
