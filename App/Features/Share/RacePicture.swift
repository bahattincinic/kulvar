#if os(iOS)
    import KulvarModel
    import KulvarStats
    import SwiftUI

    /// What the picture of one race can show besides its name and its large figure.
    enum RaceBlock: String, CaseIterable, Identifiable {
        case place, goals, training, checklist

        var id: String { rawValue }
        var title: LocalizedStringResource {
            switch self {
            case .place: "Place"
            case .goals: "Goals"
            case .training: "Training"
            case .checklist: "Checklist"
            }
        }

        func isEmpty(for race: Race) -> Bool {
            switch self {
            case .place: race.place.isEmpty
            case .goals: race.goals.isEmpty
            case .training: false
            case .checklist: race.tasks.isEmpty
            }
        }
    }

    /// One race: the days until then, or how it went.
    struct RacePicture: View {
        var race: Race
        var activities: [Activity]
        var now: Date
        var blocks: Set<RaceBlock>
        var look: PictureLook
        var format: PictureFormat
        var photo: UIImage?

        var body: some View {
            PictureFrame(look: look, format: format, photo: photo) { content($0) }
        }

        private func content(_ u: CGFloat) -> some View {
            VStack(alignment: .leading, spacing: 18 * u) {
                VStack(alignment: .leading, spacing: 5 * u) {
                    Label {
                        Text(race.kind.title)
                    } icon: {
                        Image(systemName: race.sport.symbol).foregroundStyle(look.color(Theme.color(race.sport)))
                    }
                    .font(.system(size: 15 * u, weight: .semibold))
                    Text(race.title).font(.system(size: 34 * u, weight: .bold)).tracking(-0.8).lineLimit(3).minimumScaleFactor(0.7)
                    Text(blocks.contains(.place) && !race.place.isEmpty ? "\(Format.day(race.day)) · \(race.place)" : Format.day(race.day))
                        .font(.system(size: 14 * u)).foregroundStyle(look.faint).lineLimit(2)
                }
                figure(u)
                if blocks.contains(.goals), !race.goals.isEmpty { goals(u) }
                if blocks.contains(.training), let buildUp = race.buildUp(activities, now: now) { training(buildUp, u) }
                if blocks.contains(.checklist), !race.tasks.isEmpty { checklist(u) }
            }
        }

        @ViewBuilder private func figure(_ u: CGFloat) -> some View {
            let days = race.daysLeft(now: now)
            if days > 1 {
                HStack(alignment: .firstTextBaseline, spacing: 9 * u) {
                    Text(Format.whole(Double(days))).font(.system(size: 88 * u, weight: .bold)).tracking(-3 * u)
                    Text("days to go").font(.system(size: 20 * u, weight: .medium)).foregroundStyle(look.faint)
                }
                .lineLimit(1)
            } else if days >= 0 {
                Text(race.countdown(now: now)).font(.system(size: 60 * u, weight: .bold)).tracking(-1.5).lineLimit(1)
                    .minimumScaleFactor(0.6)
            } else if let result = race.result(in: activities) {
                VStack(alignment: .leading, spacing: 2 * u) {
                    FigureText(Format.clock(result.duration), size: 66 * u).minimumScaleFactor(0.5)
                    let effort = Format.effort(result.averageSpeed, sport: result.sport)
                    Text([result.distance > 0 ? Format.distance(result) : nil, effort].compactMap(\.self).joined(separator: " · "))
                        .font(.system(size: 17 * u, weight: .medium)).foregroundStyle(look.faint)
                }
            }
        }

        private func goals(_ u: CGFloat) -> some View {
            VStack(alignment: .leading, spacing: 7 * u) {
                ForEach(race.goals.prefix(4), id: \.self) { goal in
                    HStack(alignment: .firstTextBaseline, spacing: 9 * u) {
                        Image(systemName: "target").foregroundStyle(look.highlight)
                        Text(goal).lineLimit(2)
                    }
                    .font(.system(size: 16 * u, weight: .medium))
                }
            }
        }

        private func training(_ buildUp: BuildUp, _ u: CGFloat) -> some View {
            VStack(alignment: .leading, spacing: 8 * u) {
                Text(race.daysLeft(now: now) < 0 ? "The four weeks before" : "The last four weeks")
                    .font(.system(size: 12 * u, weight: .medium)).foregroundStyle(look.faint)
                HStack(alignment: .top, spacing: 14 * u) {
                    small("Per week", buildUp.metric.format(buildUp.perWeek), u)
                    small("Sessions", Metric.count.format(buildUp.totals[.count]), u)
                    small("Longest", buildUp.longestText, u)
                }
            }
        }

        private func small(_ title: LocalizedStringResource, _ value: String, _ u: CGFloat) -> some View {
            VStack(alignment: .leading, spacing: 2 * u) {
                FigureText(value, size: 21 * u).minimumScaleFactor(0.6)
                Text(title).font(.system(size: 12 * u)).foregroundStyle(look.faint).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }

        private func checklist(_ u: CGFloat) -> some View {
            let done = race.tasks.count(where: \.isDone)
            return VStack(alignment: .leading, spacing: 8 * u) {
                Label("\(done) of \(race.tasks.count) ready", systemImage: "checklist").font(.system(size: 14 * u, weight: .semibold))
                HStack(spacing: 4 * u) {
                    ForEach(race.tasks.indices, id: \.self) {
                        Capsule().fill($0 < done ? look.highlight : look.ink.opacity(0.2)).frame(height: 6 * u)
                    }
                }
            }
        }
    }

    /// Several races under each other: the season ahead, or those that are over with their times.
    struct RaceListPicture: View {
        var races: [Race]
        var isPast: Bool
        var activities: [Activity]
        var now: Date
        var look: PictureLook
        var format: PictureFormat
        var photo: UIImage?

        var body: some View {
            PictureFrame(look: look, format: format, photo: photo) { content($0) }
        }

        private func content(_ u: CGFloat) -> some View {
            // A race alone at the end takes the line that would say there is one more.
            let room = format == .story ? 7 : 5
            let shown = races.count > room ? races.prefix(room - 1) : races[...]
            return VStack(alignment: .leading, spacing: 20 * u) {
                VStack(alignment: .leading, spacing: 2 * u) {
                    Text(isPast ? "Past races" : "Ahead").font(.system(size: 19 * u, weight: .semibold))
                    if isPast {
                        FigureText(races.count.formatted(), size: 66 * u)
                    } else if let next = races.first {
                        FigureText(next.countdown(now: now), size: 58 * u).minimumScaleFactor(0.5)
                        Text("Next: \(next.title)").font(.system(size: 14 * u)).foregroundStyle(look.faint).lineLimit(1)
                    }
                }
                VStack(spacing: 13 * u) { ForEach(shown) { row($0, u) } }
                if shown.count < races.count {
                    Text("and \(races.count - shown.count) more").font(.system(size: 13 * u)).foregroundStyle(look.faint)
                }
            }
        }

        private func row(_ race: Race, _ u: CGFloat) -> some View {
            HStack(spacing: 11 * u) {
                Image(systemName: race.sport.symbol).font(.system(size: 16 * u)).frame(width: 22 * u)
                    .foregroundStyle(look.color(Theme.color(race.sport)))
                VStack(alignment: .leading, spacing: 1 * u) {
                    Text(race.title).font(.system(size: 16 * u, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.75)
                    Text("\(String(localized: race.kind.title)) · \(Format.day(race.day))")
                        .font(.system(size: 11.5 * u)).foregroundStyle(look.faint).lineLimit(1).minimumScaleFactor(0.75)
                }
                Spacer(minLength: 6)
                if !isPast {
                    FigureText(race.countdown(now: now), size: 18 * u).fixedSize()
                } else if let result = race.result(in: activities) {
                    FigureText(Format.clock(result.duration), size: 18 * u).fixedSize()
                }
            }
        }
    }

    /// Makes a picture of one race or of all of them.
    struct RacePictureSheet: View {
        enum Subject: Hashable {
            case ahead, past
            case race(Race.ID)
        }

        @State var subject: Subject
        @Environment(TrainingStore.self) private var training
        @Environment(PersonalDataStore.self) private var personal
        @AppStorage("raceBlocks") private var chosenBlocks = "place,goals,training"
        @AppStorage("recapLook") private var look = PictureLook.night
        @AppStorage("recapFormat") private var format = PictureFormat.story
        @State private var photo: UIImage?

        private var blocks: Set<RaceBlock> { Set(chosenBlocks.split(separator: ",").compactMap { RaceBlock(rawValue: String($0)) }) }

        var body: some View {
            let now = Calendar.trainingNow()
            let (ahead, past) = (personal.races.all.upcoming(now: now), personal.races.all.past(now: now))
            let race = race(subject)
            let look = photo == nil ? look : .photo
            PictureEditor(title: "Share picture", name: title(subject), format: format) {
                if let race {
                    RacePicture(
                        race: race, activities: training.activities, now: now, blocks: blocks, look: look, format: format, photo: photo)
                } else {
                    RaceListPicture(
                        races: subject == .past ? past : ahead, isPast: subject == .past, activities: training.activities, now: now,
                        look: look, format: format, photo: photo)
                }
            } controls: {
                MenuPill(
                    label: "Races", selection: $subject,
                    options: (ahead.isEmpty ? [] : [.ahead]) + (past.isEmpty ? [] : [.past]) + (ahead + past).map { .race($0.id) },
                    identifier: "picture-race", title: title)
                if let race {
                    ChipRow { ForEach(RaceBlock.allCases.filter { !$0.isEmpty(for: race) }) { chip($0) } }
                }
                LookChoice(format: $format, look: $look, photo: $photo)
            }
        }

        private func race(_ subject: Subject) -> Race? {
            guard case .race(let id) = subject else { return nil }
            return personal.races.all.first { $0.id == id }
        }

        private func title(_ subject: Subject) -> String {
            switch subject {
            case .ahead: String(localized: "All races ahead")
            case .past: String(localized: "All past races")
            case .race: race(subject)?.title ?? ""
            }
        }

        private func chip(_ block: RaceBlock) -> some View {
            PictureChip(title: String(localized: block.title), isOn: blocks.contains(block), identifier: "picture-\(block.rawValue)") {
                let next = blocks.symmetricDifference([block])
                chosenBlocks = RaceBlock.allCases.filter(next.contains).map(\.rawValue).joined(separator: ",")
            }
        }
    }
#endif
