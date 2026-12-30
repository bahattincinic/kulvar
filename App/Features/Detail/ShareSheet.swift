#if os(iOS)
    import KulvarModel
    import KulvarStats
    import PhotosUI
    import SwiftUI

    /// Makes the picture and hands it to whichever app is chosen, Instagram among them.
    struct ShareSheet: View {
        var activity: Activity
        var profile: TrackProfile?
        @Environment(\.dismiss) private var dismiss
        @State private var format = ShareCard.Format.story
        @State private var showsRoute = true
        @State private var choice: PhotosPickerItem?
        @State private var photo: UIImage?
        @State private var photoFailed = false

        var body: some View {
            NavigationStack {
                VStack(spacing: 16) {
                    Picker("Format", selection: $format) {
                        Text("Story").tag(ShareCard.Format.story)
                        Text("Post").tag(ShareCard.Format.post)
                    }
                    .pickerStyle(.segmented)
                    preview
                    let hasPhoto = photo != nil
                    HStack {
                        PhotosPicker(selection: $choice, matching: .images) {
                            Label(hasPhoto ? "Change photo" : "Use my photo", systemImage: "photo")
                        }
                        .accessibilityIdentifier("share-photo")
                        if hasPhoto {
                            Button("Remove photo", systemImage: "xmark.circle.fill") { (choice, photo) = (nil, nil) }
                                .labelStyle(.iconOnly)
                        }
                        Spacer()
                        if profile?.hasRoute == true {
                            Text("Route")
                            Toggle("Route", isOn: $showsRoute).labelsHidden().accessibilityIdentifier("share-route")
                        }
                    }
                    ShareLink(item: SharePicture(make: render), preview: SharePreview(activity.name)) {
                        Label("Share", systemImage: "square.and.arrow.up").foregroundStyle(.white).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .accessibilityIdentifier("share-send")
                }
                .padding(Theme.spacing)
                .background(Theme.background)
                .navigationTitle("Share picture")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            }
            .task(id: choice) { await loadPhoto() }
            .alert("This photo could not be opened", isPresented: $photoFailed) {}
        }

        private var card: ShareCard {
            ShareCard(activity: activity, route: showsRoute ? route : [], format: format, photo: photo)
        }

        private var route: [CGPoint] {
            guard let profile, profile.hasRoute else { return [] }
            return profile.points.compactMap { point in
                guard let latitude = point.latitude, let longitude = point.longitude else { return nil }
                return CGPoint(x: latitude, y: longitude)
            }
        }

        private var preview: some View {
            GeometryReader { space in
                let size = format.size
                let scale = min(space.size.width / size.width, space.size.height / size.height)
                card
                    .clipShape(.rect(cornerRadius: Theme.corner / scale))
                    .scaleEffect(scale)
                    .frame(width: space.size.width, height: space.size.height)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("share-card")
        }

        /// 1080 pixels wide, which is what Instagram keeps.
        private func render() -> Data? {
            let renderer = ImageRenderer(content: card)
            renderer.scale = 3
            renderer.isOpaque = true
            return renderer.uiImage?.jpegData(compressionQuality: 0.92)
        }

        private func loadPhoto() async {
            guard let choice else { return }
            guard let data = try? await choice.loadTransferable(type: Data.self), let image = UIImage(data: data) else {
                if !Task.isCancelled { photoFailed = true }
                return
            }
            // Photos have many times the pixels of the picture.
            let scale = min(1, 1920 / min(image.size.width, image.size.height))
            let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            let small = await image.byPreparingThumbnail(ofSize: size)
            if !Task.isCancelled { photo = small ?? image }
        }
    }

    /// Drawn only once an app asks for it.
    private struct SharePicture: Transferable {
        var make: @MainActor @Sendable () -> Data?

        static var transferRepresentation: some TransferRepresentation {
            DataRepresentation(exportedContentType: .jpeg) { picture in
                guard let data = await picture.make() else { throw CocoaError(.fileWriteUnknown) }
                return data
            }
            .suggestedFileName("Kulvar.jpg")
        }
    }
#endif
