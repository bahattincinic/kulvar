import KulvarModel
import KulvarStats
import SwiftUI

/// The top of an activity: its route from edge to edge, with the name and the three figures that sum it up.
/// Without a route, the sport's colour takes the map's place.
struct ActivityHero: View {
    var activity: Activity
    var profile: TrackProfile?
    var cursor: TrackCursor
    @State private var isLarge = false
    @Environment(\.isWideLayout) private var isWide

    private var hasRoute: Bool { profile?.hasRoute == true }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            backdrop
            if let profile, profile.hasRoute {
                // Lifted, so the route is not hidden under the figures.
                RouteMap(profile: profile, cursor: cursor, isLarge: $isLarge)
                    .safeAreaPadding(.bottom, 200)
                    .safeAreaPadding(.top, 70)
                    .transition(.opacity)
            }
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.5), .init(color: Theme.background.opacity(0.88), location: 0.76),
                    .init(color: Theme.background, location: 1),
                ], startPoint: .top, endPoint: .bottom
            )
            .allowsHitTesting(false)
            caption
                .padding(.horizontal, Theme.spacing + 4)
                .padding(.bottom, 10)
                .frame(maxWidth: 1240, alignment: .leading)
                .frame(maxWidth: .infinity)
        }
        .frame(height: hasRoute || expectsRoute ? (isWide ? 560 : 540) : 320)
        .clipped()
        .animation(.easeOut(duration: 0.35), value: hasRoute)
    }

    /// Keeps the height steady while the file loads.
    private var expectsRoute: Bool { profile == nil && activity.locationName != nil }

    private var backdrop: some View {
        let color = Theme.color(activity.sport)
        return LinearGradient(
            colors: [color.opacity(0.75), color.opacity(0.18)], startPoint: .topTrailing, endPoint: .bottomLeading
        )
        .overlay(alignment: .topTrailing) {
            Image(systemName: activity.sport.symbol)
                .font(.system(size: 220, weight: .bold))
                .foregroundStyle(.white.opacity(0.16))
                .offset(x: 30, y: 40)
                .accessibilityHidden(true)
        }
    }

    private var caption: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 4) {
                    Label {
                        Text(Format.dayAndTime(activity.localStart))
                    } icon: {
                        Image(systemName: activity.sport.symbol).foregroundStyle(Theme.color(activity.sport))
                    }
                    .font(.subheadline.weight(.medium))
                    Text(activity.name).font(.largeTitle.bold()).lineLimit(2).accessibilityAddTraits(.isHeader)
                }
                Spacer()
                if hasRoute {
                    Button("Open large map", systemImage: "arrow.up.left.and.arrow.down.right") { isLarge = true }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.plain)
                        .frame(width: 44, height: 44)
                        .background(.regularMaterial, in: .circle)
                        .contentShape(.circle)
                        .accessibilityIdentifier("open-map")
                }
            }
            HStack(alignment: .top, spacing: isWide ? 48 : 20) {
                if activity.distance > 0 { figure("Distance", Format.distance(activity)) }
                figure("Time", Format.clock(activity.duration))
                if let effort = Format.effort(activity.averageSpeed, sport: activity.sport) {
                    figure(activity.sport == .ride ? "Speed" : "Pace", effort)
                }
            }
        }
    }

    private func figure(_ title: LocalizedStringResource, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.figure(isWide ? 34 : 21)).lineLimit(1).minimumScaleFactor(0.6)
            Text(title).font(.subheadline).foregroundStyle(Theme.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}
