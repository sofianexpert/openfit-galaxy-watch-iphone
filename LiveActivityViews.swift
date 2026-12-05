import SwiftUI

func zoneColor(_ zone: Int) -> Color {
    switch zone {
    case 5: .red
    case 4: .orange
    case 3: .green
    case 2: .blue
    default: .gray
    }
}

/// Lock Screen / banner layout for a workout. Plain inputs, so the widget and an in-app preview share it.
struct WorkoutCard: View {
    let attributes: WorkoutAttributes
    let state: WorkoutAttributes.ContentState

    var body: some View {
        let tint = zoneColor(state.zone)
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: attributes.symbol)
                    .font(.title3.weight(.semibold)).foregroundStyle(.white)
                    .frame(width: 40, height: 40).background(tint, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(attributes.kindName).font(.headline)
                    Text(state.segment).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 0) {
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text("\(state.heartRate)").font(.title.weight(.semibold)).monospacedDigit().foregroundStyle(tint)
                        Text("bpm").font(.caption).foregroundStyle(.secondary)
                    }
                    Text("Zone \(state.zone)").font(.caption).foregroundStyle(.secondary)
                }
            }
            HStack {
                Text(attributes.startDate, style: .timer).font(.title2.weight(.semibold)).monospacedDigit()
                Spacer()
                Text("\(state.energyKcal) kcal").font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct SleepCard: View {
    let attributes: SleepAttributes
    let state: SleepAttributes.ContentState

    static func title(_ phase: SleepAttributes.ContentState.Phase) -> String {
        switch phase {
        case .settling: "Winding down"
        case .asleep: "Sleeping"
        case .awake: "Awake"
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "moon.fill")
                .font(.title3.weight(.semibold)).foregroundStyle(.white)
                .frame(width: 40, height: 40).background(Color.indigo, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(Self.title(state.phase)).font(.headline)
                HStack(spacing: 4) {
                    Image(systemName: state.watchRecording ? "checkmark.circle.fill" : "exclamationmark.circle")
                    Text(state.watchRecording ? "Watch is recording" : "Waiting for watch")
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 0) {
                Text(attributes.bedtime, style: .timer).font(.title2.weight(.semibold)).monospacedDigit()
                Text("since bedtime").font(.caption).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
