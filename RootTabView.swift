import SwiftUI
import WidgetKit

struct RootTabView: View {
    @Environment(AppModel.self) private var model
    /// Debug aid: OPENFIT_TAB=0…4 picks the starting tab (used for screenshots).
    @State private var selection = Int(ProcessInfo.processInfo.environment["OPENFIT_TAB"] ?? "") ?? 0

    var body: some View {
        if ProcessInfo.processInfo.environment["OPENFIT_ACTIVITY"] == "preview" {
            ActivityPreview()
        } else if ProcessInfo.processInfo.environment["OPENFIT_ACTIVITY"] == "widgets" {
            WidgetPreview()
        } else if let raw = ProcessInfo.processInfo.environment["OPENFIT_METRIC"], let metric = Metric(rawValue: raw) {
            NavigationStack { MetricDetailView(metric: metric) }
        } else {
            tabs
        }
    }

    private var tabs: some View {
        TabView(selection: $selection) {
            Tab("Today", systemImage: "sun.max", value: 0) { TodayView() }
            Tab("Sleep", systemImage: "moon", value: 1) { SleepView() }
            Tab("Activity", systemImage: "figure.run", value: 2) { ActivityView() }
            Tab("Heart", systemImage: "heart", value: 3) { HeartView() }
            Tab("Body", systemImage: "figure.stand", value: 4) { BodyView() }
        }
        .task {
            // Debug aid: OPENFIT_ACTIVITY=sleep|gym starts a Live Activity at launch (used for screenshots).
            switch ProcessInfo.processInfo.environment["OPENFIT_ACTIVITY"] {
            case "sleep": model.activities.startSleep(bedtime: Date().addingTimeInterval(-3 * 3600 - 22 * 60), watchRecording: true)
            case "gym": model.activities.startWorkout(kind: .gym, start: Date().addingTimeInterval(-42 * 60 - 18),
                                                       state: .init(heartRate: 138, zone: 3, segment: "Strength", energyKcal: 204))
            default: break
            }
        }
    }
}

/// Shared screen scaffold: canvas background, scrolling column, large title.
struct Screen<Content: View>: View {
    let title: String
    var subtitle: String? = nil
    var showsSettings = false
    @ViewBuilder var content: Content
    /// Debug aid: OPENFIT_SETTINGS=1 opens Settings at launch (used for screenshots).
    @State private var settingsOpen = ProcessInfo.processInfo.environment["OPENFIT_SETTINGS"] == "1"

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let subtitle {
                        Text(subtitle).font(.subheadline).foregroundStyle(.secondary).padding(.horizontal, 4)
                    }
                    content
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .background(Color.canvas)
            .navigationTitle(title)
            .navigationDestination(for: Metric.self) { MetricDetailView(metric: $0) }
            .toolbar {
                if showsSettings {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { settingsOpen = true } label: { Image(systemName: "gearshape") }
                            .accessibilityLabel("Settings")
                    }
                }
            }
            .sheet(isPresented: $settingsOpen) { SettingsView() }
        }
    }
}


/// Debug aid (OPENFIT_ACTIVITY=preview): renders the exact Lock Screen cards on a lock-screen-like backdrop.
private struct ActivityPreview: View {
    var body: some View {
        VStack(spacing: 16) {
            Text("Live Activity cards").font(.footnote).foregroundStyle(.secondary)
            WorkoutCard(
                attributes: .init(kindName: "Gym", symbol: "dumbbell.fill", startDate: Date().addingTimeInterval(-42 * 60 - 18)),
                state: .init(heartRate: 138, zone: 3, segment: "Strength", energyKcal: 204))
                .padding(16).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            WorkoutCard(
                attributes: .init(kindName: "Run", symbol: "figure.run", startDate: Date().addingTimeInterval(-18 * 60)),
                state: .init(heartRate: 172, zone: 5, segment: "Outdoor", energyKcal: 188))
                .padding(16).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            SleepCard(
                attributes: .init(bedtime: Date().addingTimeInterval(-3 * 3600 - 22 * 60)),
                state: .init(phase: .asleep, heartRate: 54, watchRecording: true))
                .padding(16).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            SleepCard(
                attributes: .init(bedtime: Date().addingTimeInterval(-60)),
                state: .init(phase: .settling, heartRate: nil, watchRecording: false))
                .padding(16).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LinearGradient(colors: [Color(white: 0.15), .black], startPoint: .top, endPoint: .bottom))
    }
}


/// Debug aid (OPENFIT_ACTIVITY=widgets): the widget layouts as they will appear.
struct WidgetPreview: View {
    let snap = DailySnapshot.empty
    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                HStack(spacing: 16) {
                    SummaryView(snapshot: snap, family: .systemSmall).frame(width: 158, height: 158)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                    VStack(spacing: 12) {
                        SummaryView(snapshot: snap, family: .accessoryCircular).frame(width: 72, height: 72)
                        SummaryView(snapshot: snap, family: .accessoryRectangular).frame(width: 150, height: 64)
                        SummaryView(snapshot: snap, family: .accessoryInline)
                    }
                }
                SummaryView(snapshot: snap, family: .systemMedium).padding(16).frame(height: 158)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            }
            .padding(16)
        }
        .background(LinearGradient(colors: [Color(white: 0.15), .black], startPoint: .top, endPoint: .bottom))
    }
}
