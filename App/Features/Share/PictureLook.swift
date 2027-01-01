#if os(iOS)
    import SwiftUI

    /// The ground and the inks of a picture made of figures.
    enum PictureLook: String, CaseIterable, Identifiable {
        case night, orange, light, photo

        var id: String { rawValue }
        var title: LocalizedStringResource {
            switch self {
            case .night: "Night"
            case .orange: "Orange"
            case .light: "Light"
            case .photo: "Photo"
            }
        }
        /// The ground the picture stands on.
        var color: Color {
            switch self {
            case .night, .photo: Color(hex: 0x18191D)
            case .orange: Color(hex: 0xD63F08)
            case .light: Color(hex: 0xF5F5F2)
            }
        }

        var ink: Color { self == .light ? Color(hex: 0x191A1D) : .white }
        var faint: Color { ink.opacity(self == .orange ? 0.9 : 0.7) }
        /// Orange on orange would not be seen.
        var highlight: Color { self == .orange ? .white : Theme.brand }
        func color(_ color: Color) -> Color { self == .orange ? .white : color }
    }

    /// Kulvar's name above whatever the picture is about. It all fits: the more there is, the smaller it gets.
    struct PictureFrame<Content: View>: View {
        var look: PictureLook
        var format: PictureFormat
        var photo: UIImage?
        /// Draws at the size it is given, 1 being the largest.
        @ViewBuilder var content: (CGFloat) -> Content

        var body: some View {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 7) {
                    KMark().fill(look.highlight).frame(width: 27, height: 24)
                    Text(verbatim: "Kulvar").font(.system(size: 19, weight: .bold)).tracking(-0.5)
                }
                ViewThatFits(in: .vertical) {
                    sized(1)
                    sized(0.9)
                    sized(0.8)
                    sized(0.7)
                    sized(0.6)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            }
            .foregroundStyle(look.ink)
            .padding(format.insets)
            .frame(width: format.size.width, height: format.size.height)
            .background { background }
            .clipped()
            .environment(\.colorScheme, look == .light ? .light : .dark)
            // A picture looks the same whatever text size its maker reads.
            .environment(\.dynamicTypeSize, .large)
        }

        private func sized(_ u: CGFloat) -> some View {
            content(u).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
        }

        @ViewBuilder private var background: some View {
            switch look {
            case .photo where photo != nil: PhotoBackground(photo: photo!, size: format.size, middle: 0.42)
            case .night, .photo: NightBackground(size: format.size)
            case .orange: look.color.overlay { LaneLines().stroke(.white.opacity(0.13), lineWidth: 2) }
            case .light: look.color.overlay { LaneLines().stroke(.black.opacity(0.06), lineWidth: 2) }
            }
        }
    }

    /// Lanes that cross the picture at the slant of the mark.
    private struct LaneLines: Shape {
        func path(in rect: CGRect) -> Path {
            Path { path in
                let slant = rect.height * 0.35
                for x in stride(from: -slant, through: rect.width, by: 46) {
                    path.move(to: CGPoint(x: x, y: rect.maxY))
                    path.addLine(to: CGPoint(x: x + slant, y: rect.minY))
                }
            }
        }
    }

    /// The shape of a picture and the ground it stands on, in one line of choices.
    struct LookChoice: View {
        @Binding var format: PictureFormat
        @Binding var look: PictureLook
        @Binding var photo: UIImage?

        var body: some View {
            HStack(spacing: 14) {
                Segments(selection: $format, options: PictureFormat.allCases, identifier: "share-format") { $0.title }
                HStack(spacing: 6) { ForEach([PictureLook.night, .orange, .light]) { swatch($0) } }
                PhotoChoice(photo: $photo, isCompact: true)
            }
        }

        private func swatch(_ choice: PictureLook) -> some View {
            let isOn = photo == nil && look == choice
            return Button {
                (look, photo) = (choice, nil)
            } label: {
                Circle().fill(choice.color).stroke(Theme.secondary.opacity(0.5), lineWidth: 1).frame(width: 26, height: 26)
                    .padding(4)
                    .overlay { if isOn { Circle().strokeBorder(Theme.accent, lineWidth: 2) } }
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(choice.title))
            .accessibilityAddTraits(isOn ? .isSelected : [])
        }
    }

    /// Puts a part into a picture, or takes it out.
    struct PictureChip: View {
        var title: String
        var isOn: Bool
        var identifier: String
        var toggle: () -> Void

        var body: some View {
            Button(action: toggle) {
                Label(title, systemImage: isOn ? "checkmark" : "plus")
                    .labelStyle(TightLabelStyle())
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .foregroundStyle(isOn ? Theme.background : Theme.text)
                    .background(isOn ? Theme.text : Theme.card, in: .capsule)
                    .overlay { if !isOn { Capsule().strokeBorder(Theme.line) } }
                    .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isOn ? .isSelected : [])
            .accessibilityIdentifier(identifier)
        }
    }

    /// Chips in a line that goes on beyond the edge.
    struct ChipRow<Chips: View>: View {
        @ViewBuilder var chips: Chips

        var body: some View {
            ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 8) { chips } }.scrollClipDisabled()
        }
    }

    /// Opens the maker of a picture.
    struct PictureButton<Sheet: View>: View {
        var title: LocalizedStringResource
        var identifier: String
        @ViewBuilder var sheet: Sheet
        @State private var isShown = false

        var body: some View {
            Button {
                isShown = true
            } label: {
                Label {
                    Text(title)
                } icon: {
                    Image(systemName: "square.and.arrow.up")
                }
                .labelStyle(.iconOnly).frame(width: 44, height: 44).contentShape(.rect)
            }
            .accessibilityIdentifier(identifier)
            .sheet(isPresented: $isShown) { sheet }
        }
    }
#endif
