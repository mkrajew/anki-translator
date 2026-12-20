import Foundation

/// Models offered in the settings and the reasoning efforts each accepts
/// (OpenAI models page, checked 2026-12-20: the Sol and Astra tiers have no `none`).
public struct OpenAIModelOption: Sendable, Equatable, Identifiable {
    public var id: String
    /// Reasoning efforts the model accepts, in ascending order.
    public var efforts: [String]

    public var supportsNoReasoning: Bool { efforts.contains(OpenAIModels.noReasoning) }
}

public enum OpenAIModels {
    public static let noReasoning = "none"
    public static let allEfforts = ["none", "low", "medium", "high", "xhigh", "max"]

    /// Cheapest and fastest first. Luna and Terra accept `none`; Sol and Astra need at least `low`.
    public static let all: [OpenAIModelOption] = [
        OpenAIModelOption(id: "gpt-6-luna", efforts: allEfforts),
        OpenAIModelOption(id: "gpt-6.1-terra", efforts: allEfforts),
        OpenAIModelOption(id: "gpt-6.2-sol", efforts: Array(allEfforts.dropFirst())),
        OpenAIModelOption(id: "gpt-6.3-astra", efforts: Array(allEfforts.dropFirst())),
    ]

    public static func option(for model: String) -> OpenAIModelOption? {
        all.first { $0.id == model }
    }

    /// The effort to send: the preferred one when the model accepts it, otherwise the lowest accepted
    /// (`none` where possible). A model outside the list (typed by hand in an older version): nothing is sent.
    public static func effort(preferred: String, for model: String) -> String? {
        guard let option = option(for: model) else { return nil }
        return option.efforts.contains(preferred) ? preferred : option.efforts.first
    }
}
