import AuthenticationServices
import Charts
import KulvarModel
import KulvarPolar
import KulvarStats
import SwiftUI

/// The overview's short version: what was measured last, and how it compares.
struct RecoveryCard: View {
    @Environment(AppRouter.self) private var router
    @Environment(PersonalDataStore.self) private var personal

    var body: some View {
        let recovery = Recovery(personal.body.days, now: Calendar.trainingNow())
        let readings = recovery.measures.compactMap { measure in recovery.latest(measure).map { (measure: measure, reading: $0) } }
        Button {
            router.screen = .recovery
        } label: {
            Card(.recovery) {
                if readings.isEmpty {
                    if personal.body.isReading {
                        ProgressView().frame(maxWidth: .infinity, minHeight: 120)
                    } else {
                        Text(personal.body.problems.isEmpty ? "Nothing measured in the last days." : "Could not be read. Open it to see why.")
                            .foregroundStyle(Theme.secondary)
                    }
                }
                VStack(spacing: 0) {
                    ForEach(readings, id: \.measure) { measure, reading in
                        row(measure, reading)
                        if measure != readings.last?.measure { Divider().overlay(Theme.line) }
                    }
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("recovery-card")
    }

    private func row(_ measure: RecoveryMeasure, _ reading: Recovery.Reading) -> some View {
        HStack(spacing: 14) {
            IconCircle(symbol: measure.symbol, color: measure.color)
            VStack(alignment: .leading, spacing: 2) {
                Text(measure.title).fontWeight(.medium)
                Text(reading.comparison(measure)).font(.caption).foregroundStyle(Theme.secondary)
            }
            Spacer(minLength: 8)
            if let standing = reading.standing, standing != .usual {
                Image(systemName: standing == .above ? "arrow.up" : "arrow.down").font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.secondary).accessibilityHidden(true)
            }
            FigureText(measure.format(reading.value), size: 20)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .monospacedDigit()
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }
}
