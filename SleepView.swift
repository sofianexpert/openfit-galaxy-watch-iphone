import SwiftUI
import Charts

struct SleepView: View {
    @Environment(AppModel.self) private var model

    private func text(_ minutes: Int) -> String { minutes >= 60 ? "\(minutes / 60) h \(minutes % 60) min" : "\(minutes) min" }

    var body: some View {
        let night = model.watchData?.daily.lastNight
        Screen(title: "Sleep", subtitle: night.map { "\(Date(timeIntervalSince1970: $0.start).formatted(date: .omitted, time: .shortened)) – \(Date(timeIntervalSince1970: $0.end).formatted(date: .omitted, time: .shortened))" }) {
            if let night {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(text(night.minutes)).font(.largeTitle.weight(.semibold)).monospacedDigit()
                        Spacer()
                        Text("Estimated").font(.footnote).foregroundStyle(.secondary)
                    }
                    Chart {
                        BarMark(xStart: .value("Start", Date(timeIntervalSince1970: night.start)),
                                xEnd: .value("End", Date(timeIntervalSince1970: night.end)),
                                y: .value("Sleep", "Asleep"), height: .fixed(26))
                            .foregroundStyle(Color.indigo).cornerRadius(6)
                    }
                    .chartYAxis(.hidden)
                    .frame(height: 70)
                    .accessibilityLabel("Time asleep")
                }
                .padding(16)
                .surface()

                NavigationLink(value: Metric.sleep) { MetricCard(metric: .sleep) }.buttonStyle(.plain)
                FootNote("Sleep is estimated from how still your wrist was and how calm your heart rate was. OpenFit does not show light, deep or REM stages, because the watch's data cannot support them honestly yet.")
            } else {
                EmptyCard(symbol: "moon.zzz", title: "No night recorded yet",
                          text: "Wear your watch to bed with OpenFit running on it. After you wake up, open OpenFit and your night appears here.")
            }

            Button { Task { await toggleSleepMode() } } label: {
                Text(model.activities.isSleepActive ? "End Sleep Mode" : "Start Sleep Mode")
                    .font(.body.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
            .tint(.primary).foregroundStyle(Color.canvas)
            .padding(.top, 8)
            if let problem = model.activities.lastProblem {
                Label(problem, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 8)
            } else {
                FootNote("Sleep Mode shows a quiet timer on your Lock Screen and Dynamic Island while your watch records.")
            }
        }
    }

    private func toggleSleepMode() async {
        if model.activities.isSleepActive {
            await model.activities.endSleep()
        } else {
            model.activities.startSleep(watchRecording: model.source != .none)
        }
    }
}
