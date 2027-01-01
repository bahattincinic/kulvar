import KulvarModel
import KulvarWorkouts
import MapKit
import SwiftUI

/// Draws a route on the map: tap to go on, drag to change, or ask for a loop of a certain length.
struct RoutePlanner: View {
    var workout: Workout
    @Environment(TrainingStore.self) private var training
    @Environment(PersonalDataStore.self) private var personal
    @Environment(\.dismiss) private var dismiss
    @Environment(\.isWideLayout) private var isWide

    @State private var planner: RoutePlannerModel
    @State private var camera = MapCameraPosition.automatic
    @State private var region: MKCoordinateRegion?
    @State private var selected: RouteDraft.Pin.ID?
    @State private var dragged: (id: RouteDraft.Pin.ID, place: Route.Point)?
    @State private var search = ""
    @State private var asksForTitle = false
    @State private var asksToLeave = false
    @State private var foundNothing = false

    private var draft: RouteDraft {
        get { planner.draft }
        nonmutating set { planner.draft = newValue }
    }
    private var finder: RouteFinder { personal.workouts.finder }

    init(workout: Workout) {
        self.workout = workout
        _planner = State(initialValue: RoutePlannerModel(workout))
    }

    private var speed: Double { workout.route?.speed ?? training.usualSpeed(on: draft.terrain) }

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
        .task(id: draft.next?.id) { await planner.findNext(with: finder) }
        .task(id: draft.legs.filter { $0.state == .found }.map(\.id)) { await planner.measure(with: finder) }
        .task(id: planner.loops?.turn) {
            await planner.lookForLoops(with: finder, middle: region.map { Route.Point($0.center) }, onFound: show)
        }
        .interactiveDismissDisabled(draft.canUndo)
        .alert("Name of the route", isPresented: $asksForTitle) {
            TextField("Name", text: $planner.title).accessibilityIdentifier("route-name")
            Button("Save", action: save)
            Button("Cancel", role: .cancel) {}
        }
        .alert("No place with this name", isPresented: $foundNothing) {}
        .accessibilityIdentifier("screen-planner")
    }

    private var isNew: Bool { personal.workouts[workout.id] == nil }

    // MARK: Map

    private var map: some View {
        MapReader { proxy in
            GeometryReader { frame in
                Map(position: $camera, interactionModes: [.pan, .zoom]) {
                    line
                    if planner.loops == nil { pins(proxy) }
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
        if let loops = planner.loops {
            ForEach(Array(loops.found.enumerated()), id: \.offset) { index, points in
                if index != loops.active { MapPolyline(coordinates: points.map(\.coordinate)).stroke(Theme.secondary.opacity(0.7), lineWidth: 4) }
            }
            if loops.found.indices.contains(loops.active) { strong(loops.found[loops.active]) }
        } else {
            ForEach(draft.legs) { leg in
                if leg.state == .found {
                    strong(leg.points)
                } else {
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
                            }
                    )
                    .accessibilityLabel(index == 0 ? "Start" : "Point \(index + 1)")
            }
            .annotationTitles(.hidden)
        }
    }

    private func tap(_ spot: CGPoint, _ proxy: MapProxy, height: CGFloat) {
        guard planner.loops == nil, let coordinate = proxy.convert(spot, from: .local) else { return }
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
        if planner.original.count > 1 {
            show(planner.original)
        } else if let place = await training.usualPlace(), draft.pins.isEmpty {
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
            if planner.loops != nil { LoopPanel(planner: planner, speed: speed) } else { drawPanel }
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
                numbers(draft.points.length, planner.profile)
                if draft.isLooking { ProgressView().controlSize(.small) }
            }
            .accessibilityRegion("planner-numbers")
            if let profile = planner.profile, !profile.samples.isEmpty { HeightStrip(profile: profile).frame(height: 34) }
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
            MenuPill(
                label: "Kind of route",
                selection: Binding {
                    draft.terrain
                } set: {
                    draft.setTerrain($0)
                }, options: Route.Terrain.allCases, identifier: "terrain"
            ) {
                String(localized: $0.title)
            }
            Button {
                planner.openLoops()
            } label: {
                Label("Loop", systemImage: "point.topleft.down.to.point.bottomright.curvepath").labelStyle(.titleAndIcon)
            }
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
                Toggle("Follow roads and paths", isOn: $planner.draft.followsRoads)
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

    // MARK: Saving

    private func save() {
        guard let workout = planner.finished() else { return }
        personal.workouts.save(workout)
        dismiss()
    }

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
                if planner.title.isEmpty { planner.title = planner.defaultTitle }
                asksForTitle = true
            }
            .disabled(!planner.canSave)
            .accessibilityIdentifier("save-route")
        }
    }
}
