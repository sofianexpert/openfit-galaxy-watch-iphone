import SwiftUI

struct MetricPoint: Identifiable {
    let date: Date
    let value: Double
    var id: Date { date }
}

/// Every number OpenFit can show with a trend. All values come from what the watch recorded; a metric the watch cannot supply says so.
enum Metric: String, CaseIterable, Identifiable, Hashable {
    case recovery, sleep, steps, strain, hrv, restingHR, breathing, spo2, skinTemp, vo2max, bloodPressure
    var id: String { rawValue }

    var title: String {
        switch self {
        case .recovery: "Recovery"
        case .sleep: "Sleep"
        case .steps: "Steps"
        case .strain: "Strain"
        case .hrv: "Heart rate variability"
        case .restingHR: "Resting heart rate"
        case .breathing: "Breathing rate"
        case .spo2: "Blood oxygen"
        case .skinTemp: "Skin temperature"
        case .vo2max: "Fitness (VO2 max)"
        case .bloodPressure: "Blood pressure"
        }
    }

    var short: String {
        switch self {
        case .hrv: "HRV"
        case .restingHR: "Resting HR"
        case .vo2max: "Fitness"
        default: title
        }
    }

    var symbol: String {
        switch self {
        case .recovery: "heart.circle.fill"
        case .sleep: "moon.fill"
        case .steps: "figure.walk"
        case .strain: "bolt.fill"
        case .hrv: "waveform.path.ecg"
        case .restingHR: "heart.fill"
        case .breathing: "lungs.fill"
        case .spo2: "drop.fill"
        case .skinTemp: "thermometer.medium"
        case .vo2max: "figure.run"
        case .bloodPressure: "gauge.with.dots.needle.67percent"
        }
    }

    var tint: Color {
        switch self {
        case .recovery: .green
        case .sleep: .indigo
        case .steps: .green
        case .strain: .blue
        case .hrv: .green
        case .restingHR: .red
        case .breathing: .mint
        case .spo2: .cyan
        case .skinTemp: .orange
        case .vo2max: .orange
        case .bloodPressure: .pink
        }
    }

    var unit: String {
        switch self {
        case .recovery: "%"
        case .sleep: ""
        case .steps: "steps"
        case .strain: "of 21"
        case .hrv: "ms"
        case .restingHR: "bpm"
        case .breathing: "/ min"
        case .spo2: "%"
        case .skinTemp: "°C"
        case .vo2max: "mL/kg/min"
        case .bloodPressure: "mmHg"
        }
    }

    /// Bars suit totals per day; lines suit readings that drift.
    var isBars: Bool { self == .sleep || self == .strain || self == .steps }

    var domainHint: ClosedRange<Double>? {
        switch self {
        case .recovery: 0...100
        case .strain: 0...21
        case .spo2: 90...100
        default: nil
        }
    }

    var estimateNote: String? {
        switch self {
        case .vo2max: "Wrist estimates often miss by 10–15%, so treat this as a rough trend."
        case .bloodPressure: "A cuff-calibrated estimate with about ±10 mmHg typical error. Not for medical decisions."
        case .sleep: "OpenFit estimates sleep from movement and heart rate, so it does not show light, deep or REM stages."
        case .recovery: "OpenFit's own score, built from your HRV, resting heart rate, breathing and sleep."
        case .hrv: "Measured while you sleep, when your wrist is still, because movement spoils beat timing."
        case .skinTemp: "Shown as a change from your own usual, measured during sleep."
        default: nil
        }
    }

    var explanation: String {
        switch self {
        case .recovery: "How ready your body looks for effort today, compared with your own recent normal. Higher means more ready."
        case .sleep: "Time you were asleep, estimated from how still your wrist was and how calm your heart rate was. Consistent sleep matters more than any single night."
        case .steps: "Steps counted by the watch's own step sensor, added up for each day."
        case .strain: "How much load your day put on your heart, from 0 to 21. It builds with the time you spend at higher heart rates."
        case .hrv: "The tiny variation between heartbeats. It tends to rise when you are rested and fall under stress, illness or heavy training."
        case .restingHR: "Your heart rate when calm. A rise of several beats for days can mean fatigue, illness or poor sleep."
        case .breathing: "Breaths per minute while you sleep. It is steady for most people and shifts when you are unwell."
        case .spo2: "The share of oxygen in your blood, estimated at night. Healthy values usually sit in the mid to high 90s."
        case .skinTemp: "How your skin temperature compares with your usual while asleep. Shifts can be an early sign of illness."
        case .vo2max: "A measure of aerobic fitness. A slow upward trend is the useful signal, more than any single value."
        case .bloodPressure: "The pressure in your arteries. OpenFit shows a trend between cuff readings, not a diagnosis."
        }
    }

    // MARK: Values

    func format(_ v: Double) -> String {
        switch self {
        case .sleep:
            let m = Int((v * 60).rounded()); return "\(m / 60) h \(m % 60) min"
        case .strain, .breathing: return String(format: "%.1f", v)
        case .skinTemp: return String(format: "%+.1f", v)
        case .bloodPressure: return "\(Int(v.rounded()))/\(Int((v * 0.64).rounded()))"
        case .vo2max: return String(format: "%.0f", v)
        case .steps: return Int(v.rounded()).formatted()
        default: return "\(Int(v.rounded()))"
        }
    }

    /// Why a metric has no value, in plain words. Nil for metrics the watch can supply.
    var unavailableReason: String? {
        switch self {
        case .recovery: "Recovery appears after about a week of nights with your watch on. It compares each morning with your own baseline."
        case .strain: "Strain arrives with workout tracking, which is not set up yet."
        case .breathing: "Your watch does not hand its breathing rate to OpenFit."
        case .spo2: "Blood oxygen needs a deliberate reading on the watch, which OpenFit does not collect yet."
        case .vo2max: "Samsung does not share VO2 max with other apps, and a wrist estimate from heart rate alone is not reliable yet."
        case .bloodPressure: "Blood pressure needs calibration against a real cuff, which is not set up."
        default: nil
        }
    }

    /// Real history, oldest first, limited to the last `days` days. Empty until the watch has supplied some.
    func series(days: Int) -> [MetricPoint] {
        let all = MetricStore.shared.data.series[self] ?? []
        let from = Calendar.current.date(byAdding: .day, value: -(days - 1), to: Calendar.current.startOfDay(for: Date())) ?? .distantPast
        return all.filter { $0.date >= from }
    }

    /// The most recent real value, with its day.
    var latest: MetricPoint? { (MetricStore.shared.data.series[self] ?? []).last }

    /// Why there is nothing to show right now.
    var emptyText: String { unavailableReason ?? "No data yet. Wear your watch and sync." }

    /// "Usual range": mean ± half a standard deviation over the last 30 days. Needs at least 5 days.
    var usual: ClosedRange<Double>? {
        let v = series(days: 30).map(\.value)
        guard v.count >= 5 else { return nil }
        let mean = v.reduce(0, +) / Double(v.count)
        let sd = (v.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(v.count)).squareRoot()
        return (mean - sd * 0.5)...(mean + sd * 0.5)
    }

    /// Plain words, never good/bad colour: where the latest value sits against the usual range.
    var comparison: (symbol: String, text: String)? {
        guard let t = latest?.value, let r = usual else { return nil }
        if t > r.upperBound { return ("arrow.up.right", "Above your usual") }
        if t < r.lowerBound { return ("arrow.down.right", "Below your usual") }
        return ("equal", "Within your usual")
    }
}
