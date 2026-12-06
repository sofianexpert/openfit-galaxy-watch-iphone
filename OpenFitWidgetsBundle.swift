import SwiftUI
import WidgetKit

@main
struct OpenFitWidgetsBundle: WidgetBundle {
    var body: some Widget {
        SummaryWidget()
        WorkoutLiveActivity()
        SleepLiveActivity()
    }
}
