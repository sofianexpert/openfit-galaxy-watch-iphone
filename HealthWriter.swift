import HealthKit

/// Writes OpenFit's data into Apple Health.
///
/// Re-saving is safe: every sample carries a sync identifier and an always-increasing sync version
/// (HealthKit only replaces an existing sample when the version is higher), and a night of sleep is
/// replaced as a whole, so corrected data never leaves duplicate or overlapping stages behind.
@MainActor
@Observable
final class HealthWriter {
    enum Status: Equatable {
        case unavailable
        case notRequested
        case requesting
        case ready
        case denied
        case failed(String)
    }

    private(set) var status: Status = .notRequested
    /// Last problem worth showing to the person, already in plain words.
    private(set) var note: String?
    private let store = HKHealthStore()
    private static let nightKey = "OpenFitNight"

    init() { refreshStatus() }

    /// Everything OpenFit writes today. ECG is deliberately absent: Apple Health does not accept
    /// electrocardiograms from other apps. Add a type here only together with the code that writes it.
    static var writeTypes: Set<HKSampleType> {
        var types: Set<HKSampleType> = [HKObjectType.workoutType(), HKCategoryType(.sleepAnalysis)]
        let quantities: [HKQuantityTypeIdentifier] = [
            .heartRate, .restingHeartRate, .heartRateVariabilitySDNN, .vo2Max, .activeEnergyBurned,
            .bloodPressureSystolic, .bloodPressureDiastolic,
        ]
        for id in quantities { types.insert(HKQuantityType(id)) }
        return types
    }

    /// Write permission can be inspected (read permission cannot), so derive the status from it.
    func refreshStatus() {
        guard HKHealthStore.isHealthDataAvailable() else { status = .unavailable; return }
        let states = Self.writeTypes.map { store.authorizationStatus(for: $0) }
        if states.contains(.sharingAuthorized) {
            status = .ready
        } else if states.allSatisfy({ $0 == .sharingDenied }) {
            status = .denied
        } else {
            status = .notRequested
        }
    }

    func requestAccess() async {
        guard status != .unavailable else { return }
        status = .requesting
        do {
            try await store.requestAuthorization(toShare: Self.writeTypes, read: [])
            refreshStatus()
        } catch {
            status = .failed(error.localizedDescription)
        }
    }

    func report(_ error: Error) {
        if let hk = error as? HKError, hk.code == .errorAuthorizationDenied {
            note = "Apple Health access is off for OpenFit. Turn it on in the Health app under Sharing."
            refreshStatus()
        } else {
            note = "Could not save to Apple Health: \(error.localizedDescription)"
        }
    }

    func clearNote() { note = nil }

    // MARK: Metadata

    /// Version must only ever go up, or HealthKit ignores the re-save.
    private func sync(_ id: String) -> [String: Any] {
        [HKMetadataKeySyncIdentifier: id, HKMetadataKeySyncVersion: Int(Date().timeIntervalSince1970) as NSNumber]
    }

    // MARK: Profile (read once, on request)

    struct ImportedProfile {
        var heightCm: Double?
        var weightKg: Double?
        var birthDate: Date?
        var sex: Sex?
    }

    func readProfile() async throws -> ImportedProfile {
        let read: Set<HKObjectType> = [
            HKQuantityType(.height), HKQuantityType(.bodyMass),
            HKCharacteristicType(.dateOfBirth), HKCharacteristicType(.biologicalSex),
        ]
        try await store.requestAuthorization(toShare: [], read: read)
        var result = ImportedProfile()
        if let comps = try? store.dateOfBirthComponents() {
            // HealthKit hands back Gregorian components; do not reinterpret them in the user's calendar.
            result.birthDate = Calendar(identifier: .gregorian).date(from: comps)
        }
        if let sex = try? store.biologicalSex().biologicalSex {
            switch sex {
            case .female: result.sex = .female
            case .male: result.sex = .male
            default: break
            }
        }
        result.heightCm = try await latest(.height, unit: .meterUnit(with: .centi))
        result.weightKg = try await latest(.bodyMass, unit: .gramUnit(with: .kilo))
        return result
    }

