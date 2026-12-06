import SwiftUI

struct BodyView: View {
    @Environment(AppModel.self) private var model

    private func row(_ m: Metric) -> some View {
        NavigationLink(value: m) {
            MetricRow(symbol: m.symbol, tint: m.tint, title: m.title,
                      value: m.latest.map { m.format($0.value) } ?? "Not available", unit: m.latest == nil ? nil : m.unit)
        }.buttonStyle(.plain)
    }

    var body: some View {
        Screen(title: "Body", subtitle: "Estimates, not diagnoses") {
            GroupedBlock {
                row(.skinTemp)
                row(.vo2max)
                row(.bloodPressure)
                row(.spo2)
                row(.breathing)
            }
            FootNote("A metric shows Not available when your watch does not give OpenFit a trustworthy source for it. Tap one to see why. Nothing here is a made-up placeholder.")
        }
    }
}
