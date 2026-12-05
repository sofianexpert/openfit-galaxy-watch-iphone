import SwiftUI
import Charts

/// A metric at a glance: value, how it compares with usual, and a 14-day sparkline.
/// With no real data it says so instead of showing a number.
struct MetricCard: View {
    let metric: Metric

    var body: some View {
        let points = metric.series(days: 14)
        let latest = metric.latest
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: metric.symbol)
                    .font(.caption.weight(.semibold)).foregroundStyle(.white)
                    .frame(width: 24, height: 24)
                    .background(metric.tint, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .accessibilityHidden(true)
                Text(metric.short).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption2.weight(.semibold)).foregroundStyle(.tertiary)
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(latest.map { metric.format($0.value) } ?? "–").font(.title.weight(.semibold)).monospacedDigit().minimumScaleFactor(0.7).lineLimit(1)
                if latest != nil, !metric.unit.isEmpty { Text(metric.unit).font(.caption).foregroundStyle(.secondary) }
            }
            if let c = metric.comparison {
                Label(c.text, systemImage: c.symbol).font(.caption).foregroundStyle(.secondary)
            } else if let latest {
                Text(latest.date.formatted(.relative(presentation: .named, unitsStyle: .wide)).capitalized).font(.caption).foregroundStyle(.secondary)
            } else {
                Text(metric.unavailableReason == nil ? "No data yet" : "Not available yet").font(.caption).foregroundStyle(.secondary)
            }
            if points.count >= 2 {
                Chart(points) { p in
                    if metric.isBars {
                        BarMark(x: .value("Day", p.date, unit: .day), y: .value("Value", p.value)).foregroundStyle(metric.tint.opacity(0.85)).cornerRadius(2)
                    } else {
                        LineMark(x: .value("Day", p.date), y: .value("Value", p.value))
                            .foregroundStyle(metric.tint).interpolationMethod(.catmullRom)
                            .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                    }
                }
                .chartXAxis(.hidden).chartYAxis(.hidden)
                .chartYScale(domain: .automatic(includesZero: metric.isBars))
                .frame(height: 36)
                .accessibilityHidden(true)
            } else {
                Color.clear.frame(height: 36)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface()
        .accessibilityElement(children: .combine)
        .accessibilityLabel(latest.map { "\(metric.title), \(metric.format($0.value)) \(metric.unit)." } ?? "\(metric.title), no data yet.")
        .accessibilityHint("Opens the trend")
    }
}