    private func latest(_ id: HKQuantityTypeIdentifier, unit: HKUnit) async throws -> Double? {
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(id))],
            sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)], limit: 1)
        let samples = try await descriptor.result(for: store)
        return samples.first?.quantity.doubleValue(for: unit)
    }

    // MARK: Sleep

    /// Replaces everything this app previously wrote for `night` (for example "2026-11-06"), then saves the new stages.
    func saveSleep(_ segments: [SleepSegment], bedtime: Date, night: String) async throws {
        let type = HKCategoryType(.sleepAnalysis)
        let mine = HKQuery.predicateForObjects(withMetadataKey: Self.nightKey, allowedValues: [night])
        _ = try await store.deleteObjects(of: type, predicate: mine)

        let samples = segments.compactMap { seg -> HKCategorySample? in
            guard seg.end > seg.start else { return nil }   // HKCategorySample raises an exception otherwise
            let value: HKCategoryValueSleepAnalysis
            switch seg.stage {
            case .awake: value = .awake
            case .rem: value = .asleepREM
            case .light: value = .asleepCore
            case .deep: value = .asleepDeep
            }
            var metadata = sync("\(night)-\(seg.stage.rawValue)-\(seg.start)")
            metadata[Self.nightKey] = night
            return HKCategorySample(
                type: type, value: value.rawValue,
                start: bedtime.addingTimeInterval(Double(seg.start) * 60),
                end: bedtime.addingTimeInterval(Double(seg.end) * 60),
                metadata: metadata)
        }
        guard !samples.isEmpty else { return }
        try await store.save(samples)
    }

    // MARK: Heart rate from the watch

    private(set) var lastWritten: Date?
    private(set) var lastWrittenCount = 0
    private static let throughKey = "healthHRThrough"

    /// Saves heart-rate readings newer than the last ones already saved. Each carries a sync identifier too,
    /// so a repeat can never create a duplicate.
    func saveWatchHeartRates(_ points: [(date: Date, bpm: Double)]) async throws {
        let through = UserDefaults.standard.double(forKey: Self.throughKey)
        let fresh = points.filter { $0.date.timeIntervalSince1970 > through }
        guard !fresh.isEmpty else { return }
        let unit = HKUnit.count().unitDivided(by: .minute())
        let samples = fresh.map {
            HKQuantitySample(type: HKQuantityType(.heartRate), quantity: HKQuantity(unit: unit, doubleValue: $0.bpm),
                             start: $0.date, end: $0.date, metadata: sync("watch-hr-\(Int($0.date.timeIntervalSince1970))"))
        }
        try await store.save(samples)
        UserDefaults.standard.set(fresh.map { $0.date.timeIntervalSince1970 }.max() ?? through, forKey: Self.throughKey)
        lastWritten = Date(); lastWrittenCount += fresh.count
    }

    // MARK: Single readings

    func saveHRV(sdnnMs: Double, at date: Date, id: String) async throws {
        let sample = HKQuantitySample(
            type: HKQuantityType(.heartRateVariabilitySDNN),
            quantity: HKQuantity(unit: .secondUnit(with: .milli), doubleValue: sdnnMs),
            start: date, end: date, metadata: sync(id))
        try await store.save(sample)
    }

    func saveRestingHeartRate(bpm: Double, at date: Date, id: String) async throws {
        let sample = HKQuantitySample(
            type: HKQuantityType(.restingHeartRate),
            quantity: HKQuantity(unit: HKUnit.count().unitDivided(by: .minute()), doubleValue: bpm),
            start: date, end: date, metadata: sync(id))
        try await store.save(sample)
    }

    func saveVO2Max(mlPerKgMin: Double, at date: Date, id: String) async throws {
        let unit = HKUnit.literUnit(with: .milli)
            .unitDivided(by: HKUnit.gramUnit(with: .kilo).unitMultiplied(by: .minute()))
        var metadata = sync(id)
        metadata["OpenFitEstimated"] = true
        let sample = HKQuantitySample(
            type: HKQuantityType(.vo2Max), quantity: HKQuantity(unit: unit, doubleValue: mlPerKgMin),
            start: date, end: date, metadata: metadata)
        try await store.save(sample)
    }

    /// Call only for readings that came from a calibrated estimate. It is a trend, not a clinical measurement.
    func saveBloodPressure(systolic: Double, diastolic: Double, at date: Date, id: String) async throws {
        let mmHg = HKUnit.millimeterOfMercury()
        var estimated = sync("\(id)-sys"); estimated["OpenFitEstimated"] = true
        var estimatedDia = sync("\(id)-dia"); estimatedDia["OpenFitEstimated"] = true
        let sys = HKQuantitySample(
            type: HKQuantityType(.bloodPressureSystolic),
            quantity: HKQuantity(unit: mmHg, doubleValue: systolic), start: date, end: date, metadata: estimated)
        let dia = HKQuantitySample(
            type: HKQuantityType(.bloodPressureDiastolic),
            quantity: HKQuantity(unit: mmHg, doubleValue: diastolic), start: date, end: date, metadata: estimatedDia)
        let correlation = HKCorrelation(
            type: HKCorrelationType(.bloodPressure), start: date, end: date,
            objects: [sys, dia], metadata: sync(id))
        try await store.save(correlation)
    }

    // MARK: Workouts

    func saveWorkout(
        _ kind: WorkoutKind, start: Date, end: Date, energyKcal: Double?,
        heartRates: [(date: Date, bpm: Double)], id: String
    ) async throws {
        guard end > start else { return }
        let config = HKWorkoutConfiguration()
        config.activityType = kind.healthKitType
        let builder = HKWorkoutBuilder(healthStore: store, configuration: config, device: nil)
        do {
            try await builder.beginCollection(at: start)
            let bpmUnit = HKUnit.count().unitDivided(by: .minute())
            var samples: [HKSample] = heartRates.map {
                HKQuantitySample(
                    type: HKQuantityType(.heartRate), quantity: HKQuantity(unit: bpmUnit, doubleValue: $0.bpm),
                    start: $0.date, end: $0.date, metadata: sync("\(id)-hr-\(Int($0.date.timeIntervalSince1970))"))
            }
            if let energyKcal {
                samples.append(HKQuantitySample(
                    type: HKQuantityType(.activeEnergyBurned),
                    quantity: HKQuantity(unit: .kilocalorie(), doubleValue: energyKcal),
                    start: start, end: end, metadata: sync("\(id)-kcal")))
            }
            if !samples.isEmpty { try await builder.addSamples(samples) }
            try await builder.addMetadata(sync(id))
            try await builder.endCollection(at: end)
            _ = try await builder.finishWorkout()
        } catch {
            builder.discardWorkout()
            throw error
        }
    }
}

extension WorkoutKind {
    var healthKitType: HKWorkoutActivityType {
        switch self {
        case .run: .running
        case .gym: .traditionalStrengthTraining
        case .walk: .walking
        case .cycling: .cycling
        }
    }
}
