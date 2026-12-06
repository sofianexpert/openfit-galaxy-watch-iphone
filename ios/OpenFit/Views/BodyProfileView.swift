import SwiftUI

struct BodyProfileView: View {
    @Environment(AppModel.self) private var model
    @State private var message: String?
    @State private var birthDate = Calendar.current.date(from: DateComponents(year: 2000, month: 1, day: 1)) ?? Date()

    var body: some View {
        @Bindable var model = model
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                GroupedBlock {
                    row("Height") {
                        TextField("Add", value: $model.profile.heightCm, format: .number.precision(.fractionLength(0...1)))
                            .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                        Text("cm").foregroundStyle(.secondary)
                    }
                    row("Weight") {
                        TextField("Add", value: $model.profile.weightKg, format: .number.precision(.fractionLength(0...1)))
                            .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                        Text("kg").foregroundStyle(.secondary)
                    }
                    row("Date of birth") {
                        if model.profile.birthDate == nil {
                            Button("Add") { model.profile.birthDate = birthDate }
                        } else {
                            DatePicker("Date of birth", selection: $birthDate, in: ...Date(), displayedComponents: .date)
                                .labelsHidden()
                                .onChange(of: birthDate) { _, new in model.profile.birthDate = new }
                            Button { model.profile.birthDate = nil } label: { Image(systemName: "xmark.circle.fill") }
                                .foregroundStyle(.secondary)
                                .accessibilityLabel("Clear date of birth")
                        }
                    }
                    row("Sex") {
                        Picker("Sex", selection: $model.profile.sex) {
                            Text("Not set").tag(Sex?.none)
                            ForEach(Sex.allCases) { Text($0.label).tag(Sex?.some($0)) }
                        }
                        .pickerStyle(.menu).labelsHidden()
                    }
                }
                FootNote("Used only for body composition estimates. Stored on this iPhone, included in its backups, and shared only with your watch. Sex here means the value the body-composition formulas use.")

                Button("Fill from Apple Health") { Task { await importFromHealth() } }
                    .frame(minHeight: 44)
                if let message {
                    Label(message, systemImage: "info.circle")
                        .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 8)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .background(Color.canvas)
        .navigationTitle("Body Profile")
        .navigationBarTitleDisplayMode(.large)
        .onAppear { if let d = model.profile.birthDate { birthDate = d } }
    }

    private func row<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 8) {
            Text(title).font(.body)
            Spacer(minLength: 8)
            content()
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
        .accessibilityElement(children: .contain)
    }

    private func importFromHealth() async {
        do {
            let p = try await model.health.readProfile()
            var found = 0
            if let v = p.heightCm { model.profile.heightCm = v.rounded(); found += 1 }
            if let v = p.weightKg { model.profile.weightKg = (v * 10).rounded() / 10; found += 1 }
            if let v = p.birthDate { model.profile.birthDate = v; birthDate = v; found += 1 }
            if let v = p.sex { model.profile.sex = v; found += 1 }
            message = found == 0 ? "Apple Health has none of these yet, or access was not allowed. Enter them above."
                                 : "Filled \(found) of 4 from Apple Health. Check them before you rely on them."
        } catch {
            message = "Could not read Apple Health: \(error.localizedDescription)"
        }
    }
}
