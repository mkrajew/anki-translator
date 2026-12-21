import AnkiCore
import AVFoundation
import Foundation
import Observation

/// What the controller needs from a speech engine; `SystemSpeechSynthesizer` is the real one.
@MainActor
protocol SpeechSynthesizing: AnyObject {
    /// Called when speech ends on its own or is stopped.
    var onFinish: (@MainActor () -> Void)? { get set }
    func hasVoice(for languageCode: String) -> Bool
    func speak(_ text: String, languageCode: String)
    func stop()
}

/// Which text is being spoken (`id` is chosen by the caller) so the button can show it and a second tap can stop it.
@MainActor
@Observable
final class SpeechController {
    private(set) var speakingID: String?
    @ObservationIgnored private let synthesizer: any SpeechSynthesizing

    init(synthesizer: any SpeechSynthesizing = SystemSpeechSynthesizer()) {
        self.synthesizer = synthesizer
        synthesizer.onFinish = { [weak self] in self?.speakingID = nil }
    }

    func canSpeak(languageCode: String) -> Bool { synthesizer.hasVoice(for: languageCode) }

    /// Starts speaking `text`; the same `id` again stops it; a different one replaces what is spoken.
    func toggle(_ text: String, languageCode: String, id: String) {
        if speakingID == id {
            stop()
            return
        }
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, canSpeak(languageCode: languageCode) else { return }
        synthesizer.stop()
        speakingID = id
        synthesizer.speak(text, languageCode: languageCode)
    }

    func stop() {
        speakingID = nil
        synthesizer.stop()
    }
}

/// `AVSpeechSynthesizer` with the best installed voice for the language.
@MainActor
final class SystemSpeechSynthesizer: NSObject, SpeechSynthesizing, AVSpeechSynthesizerDelegate {
    var onFinish: (@MainActor () -> Void)?
    private let synthesizer = AVSpeechSynthesizer()
    /// A stale callback from a stopped utterance must not clear the newer one.
    private var current: ObjectIdentifier?

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    private func voice(for languageCode: String) -> AVSpeechSynthesisVoice? {
        // The novelty voices (Albert, Bells, …) are not for reading words.
        let voices = AVSpeechSynthesisVoice.speechVoices().filter { !$0.identifier.hasPrefix("com.apple.speech.synthesis.voice") }.map {
            VoiceInfo(identifier: $0.identifier, language: $0.language, quality: $0.quality.rawValue)
        }
        guard let best = VoiceChooser.best(for: languageCode, in: voices) else { return nil }
        return AVSpeechSynthesisVoice(identifier: best.identifier)
    }

    /// Voices rarely change while the app runs; the answer is asked for on every redraw, so it is cached.
    private var availability: [String: Bool] = [:]

    func hasVoice(for languageCode: String) -> Bool {
        if let known = availability[languageCode] { return known }
        // Only a positive answer is kept: a voice may be downloaded while the app runs.
        let result = voice(for: languageCode) != nil
        if result { availability[languageCode] = true }
        return result
    }

    func speak(_ text: String, languageCode: String) {
        guard let voice = voice(for: languageCode) else { return }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        let id = ObjectIdentifier(utterance)
        current = id
        // The session is activated asynchronously (the synchronous call can block the main thread). The category
        // is set while the session is inactive, once.
        if !isCategorySet {
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
            isCategorySet = true
        }
        Task {
            _ = try? await AVAudioSession.sharedInstance().activate(options: [])
            // Stopped or replaced while the session was starting.
            guard current == id else { return }
            synthesizer.speak(utterance)
        }
    }

    private var isCategorySet = false

    func stop() {
        current = nil
        synthesizer.stopSpeaking(at: .immediate)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in self.finished(id) }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in self.finished(id) }
    }

    private func finished(_ id: ObjectIdentifier) {
        // A stopped utterance reports too (late): the session is released once nothing is being spoken.
        // Released unless a newer utterance has taken over (a stopped one reports late).
        if current == nil || id == current {
            Task { _ = try? await AVAudioSession.sharedInstance().deactivate(options: .notifyOthersOnDeactivation) }
        }
        guard id == current else { return }
        current = nil
        onFinish?()
    }
}
