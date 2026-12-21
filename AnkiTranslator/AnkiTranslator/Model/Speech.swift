import AVFoundation
import Foundation
import Observation

/// A voice as the chooser sees it (a value, so the choice can be tested without `AVFoundation`).
struct VoiceInfo: Equatable, Sendable {
    var identifier: String
    /// BCP-47, e.g. `ru-RU`.
    var language: String
    /// Higher is better (default 1, enhanced 2, premium 3).
    var quality: Int
}

enum VoiceChooser {
    /// The best installed voice for a language code (`ru`); `nil` when there is none — the speaker button is then hidden.
    static func best(for languageCode: String, in voices: [VoiceInfo]) -> VoiceInfo? {
        let code = languageCode.lowercased()
        return voices
            .filter { $0.language.lowercased() == code || $0.language.lowercased().hasPrefix(code + "-") }
            .max { $0.quality < $1.quality }
    }
}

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
        current = ObjectIdentifier(utterance)
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        synthesizer.speak(utterance)
    }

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
        if !synthesizer.isSpeaking { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
        guard id == current else { return }
        current = nil
        onFinish?()
    }
}
