import KulvarStats
import SwiftUI

struct ComparisonTable: View {
    var comparison: TrainingStats.Comparison
    var current: Period
    var previous: Period
    /// One of the periods is still running, so both are cut to the same number of days.
    var isPartial: Bool

    var body: some View {
        Card("Totals", subtitle: isPartial ? String(localized: "Same number of days") : nil) {
            Grid(alignment: .trailing, horizontalSpacing: 12, verticalSpacing: 12) {
                GridRow {
                    Text("Measure").gridColumnAlignment(.leading)
                    Text(current.shortTitle).frame(maxWidth: .infinity, alignment: .trailing)
                    Text(previous.shortTitle).frame(maxWidth: .infinity, alignment: .trailing)
                    Text("Change").frame(maxWidth: .infinity, alignment: .trailing)
                }
                .font(.caption)
                .foregroundStyle(Theme.secondary)
                ForEach(Metric.allCases) { metric in
                    Divider().overlay(Theme.line)
                    GridRow {
                        Text(metric.title)
                        Text(metric.format(comparison.current[metric])).fontWeight(.semibold)
                        Text(metric.format(comparison.previous[metric])).foregroundStyle(Theme.secondary)
                        if let change = comparison.change(metric) { ChangeLabel(change: change) } else { Text("–") }
                    }
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                }
            }
        }
        .accessibilityIdentifier("compare-table")
    }
}
