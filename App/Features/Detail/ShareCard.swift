#if os(iOS)
    import KulvarModel
    import KulvarStats
    import SwiftUI

    /// The picture of an activity for a story or a post. It draws the route without a map, so nobody can read an
    /// address off it.
    struct ShareCard: View {
        enum Format: String, CaseIterable, Identifiable {
            case story, post

            var id: String { rawValue }
            /// A third of the pixels Instagram shows.
            var size: CGSize { self == .story ? CGSize(width: 360, height: 640) : CGSize(width: 360, height: 450) }
            /// Instagram puts its own buttons over the ends of a story.
            var insets: EdgeInsets {
                self == .story
                    ? EdgeInsets(top: 84, leading: 28, bottom: 104, trailing: 28)
                    : EdgeInsets(top: 26, leading: 28, bottom: 26, trailing: 28)
            }
        }

        var activity: Activity
        /// Latitude and longitude, or empty for no route.
        var route: [CGPoint]
        var format: Format
        var photo: UIImage?

        var body: some View {
            VStack(alignment: .leading, spacing: 0) {
                Wordmark()
                Group {
                    if route.count > 1 {
                        RouteLine(route: route)
                            .stroke(Theme.brand, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                            .shadow(color: .black.opacity(0.35), radius: 6)
                    } else {
                        Color.clear
                    }
                }
                .padding(.vertical, 24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                caption
            }
            .foregroundStyle(.white)
            .padding(format.insets)
            .frame(width: format.size.width, height: format.size.height)
            .background { background }
            .clipped()
            .environment(\.colorScheme, .dark)
            // A picture looks the same whatever text size its maker reads.
            .environment(\.dynamicTypeSize, .large)
        }

        private var caption: some View {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 5) {
                    Label {
                        Text(Kulvar.Format.day(activity.localStart))
                    } icon: {
                        Image(systemName: activity.sport.symbol).foregroundStyle(Theme.color(activity.sport))
                    }
                    .font(.system(size: 13, weight: .medium))
                    Text(activity.name.isEmpty ? String(localized: activity.sport.title) : activity.name)
                        .font(.system(size: 28, weight: .bold)).tracking(-0.6).lineLimit(2).minimumScaleFactor(0.7)
                }
                HStack(alignment: .top, spacing: 20) {
                    if activity.distance > 0 { figure("Distance", Kulvar.Format.distance(activity)) }
                    figure("Time", Kulvar.Format.clock(activity.duration))
                    if let effort = Kulvar.Format.effort(activity.averageSpeed, sport: activity.sport) {
                        figure(activity.sport == .ride ? "Speed" : "Pace", effort)
                    }
                    // A fourth figure does not fit beside the others.
                    if activity.distance == 0, let calories = activity.calories, calories > 0 {
                        figure("Calories", "\(Kulvar.Format.whole(calories)) kcal")
                    }
                }
            }
        }

        private func figure(_ title: LocalizedStringResource, _ value: String) -> some View {
            VStack(alignment: .leading, spacing: 2) {
                FigureText(value, size: 23)
                Text(title).font(.system(size: 12)).foregroundStyle(.white.opacity(0.75))
            }
            .fixedSize()
        }

        @ViewBuilder private var background: some View {
            if let photo {
                Image(uiImage: photo).resizable().scaledToFill()
                    .frame(width: format.size.width, height: format.size.height)
                    .overlay {
                        LinearGradient(
                            stops: [
                                .init(color: .black.opacity(0.45), location: 0), .init(color: .black.opacity(0.1), location: 0.3),
                                .init(color: .black.opacity(0.2), location: 0.5), .init(color: .black.opacity(0.75), location: 1),
                            ], startPoint: .top, endPoint: .bottom)
                    }
            } else {
                // The lanes are at the right end of a wide picture.
                Color(hex: 0x18191D)
                    .overlay(alignment: .topTrailing) {
                        let height = format.size.height * 0.6
                        Image("Track").resizable().frame(width: height * 1680 / 846, height: height)
                    }
                    .overlay {
                        LinearGradient(
                            colors: [.black.opacity(0.3), Color(hex: 0x18191D).opacity(0.75), Color(hex: 0x18191D)],
                            startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.66))
                    }
            }
        }
    }

    /// The route in the shape it has on the ground, as large as fits.
    private struct RouteLine: Shape {
        var route: [CGPoint]

        func path(in rect: CGRect) -> Path {
            let latitudes = route.map(\.x)
            let narrowing = cos((latitudes.min()! + latitudes.max()!) / 2 * .pi / 180)
            let points = route.map { CGPoint(x: $0.y * narrowing, y: -$0.x) }
            let (left, right) = (points.map(\.x).min()!, points.map(\.x).max()!)
            let (top, bottom) = (points.map(\.y).min()!, points.map(\.y).max()!)
            let scale = min(rect.width / max(right - left, 1e-6), rect.height / max(bottom - top, 1e-6))
            return Path { path in
                path.addLines(points.map {
                    CGPoint(
                        x: rect.midX + ($0.x - (left + right) / 2) * scale,
                        y: rect.midY + ($0.y - (top + bottom) / 2) * scale)
                })
            }
        }
    }
#endif
