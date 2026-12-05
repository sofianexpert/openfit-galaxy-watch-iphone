import ActivityKit
import SwiftUI
import WidgetKit

struct WorkoutLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutAttributes.self) { context in
            WorkoutCard(attributes: context.attributes, state: context.state)
                .padding(16)
        } dynamicIsland: { context in
            let tint = zoneColor(context.state.zone)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(context.attributes.kindName, systemImage: context.attributes.symbol)
                        .font(.subheadline.weight(.semibold)).foregroundStyle(tint)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text("\(context.state.heartRate)").font(.title2.weight(.semibold)).monospacedDigit()
                        Text("bpm").font(.caption).foregroundStyle(.secondary)
                    }
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.attributes.startDate, style: .timer)
                        .font(.title3.weight(.semibold)).monospacedDigit().frame(maxWidth: 120)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        Text("\(context.state.segment) · Zone \(context.state.zone)").font(.footnote).foregroundStyle(.secondary)
                        Spacer()
                        Text("\(context.state.energyKcal) kcal").font(.footnote).foregroundStyle(.secondary)
                    }
                }
            } compactLeading: {
                Image(systemName: context.attributes.symbol).foregroundStyle(tint)
            } compactTrailing: {
                Text("\(context.state.heartRate)").font(.footnote.weight(.semibold)).monospacedDigit().foregroundStyle(tint)
            } minimal: {
                Image(systemName: "heart.fill").foregroundStyle(tint)
            }
        }
    }
}
