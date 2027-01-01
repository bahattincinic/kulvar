#if os(iOS)
    import KulvarModel
    import KulvarStats
    import SwiftUI

    /// Opens the recap from the analysis.
    struct RecapButton: View {
        @Environment(TrainingStore.self) private var training
        var body: some View {
            if !training.activities.isEmpty {
                PictureButton(title: "Share a recap", identifier: "share-recap") { RecapSheet() }
            }
        }
    }

    /// Makes a picture of a week, a month or a year. The choices are kept for the next one.
    struct RecapSheet: View {
        @Environment(TrainingStore.self) private var training
        @AppStorage("recapBlocks") private var chosenBlocks = "change,chart,sports,longest"
        @AppStorage("recapLook") private var look = PictureLook.night
        @AppStorage("recapMetric") private var metric = Metric.duration
        @AppStorage("recapFormat") private var format = PictureFormat.story
        @State private var period = Period(.month, containing: Calendar.trainingNow())
        @State private var sport: Sport?
        @State private var photo: UIImage?
        @State private var records: [Records.Record] = []

        private var blocks: Set<RecapBlock> { Set(chosenBlocks.split(separator: ",").compactMap { RecapBlock(rawValue: String($0)) }) }

        var body: some View {
            let now = Calendar.trainingNow()
            let activities = sport.map { sport in training.activities.filter { $0.sport == sport } } ?? training.activities
            let recap = Recap(activities, in: period, records: records, now: now)
            PictureEditor(title: "Share a recap", name: period.title, format: format) {
                RecapPicture(
                    recap: recap, sport: sport, metric: metric, blocks: blocks, look: photo == nil ? look : .photo, format: format,
                    photo: photo)
            } controls: {
                Segments(
                    selection: Binding {
                        period.granularity
                    } set: {
                        period = Period($0, containing: now)
                    },
                    options: Granularity.allCases, identifier: "recap-granularity"
                ) { $0.title }
                HStack(spacing: 10) {
                    stepper(now: now)
                    Spacer(minLength: 0)
                    sportMenu
                }
                Segments(selection: $metric, options: Metric.allCases, identifier: "recap-metric") { $0.title }
                ChipRow { ForEach(RecapBlock.allCases) { chip($0) } }
                LookChoice(format: $format, look: $look, photo: $photo)
            }
            .task(id: training.activities) { records = await training.records() }
        }

        private func stepper(now: Date) -> some View {
            HStack(spacing: 0) {
                arrow("Previous", "chevron.left", by: -1).disabled(period.start <= (training.activities.last?.localStart ?? now))
                Text(period.compactTitle(now: now)).font(.subheadline.weight(.medium)).monospacedDigit().lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .accessibilityIdentifier("recap-period")
                arrow("Next", "chevron.right", by: 1).disabled(period.contains(now))
            }
            .background(Theme.card, in: .rect(cornerRadius: 11))
            .overlay { RoundedRectangle(cornerRadius: 11).strokeBorder(Theme.line) }
        }

        private func arrow(_ title: LocalizedStringResource, _ symbol: String, by count: Int) -> some View {
            Button {
                period = period.shifted(by: count)
            } label: {
                Label {
                    Text(title)
                } icon: {
                    Image(systemName: symbol).font(.footnote.weight(.semibold))
                }
                .labelStyle(.iconOnly).frame(width: 40, height: 36).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(count < 0 ? "recap-previous" : "recap-next")
        }

        private var sportMenu: some View {
            Picker(selection: $sport) {
                Text("All sports").tag(Sport?.none)
                ForEach(Sport.present(in: training.activities)) { Text($0.title).tag(Sport?.some($0)) }
            } label: {
                Text("Sport")
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .fixedSize()
            .accessibilityIdentifier("recap-sport")
        }

        private func chip(_ block: RecapBlock) -> some View {
            PictureChip(title: String(localized: block.title), isOn: blocks.contains(block), identifier: "recap-\(block.rawValue)") {
                let next = blocks.symmetricDifference([block])
                chosenBlocks = RecapBlock.allCases.filter(next.contains).map(\.rawValue).joined(separator: ",")
            }
        }
    }
#endif
