import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    /// Debug aid: OPENFIT_PROFILE=1 opens Body Profile at launch (used for screenshots).
    @State private var showProfile = ProcessInfo.processInfo.environment["OPENFIT_PROFILE"] == "1"

    private var watchValue: String {
        switch model.source {
        case .none: "Not connected"
        case .watch(let name): name
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    SectionTitle("Watch")
                    GroupedBlock {
                        MetricRow(symbol: "watch.analog", tint: .gray, title: "Galaxy Watch", value: watchValue)
                    }
                    if model.source == .none {
                        Label("No watch data yet. Open Test watch link to sync.", systemImage: "info.circle")
                            .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 8)
                    }

                    GroupedBlock {
                        NavigationLink {
                            LinkTestView()
                        } label: {
                            MetricRow(symbol: "dot.radiowaves.left.and.right", tint: .teal, title: "Test watch link", value: "")
                        }
                        .buttonStyle(.plain)
                    }

                    GroupedBlock {
                        NavigationLink {
                            PhoneAudioView()
                        } label: {
                            MetricRow(symbol: "mic.fill", tint: .red, title: "Audios iPhone", value: "")
                        }
                        .buttonStyle(.plain)
                    }

                    SectionTitle("Morning summary")
                    GroupedBlock {
                        HStack {
                            Text("Morning summary").font(.body)
                            Spacer()
                            Toggle("Morning summary", isOn: Binding(
                                get: { model.notifications.morningEnabled },
                                set: { on in Task { await model.notifications.apply(enabled: on, time: model.notifications.morningTime) } }))
                                .labelsHidden()
                        }
                        .padding(.horizontal, 16).frame(minHeight: 52)
                        if model.notifications.morningEnabled {
                            HStack {
                                Text("Time").font(.body)
                                Spacer()
                                DatePicker("Time", selection: Binding(
                                    get: { model.notifications.morningTime },
                                    set: { t in Task { await model.notifications.apply(enabled: true, time: t) } }),
                                    displayedComponents: .hourAndMinute).labelsHidden()
                            }
                            .padding(.horizontal, 16).frame(minHeight: 52)
                        }
                    }
                    if model.notifications.access == .denied {
                        Label("Notifications are off for OpenFit. Turn them on in the iPhone Settings app.", systemImage: "exclamationmark.triangle.fill")
                            .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 8)
                    }
                    FootNote("A short note each morning with your recovery, sleep and HRV. It never includes anything you haven't already seen in the app.")

                    SectionTitle("Body")
                    GroupedBlock {
                        NavigationLink {
                            BodyProfileView()
                        } label: {
                            MetricRow(symbol: "person.fill", tint: .blue, title: "Body profile",
                                      value: model.profile.isComplete ? "Complete" : "Add details")
                        }
                        .buttonStyle(.plain)
                    }
                    FootNote("Height, weight, age and sex are needed for body composition from your watch.")

                    SectionTitle("Apple Health")
                    GroupedBlock {
                        MetricRow(symbol: "heart.text.square.fill", tint: .pink, title: "Apple Health", value: healthText)
                    }
                    healthMessage
                    if canRequest {
                        Button { Task { await model.health.requestAccess() } } label: {
                            Text("Connect Apple Health").font(.body.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 50)
                        }
                        .buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
                        .tint(.primary).foregroundStyle(Color.canvas)
                        .padding(.top, 4)
                    }
                    if let note = model.health.note {
                        Label(note, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 8)
                    }
                    FootNote("OpenFit writes sleep, heart rate, resting heart rate, HRV (SDNN), workouts, VO2 max and blood pressure. ECG recordings stay in OpenFit, because Apple Health does not accept them from other apps.")

                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .background(Color.canvas)
            .navigationTitle("Settings")
            .navigationDestination(isPresented: $showProfile) { BodyProfileView() }
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
        }
    }

    private var canRequest: Bool {
        switch model.health.status {
        case .notRequested, .failed: true
        default: false
        }
    }

    private var healthText: String {
        switch model.health.status {
        case .unavailable: "Unavailable"
        case .notRequested: "Not connected"
        case .requesting: "Connecting…"
        case .ready: "Connected"
        case .denied: "Access off"
        case .failed: "Needs attention"
        }
    }

    @ViewBuilder private var healthMessage: some View {
        switch model.health.status {
        case .ready:
            Label("Connected. You choose what is shared in the Health app.", systemImage: "checkmark.circle.fill")
                .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 8)
        case .failed(let message):
            Label("Could not connect: \(message)", systemImage: "exclamationmark.triangle.fill")
                .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 8)
        case .denied:
            Label("Access is off. Turn it on in the Health app under Sharing, then come back.", systemImage: "exclamationmark.triangle.fill")
                .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 8)
        case .unavailable:
            Label("Apple Health is not available on this device.", systemImage: "exclamationmark.triangle.fill")
                .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 8)
        default:
            EmptyView()
        }
    }

}
