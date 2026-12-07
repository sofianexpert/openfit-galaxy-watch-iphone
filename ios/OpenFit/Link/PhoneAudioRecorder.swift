import AVFoundation
import SwiftUI
import UIKit

@MainActor @Observable
final class PhoneAudioRecorder: NSObject, AVAudioRecorderDelegate {
    static let shared = PhoneAudioRecorder()
    private(set) var isRecording = false
    private(set) var message = "Prêt à enregistrer"
    private(set) var files: [URL] = []
    private var recorder: AVAudioRecorder?
    private var starting = false

    private var directory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PhoneAudio", isDirectory: true)
    }

    func refresh() {
        files = ((try? FileManager.default.contentsOfDirectory(at: directory,
            includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "m4a" && $0 != recorder?.url }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    func command(_ command: String) async -> String {
        if command == "status" { return message }
        guard !starting else { return "Autorisation du microphone en cours sur l’iPhone" }
        if command == "stop" {
            guard let recorder else { return "Aucun enregistrement en cours" }
            recorder.stop()
            self.recorder = nil
            isRecording = false
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            message = "Audio sauvegardé dans OpenFit · Audios iPhone"
            refresh()
            return message
        }
        guard command == "start" else { return "Commande audio inconnue" }
        guard !isRecording else { return "Enregistrement déjà en cours sur l’iPhone" }
        guard UIApplication.shared.applicationState == .active else {
            return "Ouvre OpenFit sur l’iPhone pour démarrer l’audio"
        }
        starting = true
        defer { starting = false }
        let allowed = await AVAudioApplication.requestRecordPermission()
        guard allowed else { message = "Autorise le microphone dans Réglages → OpenFit"; return message }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try session.setActive(true)
            let name = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
            let url = directory.appendingPathComponent("\(name)-\(UUID().uuidString.prefix(8)).m4a")
            let audio = try AVAudioRecorder(url: url, settings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 44_100,
                AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
            ])
            audio.delegate = self
            guard audio.record() else {
                try? FileManager.default.removeItem(at: url)
                try? session.setActive(false, options: .notifyOthersOnDeactivation)
                message = "Impossible de démarrer le microphone"
                return message
            }
            recorder = audio
            isRecording = true
            message = "Microphone iPhone · enregistrement en cours"
        } catch {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            message = "Erreur audio · \(error.localizedDescription)"
        }
        return message
    }

    nonisolated func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        Task { @MainActor in
            guard self.recorder === recorder else { return }
            self.recorder = nil
            self.isRecording = false
            self.message = flag ? "Audio sauvegardé dans OpenFit" : "Enregistrement interrompu · vérifie le fichier"
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            self.refresh()
        }
    }
}

struct PhoneAudioView: View {
    @State private var audio = PhoneAudioRecorder.shared

    var body: some View {
        List {
            Text(audio.message)
            Button(audio.isRecording ? "Arrêter et sauvegarder" : "Enregistrer sur l’iPhone") {
                Task { _ = await audio.command(audio.isRecording ? "stop" : "start") }
            }
            ForEach(audio.files, id: \.self) { file in
                ShareLink(item: file) { Label(file.lastPathComponent, systemImage: "waveform") }
            }
        }
        .navigationTitle("Audios iPhone")
        .onAppear { audio.refresh() }
    }
}
