#if os(iOS)
    import KulvarModel
    import KulvarStats
    import SwiftUI

    /// The picture of an activity for a story or a post. Its route is a bare line, unless a map was asked for.
    struct ActivityPicture: View {
        /// The part of the picture a map takes. Under it the figures stand on plain ground, and Apple's name stays readable.
        static func mapSize(_ format: PictureFormat) -> CGSize {
            CGSize(width: format.size.width, height: format == .story ? 404 : 292)
        }

        var activity: Activity
        /// Latitude and longitude, or empty for no route.
        var route: [CGPoint]
        var format: PictureFormat
        var photo: UIImage?
        /// Takes the place of the bare line. It has the route on it already.
        var map: UIImage?

        var body: some View {
            VStack(alignment: .leading, spacing: 0) {
                Wordmark()
                Group {
                    if route.count > 1, map == nil {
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
                        Text(Format.day(activity.localStart))
                    } icon: {
                        Image(systemName: activity.sport.symbol).foregroundStyle(Theme.color(activity.sport))
                    }
                    .font(.system(size: 13, weight: .medium))
                    Text(activity.name.isEmpty ? String(localized: activity.sport.title) : activity.name)
                        .font(.system(size: 28, weight: .bold)).tracking(-0.6).lineLimit(map == nil ? 2 : 1).minimumScaleFactor(0.7)
                }
                HStack(alignment: .top, spacing: 20) {
                    if activity.distance > 0 { figure("Distance", Format.distance(activity)) }
                    figure("Time", Format.clock(activity.duration))
                    if let effort = Format.effort(activity.averageSpeed, sport: activity.sport) {
                        figure(activity.sport == .ride ? "Speed" : "Pace", effort)
                    }
                    // A fourth figure does not fit beside the others.
                    if activity.distance == 0, let calories = activity.calories, calories > 0 {
                        figure("Calories", "\(Format.whole(calories)) kcal")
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
            if let map {
                Color(hex: 0x18191D).overlay(alignment: .top) {
                    Image(uiImage: map).overlay(alignment: .top) {
                        LinearGradient(colors: [.black.opacity(0.55), .clear], startPoint: .top, endPoint: .bottom)
                            .frame(height: format.insets.top + 50)
                    }
                }
            } else if let photo {
                PhotoBackground(photo: photo, size: format.size)
            } else {
                NightBackground(size: format.size)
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
                path.addLines(
                    points.map {
                        CGPoint(
                            x: rect.midX + ($0.x - (left + right) / 2) * scale,
                            y: rect.midY + ($0.y - (top + bottom) / 2) * scale)
                    })
            }
        }
    }
#endif
