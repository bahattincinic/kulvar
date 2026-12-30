#if os(iOS)
    import PhotosUI
    import SwiftUI

    enum PictureFormat: String, CaseIterable, Identifiable {
        case story, post

        var id: String { rawValue }
        var title: LocalizedStringResource { self == .story ? "Story" : "Post" }
        /// A third of the pixels Instagram shows.
        var size: CGSize { self == .story ? CGSize(width: 360, height: 640) : CGSize(width: 360, height: 450) }
        /// Instagram puts its own buttons over the ends of a story.
        var insets: EdgeInsets {
            self == .story
                ? EdgeInsets(top: 84, leading: 28, bottom: 104, trailing: 28)
                : EdgeInsets(top: 26, leading: 28, bottom: 26, trailing: 28)
        }
    }

    /// A picture above the choices that make it, or beside them where there is room, and the way to other apps.
    struct PictureEditor<Picture: View, Controls: View>: View {
        var title: LocalizedStringResource
        /// What the picture is about, for the system's share sheet.
        var name: String
        var format: PictureFormat
        /// False while a part of the picture still loads.
        var isReady = true
        @ViewBuilder var picture: Picture
        @ViewBuilder var controls: Controls
        @Environment(\.dismiss) private var dismiss

        var body: some View {
            NavigationStack {
                VStack(spacing: 14) {
                    GeometryReader { space in
                        // Beside each other only on a wide screen. On a tall one they would drift apart.
                        if space.size.width > max(600, space.size.height) {
                            HStack(spacing: 24) {
                                preview
                                choices.frame(width: 340)
                            }
                        } else {
                            VStack(spacing: 14) {
                                preview
                                choices
                                    .frame(maxWidth: 520, maxHeight: space.size.height * 0.5)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    send.frame(maxWidth: 520)
                }
                .padding(Theme.spacing)
                .background(Theme.background)
                .navigationTitle(Text(title))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            }
            // The usual sheet of an iPad is too small for the picture and its choices.
            .presentationSizing(.page)
        }

        private var choices: some View {
            ViewThatFits(in: .vertical) {
                VStack(alignment: .leading, spacing: 14) { controls }
                ScrollView { VStack(alignment: .leading, spacing: 14) { controls } }
            }
        }

        private var send: some View {
            ShareLink(item: PictureFile(make: render), preview: SharePreview(name)) {
                Label("Share", systemImage: "square.and.arrow.up").foregroundStyle(.white).frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!isReady)
            .accessibilityIdentifier("share-send")
        }

        private var preview: some View {
            GeometryReader { space in
                let size = format.size
                let scale = min(space.size.width / size.width, space.size.height / size.height)
                picture
                    .clipShape(.rect(cornerRadius: Theme.corner / max(scale, 0.1)))
                    .scaleEffect(scale)
                    .frame(width: space.size.width, height: space.size.height)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("share-card")
        }

        /// 1080 pixels wide, which is what Instagram keeps.
        private func render() -> Data? {
            let renderer = ImageRenderer(content: picture)
            renderer.scale = 3
            renderer.isOpaque = true
            return renderer.uiImage?.jpegData(compressionQuality: 0.92)
        }
    }

    /// Drawn only once an app asks for it.
    private struct PictureFile: Transferable {
        var make: @MainActor @Sendable () -> Data?

        static var transferRepresentation: some TransferRepresentation {
            DataRepresentation(exportedContentType: .jpeg) { picture in
                guard let data = await picture.make() else { throw CocoaError(.fileWriteUnknown) }
                return data
            }
            .suggestedFileName("Kulvar.jpg")
        }
    }

    /// Takes a photo of one's own behind the picture, and away again.
    struct PhotoChoice: View {
        @Binding var photo: UIImage?
        /// Without words, where there is little room.
        var isCompact = false
        @State private var choice: PhotosPickerItem?
        @State private var hasFailed = false

        var body: some View {
            let hasPhoto = photo != nil
            HStack {
                PhotosPicker(selection: $choice, matching: .images) {
                    let label = Label(hasPhoto ? "Change photo" : "Use my photo", systemImage: "photo")
                    if isCompact { label.labelStyle(.iconOnly).frame(width: 38, height: 38) } else { label }
                }
                .accessibilityIdentifier("share-photo")
                if hasPhoto {
                    Button("Remove photo", systemImage: "xmark.circle.fill") { photo = nil }.labelStyle(.iconOnly)
                }
            }
            .task(id: choice) { await load() }
            // Choosing the same photo again has to count as a choice.
            .onChange(of: photo == nil) { _, isGone in if isGone { choice = nil } }
            .alert("This photo could not be opened", isPresented: $hasFailed) {}
        }

        private func load() async {
            guard let choice else { return }
            guard let data = try? await choice.loadTransferable(type: Data.self), let image = UIImage(data: data) else {
                if !Task.isCancelled { hasFailed = true }
                return
            }
            // Photos have many times the pixels of the picture.
            let scale = min(1, 1920 / min(image.size.width, image.size.height))
            let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            let small = await image.byPreparingThumbnail(ofSize: size)
            if !Task.isCancelled { photo = small ?? image }
        }
    }

    /// A photo, darkened where the text is.
    struct PhotoBackground: View {
        var photo: UIImage
        var size: CGSize
        /// How dark the middle gets. More text needs more.
        var middle = 0.15

        var body: some View {
            Image(uiImage: photo).resizable().scaledToFill()
                .frame(width: size.width, height: size.height)
                .overlay {
                    LinearGradient(
                        stops: [
                            .init(color: .black.opacity(0.5), location: 0), .init(color: .black.opacity(middle), location: 0.32),
                            .init(color: .black.opacity(max(middle, 0.2)), location: 0.5), .init(color: .black.opacity(0.78), location: 1),
                        ], startPoint: .top, endPoint: .bottom)
                }
                .clipped()
        }
    }

    /// The lanes of the track at night, running out into the dark.
    struct NightBackground: View {
        var size: CGSize

        var body: some View {
            Color(hex: 0x18191D)
                .overlay(alignment: .topTrailing) {
                    // The lanes are at the right end of a wide picture.
                    let height = size.height * 0.6
                    Image("Track").resizable().frame(width: height * 1680 / 846, height: height)
                }
                .overlay {
                    LinearGradient(
                        colors: [.black.opacity(0.3), Color(hex: 0x18191D).opacity(0.75), Color(hex: 0x18191D)],
                        startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.66))
                }
        }
    }
#endif
