import SwiftUI
import Charts

struct ActivityView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let steps = Metric.steps.series(days: 7)
        Screen(title: "Activity", subtitle: "This week") {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(Metric.steps.latest.map { Metric.steps.format($0.value) } ?? "–").font(.largeTitle.weight(.semibold)).monospacedDigit()
                    Text("steps").foregroundStyle(.secondary)
                    Spacer()
                    Text(Metric.steps.latest.map { $0.date.formatted(.relative(presentation: .named)).capitalized } ?? "").font(.footnote).foregroundStyle(.secondary)
                }
                if steps.count >= 2 {
                    Chart(steps) { d in
                        BarMark(x: .value("Day", d.date, unit: .day), y: .value("Steps", d.value))
                            .foregroundStyle(Color.green).cornerRadius(5)
                    }
                    .chartYAxis(.hidden)
                    .frame(height: 90)
                    .accessibilityLabel("Steps per day this week")
                } else {
                    Text("Steps are counted by your watch and appear here after a sync.").font(.footnote).foregroundStyle(.secondary)
                }
            }
            .padding(16)
            .surface()

            EmptyCard(symbol: "figure.run", title: "No workouts yet",
                      text: "Workout and Gym Mode tracking from the watch is not set up yet. Until then, your all-day heart rate and steps are recorded.")
        }
    }
}
