import SwiftUI
import WidgetKit

/// One view for every widget family, so the layout can be checked in the app too.
/// Shows only what the watch has really supplied; a missing number shows a dash.
struct SummaryView: View {
    let snapshot: DailySnapshot
    let family: WidgetFamily

    private func text(_ v: Int?, _ unit: String = "") -> String { v.map { "\($0)\(unit)" } ?? "–" }

    var body: some View {
        switch family {
        case .accessoryCircular:
            VStack(spacing: 0) {
                Image(systemName: "heart.fill").font(.caption)
                Text(text(snapshot.latestHR)).font(.headline).monospacedDigit()
            }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Text("Heart \(text(snapshot.latestHR)) bpm").font(.headline)
                Text("Slept \(snapshot.sleepText ?? "–")").font(.caption)
                Text("HRV \(text(snapshot.hrv, " ms"))").font(.caption)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .accessoryInline:
            Text("Heart \(text(snapshot.latestHR)) · Slept \(snapshot.sleepText ?? "–")")
        case .systemMedium:
            VStack(alignment: .leading, spacing: 8) {
                row("heart.fill", .red, "Heart rate", text(snapshot.latestHR, " bpm"))
                row("moon.fill", .indigo, "Sleep", snapshot.sleepText ?? "–")
                row("waveform.path.ecg", .green, "HRV", text(snapshot.hrv, " ms"))
                row("figure.walk", .green, "Steps", snapshot.steps.map { $0.formatted() } ?? "–")
                if !snapshot.hasData { Text("Open OpenFit to sync your watch").font(.caption2).foregroundStyle(.secondary) }
            }
        default:
            VStack(spacing: 6) {
                Image(systemName: "heart.fill").foregroundStyle(.red)
                Text(text(snapshot.latestHR)).font(.largeTitle.weight(.semibold)).monospacedDigit()
                Text(snapshot.hasData ? "bpm, latest" : "Open OpenFit to sync").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func row(_ symbol: String, _ tint: Color, _ title: String, _ value: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).font(.caption.weight(.semibold)).foregroundStyle(.white)
                .frame(width: 22, height: 22).background(tint, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            Text(title).font(.subheadline)
            Spacer(minLength: 4)
            Text(value).font(.subheadline.weight(.semibold)).monospacedDigit()
        }
    }
}
