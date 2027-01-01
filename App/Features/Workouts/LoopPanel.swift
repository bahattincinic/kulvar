import KulvarWorkouts
import SwiftUI

/// Asks for a loop of a certain length and shows those that were found.
struct LoopPanel: View {
    var planner: RoutePlannerModel
    var speed: Double

    var body: some View {
        if let loops = planner.loops {
            HStack {
                Text("Loop of").font(.headline)
                Spacer()
                Button("Close", systemImage: "xmark") { planner.loops = nil }.labelStyle(.iconOnly).foregroundStyle(Theme.secondary)
            }
            HStack(spacing: 8) {
                Stepper(
                    value: Binding {
                        loops.kilometres
                    } set: {
                        planner.loops?.kilometres = $0
                    }, in: 1...200
                ) {
                    FigureText("\(Format.whole(loops.kilometres)) km", size: 26)
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(planner.draft.terrain.usualLengths, id: \.self) { length in
                        FilterChip(title: "\(Format.whole(length)) km", isSelected: loops.kilometres == length) { planner.loops?.kilometres = length }
                    }
                }
            }
            if loops.found.isEmpty {
                Text(
                    loops.isLooking
                        ? "Looking for quiet ways…"
                        : loops.turn > 0
                            ? "No loop was found here. Try another length or place."
                            : planner.draft.pins.isEmpty ? "It starts in the middle of the map." : "It starts at your first point."
                )
                .font(.subheadline).foregroundStyle(Theme.secondary)
            } else {
                HStack(spacing: 8) {
                    ForEach(Array(loops.profiles.enumerated()), id: \.offset) { index, profile in
                        Button {
                            planner.loops?.active = index
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(Format.kilometres(profile.length)).fontWeight(.semibold)
                                Text("↑ \(Format.metres(profile.gain))").font(.subheadline).foregroundStyle(Theme.secondary)
                                Text(Format.hours(profile.duration(speed: speed, terrain: planner.draft.terrain))).font(.subheadline).foregroundStyle(Theme.secondary)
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
                    planner.searchAgain()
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
                        planner.useLoop()
                    } label: {
                        Text("Use this loop").fontWeight(.semibold).foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 30)
                    }
                    .buttonStyle(.borderedProminent).accessibilityIdentifier("use-loop")
                }
            }
        }
    }
}
