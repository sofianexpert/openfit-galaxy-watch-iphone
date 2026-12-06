import ActivityKit
import SwiftUI
import WidgetKit

struct SleepLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SleepAttributes.self) { context in
            SleepCard(attributes: context.attributes, state: context.state)
                .padding(16)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(SleepCard.title(context.state.phase), systemImage: "moon.fill")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(.indigo)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(context.attributes.bedtime, style: .timer)
                        .font(.title3.weight(.semibold)).monospacedDigit().frame(maxWidth: 90)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(context.state.watchRecording ? "Your watch is recording" : "Waiting for your watch")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            } compactLeading: {
                Image(systemName: "moon.fill").foregroundStyle(.indigo)
            } compactTrailing: {
                Text(context.attributes.bedtime, style: .timer)
                    .font(.footnote.weight(.semibold)).monospacedDigit().frame(maxWidth: 52)
            } minimal: {
                Image(systemName: "moon.fill").foregroundStyle(.indigo)
            }
        }
    }
}
