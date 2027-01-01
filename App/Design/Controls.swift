import KulvarModel
import SwiftUI

/// One row of sport chips; nil means every sport.
struct SportFilter<Leading: View>: View {
    @Binding var selection: Sport?
    var sports: [Sport]
    /// Another choice at the start of the same row.
    @ViewBuilder var leading: Leading

    init(selection: Binding<Sport?>, sports: [Sport], @ViewBuilder leading: () -> Leading = { EmptyView() }) {
        _selection = selection
        self.sports = sports
        self.leading = leading()
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                leading
                chip(nil, title: "All sports")
                ForEach(sports) { chip($0, title: $0.title) }
            }
        }
        .scrollClipDisabled()
    }

    private func chip(_ sport: Sport?, title: LocalizedStringResource) -> some View {
        let isSelected = selection == sport
        return FilterChip(title: title, isSelected: isSelected) {
            selection = sport
        } icon: {
            if let sport { Circle().fill(Theme.color(sport)).frame(width: 8, height: 8) }
        }
        .accessibilityIdentifier("sport-\(sport?.rawValue ?? "all")")
    }
}

/// One choice in a row of filters.
struct FilterChip<Icon: View>: View {
    var title: LocalizedStringResource
    var isSelected: Bool
    var action: () -> Void
    @ViewBuilder var icon: Icon

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                icon
                Text(title)
            }
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .foregroundStyle(isSelected ? Theme.background : Theme.text)
            .background(isSelected ? Theme.text : Theme.card, in: .capsule)
            .overlay { if !isSelected { Capsule().strokeBorder(Theme.line) } }
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

extension FilterChip where Icon == EmptyView {
    init(title: LocalizedStringResource, isSelected: Bool, action: @escaping () -> Void) {
        self.init(title: title, isSelected: isSelected, action: action) { EmptyView() }
    }
}

/// A few choices next to each other. The chosen one lies on top.
struct Segments<Value: Hashable>: View {
    @Binding var selection: Value
    var options: [Value]
    var identifier: String
    /// Shown in place of the titles where room is short. They are still read aloud.
    var symbol: ((Value) -> String)?
    var title: (Value) -> LocalizedStringResource

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { option in
                let isSelected = option == selection
                Button {
                    selection = option
                } label: {
                    Group {
                        if let symbol {
                            Image(systemName: symbol(option)).accessibilityLabel(Text(title(option)))
                        } else {
                            Text(title(option)).lineLimit(1).minimumScaleFactor(0.75)
                        }
                    }
                    .font(.subheadline.weight(isSelected ? .semibold : .medium))
                    .padding(.horizontal, options.count > 3 ? 4 : 12)
                    .frame(maxWidth: .infinity, minHeight: 32)
                    .foregroundStyle(isSelected ? Theme.text : Theme.secondary)
                    .background {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 8).fill(Theme.segment)
                                .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
                        }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Theme.raised, in: .rect(cornerRadius: 11))
        .accessibilityRegion(identifier)
    }
}

/// A range of days between two arrows that step through time.
struct DatePill: View {
    var title: String
    /// Nil where stepping makes no sense; an arrow without a target is disabled.
    var step: ((Int) -> Void)?
    var canGoForward = false
    var identifier: String
    var action: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            if let step { arrow("Previous", "chevron.left") { step(-1) } }
            Button(action: action) {
                HStack(spacing: 7) {
                    Image(systemName: "calendar").imageScale(.medium)
                    Text(title).lineLimit(1).minimumScaleFactor(0.75)
                }
                .font(.subheadline.weight(.medium))
                .monospacedDigit()
                .padding(.horizontal, step == nil ? 14 : 4)
                .frame(minHeight: 36)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(identifier)
            if let step { arrow("Next", "chevron.right") { step(1) }.disabled(!canGoForward) }
        }
        .background(Theme.card, in: .rect(cornerRadius: 11))
        .overlay { RoundedRectangle(cornerRadius: 11).strokeBorder(Theme.line) }
    }

    private func arrow(_ title: LocalizedStringResource, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label {
                Text(title)
            } icon: {
                Image(systemName: symbol).font(.footnote.weight(.semibold))
            }
            .labelStyle(.iconOnly)
            .frame(width: 34, height: 36)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("\(identifier)-\(symbol == "chevron.left" ? "previous" : "next")")
    }
}
