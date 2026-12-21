import Foundation

/// A speech voice as the chooser sees it (a plain value, so the choice is testable without `AVFoundation`).
public struct VoiceInfo: Equatable, Sendable {
    public var identifier: String
    /// BCP-47, e.g. `ru-RU`.
    public var language: String
    /// Higher is better (default 1, enhanced 2, premium 3).
    public var quality: Int

    public init(identifier: String, language: String, quality: Int) {
        self.identifier = identifier
        self.language = language
        self.quality = quality
    }
}

public enum VoiceChooser {
    /// The best installed voice for a language code (`ru`); `nil` when there is none — the speaker button is then hidden.
    public static func best(for languageCode: String, in voices: [VoiceInfo]) -> VoiceInfo? {
        let code = languageCode.lowercased()
        return voices
            .filter { $0.language.lowercased() == code || $0.language.lowercased().hasPrefix(code + "-") }
            .max { $0.quality < $1.quality }
    }
}
