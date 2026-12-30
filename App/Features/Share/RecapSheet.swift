#if os(iOS)
    import KulvarModel
    import KulvarStats
    import SwiftUI

    /// Opens the recap from the analysis.
    struct RecapButton: View {
        @Environment(AppModel.self) private var model
        @State private var isShown = false

        var body: some View {
            if !model.activities.isEmpty {
                Button("Share a recap", systemImage: "square.and.arrow.up") { isShown = true }
                    .labelStyle(.iconOnly)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
                    .accessibilityIdentifier("share-recap")
                    .sheet(isPresented: $isShown) { RecapSheet() }
            }
        }
    }

    /// Makes a picture of a week, a month or a year. The choices are kept for the next one.
    struct RecapSheet: View {
        @Environment(AppModel.self) private var model
        @AppStorage("recapBlocks") private var chosenBlocks = "change,chart,sports,longest"
        @AppStorage("recapLook") private var look = RecapLook.night
        @AppStorage("recapMetric") private var metric = Metric.duration
        @AppStorage("recapFormat") private var format = PictureFormat.story
        @State private var period = Period(.month, containing: Calendar.trainingNow())
        @State private var sport: Sport?
        @State private var photo: UIImage?
        @State private var records: [Records.Record] = []

        private var blocks: Set<RecapBlock> { Set(chosenBlocks.split(separator: ",").compactMap { RecapBlock(rawValue: String($0)) }) }

        var body: some View {
            let now = Calendar.trainingNow()
            let activities = sport.map { sport in model.activities.filter { $0.sport == sport } } ?? model.activities
            let recap = Recap(activities, in: period, records: records, now: now)
            PictureEditor(title: "Share a recap", name: period.title, format: format) {
                RecapPicture(
                    recap: recap, sport: sport, metric: metric, blocks: blocks, look: photo == nil ? shownLook : .photo, format: format,
                    photo: photo)
            } controls: {
                Segments(
                    selection: Binding { period.granularity } set: { period = Period($0, containing: now) },
                    options: Granularity.allCases, identifier: "recap-granularity"
                ) { $0.title }
                HStack(spacing: 10) {
                    stepper(now: now)
                    Spacer(minLength: 0)
                    sportMenu
                }
                Segments(selection: $metric, options: Metric.allCases, identifier: "recap-metric") { $0.title }
                ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 8) { ForEach(RecapBlock.allCases) { chip($0) } } }
                    .scrollClipDisabled()
                HStack(spacing: 14) {
                    Segments(selection: $format, options: PictureFormat.allCases, identifier: "share-format") { $0.title }
                    HStack(spacing: 6) { ForEach([RecapLook.night, .orange, .light]) { swatch($0) } }
                    PhotoChoice(photo: $photo, isCompact: true)
                }
            }
            .task(id: model.activities) { records = await model.records() }
        }

        private var shownLook: RecapLook { look == .photo ? .night : look }

        private func stepper(now: Date) -> some View {
            HStack(spacing: 0) {
                arrow("Previous", "chevron.left", by: -1).disabled(period.start <= (model.activities.last?.localStart ?? now))
                Text(period.compactTitle(now: now)).font(.subheadline.weight(.medium)).monospacedDigit().lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .accessibilityIdentifier("recap-period")
                arrow("Next", "chevron.right", by: 1).disabled(period.contains(now))
            }
            .background(Theme.card, in: .rect(cornerRadius: 11))
            .overlay { RoundedRectangle(cornerRadius: 11).strokeBorder(Theme.line) }
        }

        private func arrow(_ title: LocalizedStringResource, _ symbol: String, by count: Int) -> some View {
            Button { period = period.shifted(by: count) } label: {
                Label { Text(title) } icon: { Image(systemName: symbol).font(.footnote.weight(.semibold)) }
                    .labelStyle(.iconOnly).frame(width: 40, height: 36).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(count < 0 ? "recap-previous" : "recap-next")
        }

        private var sportMenu: some View {
            Picker(selection: $sport) {
                Text("All sports").tag(Sport?.none)
                ForEach(Sport.present(in: model.activities)) { Text($0.title).tag(Sport?.some($0)) }
            } label: {
                Text("Sport")
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .fixedSize()
            .accessibilityIdentifier("recap-sport")
        }

        private func swatch(_ choice: RecapLook) -> some View {
            let isOn = photo == nil && shownLook == choice
            return Button { (look, photo) = (choice, nil) } label: {
                Circle().fill(choice.color).stroke(Theme.secondary.opacity(0.5), lineWidth: 1).frame(width: 26, height: 26)
                    .padding(4)
                    .overlay { if isOn { Circle().strokeBorder(Theme.accent, lineWidth: 2) } }
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(choice.title))
            .accessibilityAddTraits(isOn ? .isSelected : [])
        }

        private func chip(_ block: RecapBlock) -> some View {
            let isOn = blocks.contains(block)
            return Button {
                let next = blocks.symmetricDifference([block])
                chosenBlocks = RecapBlock.allCases.filter(next.contains).map(\.rawValue).joined(separator: ",")
            } label: {
                Label { Text(block.title) } icon: { Image(systemName: isOn ? "checkmark" : "plus") }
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
            .accessibilityIdentifier("recap-\(block.rawValue)")
        }
    }
#endif
