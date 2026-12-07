import AVFoundation
import EventKit
import MessageUI
import Photos
import UIKit

final class WatchActions: NSObject, MFMessageComposeViewControllerDelegate, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    private let store = EKEventStore()
    private weak var camera: UIImagePickerController?

    @MainActor func perform(_ code: UInt8, _ value: String) async -> String {
        do {
            switch code {
            case 0x65: return await PhoneAudioRecorder.shared.command(value)
            case 0x60: return try await weather(value)
            case 0x61:
                guard try await store.requestFullAccessToEvents() else { return "Accès au calendrier refusé" }
                let now = Date()
                let end = Calendar.current.date(byAdding: .day, value: 7, to: now)!
                let events = store.events(matching: store.predicateForEvents(withStart: now, end: end, calendars: nil)).sorted { $0.startDate < $1.startDate }
                return events.isEmpty ? "Aucun rendez-vous sur 7 jours" : events.prefix(4).map { $0.startDate.formatted(date: .abbreviated, time: .shortened) + " " + ($0.title ?? "Événement") }.joined(separator: "\n")
            case 0x62:
                guard try await store.requestFullAccessToReminders() else { return "Accès aux rappels refusé" }
                let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil)
                let reminders: [EKReminder]? = await withCheckedContinuation { continuation in
                    store.fetchReminders(matching: predicate) { continuation.resume(returning: $0) }
                }
                guard let reminders else { return "Lecture des rappels impossible" }
                return reminders.isEmpty ? "Aucun rappel en cours" : reminders.prefix(5).map { $0.title ?? "Rappel" }.joined(separator: "\n")
            default:
                guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: { $0.activationState == .foregroundActive }),
                      var host = scene.keyWindow?.rootViewController else { return "Ouvre OpenFit sur l’iPhone" }
                while let next = host.presentedViewController { host = next }
                if code == 0x63 {
                    guard MFMessageComposeViewController.canSendText(), !(host is MFMessageComposeViewController), camera == nil else { return "Messagerie indisponible ou déjà ouverte" }
                    let composer = MFMessageComposeViewController()
                    composer.body = value
                    composer.messageComposeDelegate = self
                    host.present(composer, animated: true)
                    return "Choisis le destinataire et envoie sur l’iPhone"
                }
                if let camera { camera.takePicture(); return "Déclenchement demandé" }
                guard UIImagePickerController.isSourceTypeAvailable(.camera), !(host is MFMessageComposeViewController) else { return "Caméra indisponible" }
                guard await AVCaptureDevice.requestAccess(for: .video), await PHPhotoLibrary.requestAuthorization(for: .addOnly) == .authorized else { return "Autorise la caméra et l’ajout aux photos" }
                let picker = UIImagePickerController()
                picker.sourceType = .camera
                picker.delegate = self
                camera = picker
                host.present(picker, animated: true)
                return "Cadre sur l’iPhone puis retouche Caméra"
            }
        } catch { return error.localizedDescription }
    }

    private func weather(_ city: String) async throws -> String {
        struct Cities: Decodable {
            struct Place: Decodable { let name: String; let latitude, longitude: Double }
            let results: [Place]?
        }
        struct Forecast: Decodable {
            struct Current: Decodable { let temperature_2m, wind_speed_10m: Double }
            let current: Current
        }
        var query = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        query.queryItems = [URLQueryItem(name: "name", value: city), URLQueryItem(name: "count", value: "1")]
        let (places, _) = try await URLSession.shared.data(from: query.url!)
        guard let place = try JSONDecoder().decode(Cities.self, from: places).results?.first else { return "Ville introuvable" }
        let url = URL(string: "https://api.open-meteo.com/v1/forecast?latitude=\(place.latitude)&longitude=\(place.longitude)&current=temperature_2m,wind_speed_10m")!
        let (data, _) = try await URLSession.shared.data(from: url)
        let now = try JSONDecoder().decode(Forecast.self, from: data).current
        return "\(place.name) · \(now.temperature_2m) °C\nVent \(now.wind_speed_10m) km/h · Open-Meteo"
    }

    func messageComposeViewController(_ controller: MFMessageComposeViewController, didFinishWith result: MessageComposeResult) { controller.dismiss(animated: true) }
    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { camera = nil; picker.dismiss(animated: true) }
    func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
        camera = nil
        picker.dismiss(animated: true)
        guard let photo = info[.originalImage] as? UIImage else { return }
        PHPhotoLibrary.shared().performChanges({ PHAssetChangeRequest.creationRequestForAsset(from: photo) }, completionHandler: nil)
    }
}
