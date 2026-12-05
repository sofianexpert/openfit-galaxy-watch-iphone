import SwiftUI
import Charts

struct MetricDetailView: View {
    let metric: Metric
    @State private var days = 30
    @State private var selected: Date?

    private var points: [MetricPoint] { metric.series(days: days) }
    private var average: Double { points.isEmpty ? 0 : points.map(\.value).reduce(0, +) / Double(points.count) }
    private var picked: MetricPoint? {
        guard let selected else { return nil }
        return points.min { abs($0.date.timeIntervalSince(selected)) < abs($1.date.timeIntervalSince(selected)) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text((picked ?? metric.latest).map { metric.format($0.value) } ?? "–").font(.largeTitle.weight(.semibold)).monospacedDigit()
                        if (picked ?? metric.latest) != nil, !metric.unit.isEmpty { Text(metric.unit).foregroundStyle(.secondary) }
                    }
                    Text((picked ?? metric.latest).map { $0.date.formatted(.dateTime.weekday(.wide).day().month()) } ?? "No data yet")
                        .font(.subheadline).foregroundStyle(.secondary)
                    if picked == nil, let c = metric.comparison {
                        Label(c.text, systemImage: c.symbol).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 4)

                Picker("Range", selection: $days) {
                    Text("7 days").tag(7); Text("30 days").tag(30); Text("90 days").tag(90)
                }
                .pickerStyle(.segmented)

                if points.isEmpty {
                    EmptyCard(symbol: metric.symbol, title: metric.unavailableReason == nil ? "No data yet" : "Not available yet", text: metric.emptyText)
                } else {
                    chart
                        .frame(height: 220)
                        .padding(16).surface()

                    SectionTitle("Summary")
                    GroupedBlock {
                        MetricRow(symbol: nil, tint: .clear, title: "Average", value: metric.format(average), unit: metric.unit)
                        MetricRow(symbol: nil, tint: .clear, title: "Lowest", value: metric.format(points.map(\.value).min() ?? 0), unit: metric.unit)
                        MetricRow(symbol: nil, tint: .clear, title: "Highest", value: metric.format(points.map(\.value).max() ?? 0), unit: metric.unit)
                        if let usual = metric.usual {
                            MetricRow(symbol: nil, tint: .clear, title: "Your usual range",
                                      value: "\(metric.format(usual.lowerBound)) – \(metric.format(usual.upperBound))", unit: metric.unit)
                        }
                    }
                }

                SectionTitle("What this means")
                Text(metric.explanation).font(.body).padding(.horizontal, 4)
                if let note = metric.estimateNote {
                    Label(note, systemImage: "info.circle").font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 4).padding(.top, 4)
                }
            }
            .padding(.horizontal, 16).padding(.bottom, 24)
        }
        .background(Color.canvas)
        .navigationTitle(metric.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var chart: some View {
        Chart {
            if !metric.isBars, let usual = metric.usual {
                RectangleMark(yStart: .value("Low", usual.lowerBound), yEnd: .value("High", usual.upperBound))
                    .foregroundStyle(Color.primary.opacity(0.08))
            }
            ForEach(points) { p in
                if metric.isBars {
                    BarMark(x: .value("Day", p.date, unit: .day), y: .value("Value", p.value))
                        .foregroundStyle(metric.tint.opacity(picked == nil || picked?.date == p.date ? 0.95 : 0.4)).cornerRadius(3)
                } else {
                    LineMark(x: .value("Day", p.date), y: .value("Value", p.value))
                        .foregroundStyle(metric.tint).interpolationMethod(.catmullRom)
                        .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                }
            }
            if let picked {
                RuleMark(x: .value("Day", picked.date)).foregroundStyle(Color.primary.opacity(0.3))
                if !metric.isBars { PointMark(x: .value("Day", picked.date), y: .value("Value", picked.value)).foregroundStyle(metric.tint) }
            } else if let last = points.last, !metric.isBars {
                PointMark(x: .value("Day", last.date), y: .value("Value", last.value)).foregroundStyle(metric.tint)
            }
        }
        .chartXSelection(value: $selected)
        .chartYScale(domain: .automatic(includesZero: metric.isBars))
        .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) { _ in AxisGridLine().foregroundStyle(Color.primary.opacity(0.06)); AxisValueLabel(format: .dateTime.day().month(), centered: false) } }
        .chartYAxis { AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { _ in AxisGridLine().foregroundStyle(Color.primary.opacity(0.06)); AxisValueLabel() } }
        .accessibilityLabel("\(metric.title) over the last \(days) days")
    }
}
