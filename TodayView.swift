import SwiftUI

struct TodayView: View {
    @Environment(AppModel.self) private var model
    private let grid = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        Screen(title: "Today", subtitle: Date().formatted(.dateTime.weekday(.wide).day().month(.wide)), showsSettings: true) {
            if let d = model.watchData {
                VStack(spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(d.latestHR.map(String.init) ?? "–").font(.system(size: 56, weight: .semibold)).monospacedDigit()
                        Text("bpm").font(.title3).foregroundStyle(.secondary)
                    }
                    Text(d.latestTime.map { "Heart rate, \($0.formatted(.relative(presentation: .named)))" } ?? "Heart rate")
                        .font(.footnote).foregroundStyle(.secondary)
                    if let steps = model.snapshot.steps {
                        Label("\(steps.formatted()) steps today", systemImage: "figure.walk").font(.subheadline).padding(.top, 4)
                    }
                }
                .frame(maxWidth: .infinity).padding(20).surface(radius: 28)
            } else {
                EmptyCard(symbol: "applewatch", title: "No watch data yet",
                          text: "Wear your Galaxy Watch with OpenFit open on it. Your numbers appear here after the first sync.")
            }

            LazyVGrid(columns: grid, spacing: 12) {
                ForEach([Metric.sleep, .steps, .hrv, .restingHR, .skinTemp, .recovery], id: \.self) { m in
                    NavigationLink(value: m) { MetricCard(metric: m) }.buttonStyle(.plain)
                }
            }
            FootNote("Everything here is measured or estimated from your watch. A number that is not available yet shows a dash, and the reason is one tap away.")
        }
    }
}
