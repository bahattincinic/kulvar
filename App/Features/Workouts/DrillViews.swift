import KulvarWorkouts
import SwiftUI

/// All swimming drills, by stroke and by what they train. With `pick` it chooses one for a swim.
struct DrillLibraryView: View {
    var pick: ((Drill) -> Void)?
    @Environment(\.isWideLayout) private var isWide
    @State private var stroke: Drill.Stroke?
    @State private var focus: Drill.Focus?
    @State private var search = ""

    var body: some View {
        let found = DrillLibrary.all.filter {
            (stroke == nil || $0.stroke == stroke) && (focus == nil || $0.focus == focus)
                && (search.isEmpty || $0.name.en.localizedStandardContains(search) || $0.name.tr.localizedStandardContains(search)
                    || $0.aim.local.localizedStandardContains(search))
        }
        Page(title: "Swimming drills") {
            SearchField(text: $search, prompt: "Name or aim").frame(maxWidth: isWide ? 360 : .infinity)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    MenuPill(label: "Trains", selection: $focus, options: [nil] + Drill.Focus.allCases, identifier: "drill-focus") {
                        $0.map { String(localized: $0.title) } ?? String(localized: "Trains everything")
                    }
                    ForEach([nil] + Drill.Stroke.allCases, id: \.self) { option in
                        FilterChip(title: option?.title ?? "All strokes", isSelected: stroke == option) { stroke = option }
                            .accessibilityIdentifier("stroke-\(option?.rawValue ?? "all")")
                    }
                }
            }
            .scrollClipDisabled()
            if found.isEmpty { ContentUnavailableView.search(text: search) }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: isWide ? 270 : 300), spacing: 12)], spacing: 12) {
                ForEach(found) { drill in
                    NavigationLink(value: drill) {
                        VStack(alignment: .leading, spacing: 0) {
                            if let motion = SwimMotions[drill.id] { MotionView(motion: motion, speed: 0.8).frame(height: 138) }
                            VStack(alignment: .leading, spacing: 3) {
                                Text(drill.name.local).font(.headline).lineLimit(1)
                                Text(drill.aim.local).font(.subheadline).foregroundStyle(Theme.secondary).lineLimit(2, reservesSpace: true)
                            }
                            .padding(14)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .clipShape(.rect(cornerRadius: Theme.corner))
                        .cardSurface()
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("drill")
                    .overlay(alignment: .topTrailing) { if let pick { PickButton(name: drill.name.local) { pick(drill) } } }
                }
            }
        }
        .modifier(InlineTitle())
        .accessibilityIdentifier("screen-drills")
    }
}

struct DrillView: View {
    var drill: Drill
    var pick: ((Drill) -> Void)?

    var body: some View {
        MoveSheet(
            title: drill.name.local, tags: [drill.stroke.title, drill.focus.title, drill.levelTitle] + drill.equipment.map(\.title),
            motion: SwimMotions[drill.id]
        ) {
            Text(drill.aim.local).font(.title3).fixedSize(horizontal: false, vertical: true)
            Card("How to do it", symbol: "list.number") { NumberedSteps(steps: drill.steps.local) }
            Card("Watch out for", symbol: "exclamationmark.triangle") { Text(drill.watch.local).fixedSize(horizontal: false, vertical: true) }
        }
        .toolbar {
            if let pick {
                ToolbarItem(placement: .confirmationAction) { Button("Add") { pick(drill) }.accessibilityIdentifier("pick-drill") }
            }
        }
        .accessibilityIdentifier("screen-drill")
    }
}
