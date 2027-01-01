#if os(iOS)
    import KulvarModel
    import KulvarStats
    import MapKit
    import SwiftUI

    /// Makes the picture of an activity and hands it to whichever app is chosen, Instagram among them.
    struct ActivityShareSheet: View {
        private enum Backdrop: Hashable {
            case track, map, satellite, photo

            var title: LocalizedStringResource {
                switch self {
                case .track: "Track"
                case .map: "Map"
                case .satellite: "Satellite"
                case .photo: "Photo"
                }
            }
        }

        /// Everything a map picture depends on.
        private struct MapRequest: Equatable {
            var style: RoutePicture.Style
            var format: PictureFormat
            var hidesEnds: Bool
        }

        var activity: Activity
        var profile: TrackProfile?
        @Environment(\.displayScale) private var displayScale
        @State private var format = PictureFormat.story
        @State private var backdrop = Backdrop.track
        @State private var showsRoute = true
        /// Asked for on purpose, because a story reaches people who should not know the address.
        @State private var hidesEnds = true
        @State private var photo: UIImage?
        @State private var map: (request: MapRequest, image: UIImage?)?

        var body: some View {
            let name = activity.name.isEmpty ? String(localized: activity.sport.title) : activity.name
            PictureEditor(title: "Share picture", name: name, format: format, isReady: request == nil || currentMap?.image != nil) {
                ActivityPicture(
                    activity: activity, route: showsRoute && request == nil ? line : [], format: format, photo: photo,
                    map: request == nil ? nil : currentMap?.image
                )
                .overlay { if request != nil, currentMap == nil { ProgressView().tint(.white) } }
            } controls: {
                Segments(selection: $format, options: PictureFormat.allCases, identifier: "share-format") { $0.title }
                if hasRoute {
                    Segments(
                        selection: Binding {
                            photo == nil ? backdrop : .photo
                        } set: {
                            (backdrop, photo) = ($0, nil)
                        },
                        options: [.track, .map, .satellite] + (photo == nil ? [] : [.photo]), identifier: "share-backdrop"
                    ) { $0.title }
                }
                HStack {
                    PhotoChoice(photo: $photo)
                    Spacer()
                    if request != nil {
                        toggle("Hide the ends", isOn: $hidesEnds, identifier: "share-hide-ends")
                    } else if hasRoute {
                        toggle("Route", isOn: $showsRoute, identifier: "share-route")
                    }
                }
                if let note { Text(note).font(.footnote).foregroundStyle(Theme.secondary).fixedSize(horizontal: false, vertical: true) }
            }
            .task(id: request) { await loadMap() }
        }

        private func toggle(_ title: LocalizedStringResource, isOn: Binding<Bool>, identifier: String) -> some View {
            HStack {
                Text(title).lineLimit(1)
                Toggle(isOn: isOn) { Text(title) }.labelsHidden().accessibilityIdentifier(identifier)
            }
        }

        private var hasRoute: Bool { profile?.hasRoute == true }

        private var request: MapRequest? {
            guard hasRoute, photo == nil, backdrop == .map || backdrop == .satellite else { return nil }
            return MapRequest(style: backdrop == .map ? .map : .satellite, format: format, hidesEnds: hidesEnds)
        }

        private var currentMap: (request: MapRequest, image: UIImage?)? { map?.request == request ? map : nil }

        private var note: LocalizedStringResource? {
            guard let request else { return nil }
            if request.hidesEnds, mapRoute.isEmpty { return "This route stays too close to where it began to hide that." }
            if let currentMap, currentMap.image == nil { return "The map could not be loaded. Check the internet connection." }
            return request.hidesEnds
                ? "The first and last 300 metres are left out." : "The map shows where you started and finished."
        }

        private var mapRoute: [CLLocationCoordinate2D] {
            guard let profile else { return [] }
            return (hidesEnds ? profile.routeWithoutEnds() : profile.points).compactMap(\.coordinate)
        }

        private func loadMap() async {
            guard let request, currentMap?.image == nil else { return }
            map = nil
            let image = await RoutePicture.make(
                mapRoute, style: request.style, size: ActivityPicture.mapSize(format),
                insets: EdgeInsets(top: format.insets.top + 40, leading: 34, bottom: 34, trailing: 34),
                displayScale: displayScale)
            if !Task.isCancelled { map = (request, image) }
        }

        private var line: [CGPoint] {
            guard let profile, profile.hasRoute else { return [] }
            return profile.points.compactMap { point in
                guard let latitude = point.latitude, let longitude = point.longitude else { return nil }
                return CGPoint(x: latitude, y: longitude)
            }
        }
    }
#endif
