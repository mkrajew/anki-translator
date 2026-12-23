import AnkiCore
import SwiftUI

/// How a model is presented in Settings. Costs and times are estimates for the lowest reasoning the model accepts
/// (measured 2026-12-20, OpenAI prices checked 2026-12-23; `docs/PROJECT.md` D11).
private struct ModelInfo {
    /// The full name with the version, as OpenAI writes it.
    let name: String
    let summary: LocalizedStringKey
    let time: LocalizedStringKey
    /// For 100 translations.
    let cost: LocalizedStringKey

    init?(id: String) {
        switch id {
        case "gpt-6-luna":
            (name, summary, time) = ("GPT-6 Luna", "Szybki, na co dzień", "ok. 0,5 s")
            cost = "ok. 10 gr"
        case "gpt-6.1-terra":
            (name, summary, time) = ("GPT-6.1 Terra", "Więcej wariantów i przykładów", "ok. 1,5 s")
            cost = "ok. 1 zł"
        case "gpt-6.2-sol":
            (name, summary, time) = ("GPT-6.2 Sol", "Mocniejszy, ale wolniejszy", "ok. 5 s")
            cost = "ok. 2 zł"
        case "gpt-6.3-astra":
            (name, summary, time) = ("GPT-6.3 Astra", "Najmocniejszy model OpenAI", "ok. 8 s")
            cost = "ok. 8 zł"
        default:
            return nil
        }
    }
}

private func effortTitle(_ effort: String) -> Text {
    switch effort {
    case "none": Text("Wyłączone")
    case "low": Text("Niskie")
    case "medium": Text("Średnie")
    case "high": Text("Wysokie")
    case "xhigh": Text("Bardzo wysokie")
    case "max": Text("Maksymalne")
    default: Text(verbatim: effort)
    }
}

/// The value of the "Model" row in Settings: the name, and the reasoning when it is above the model's lowest.
struct ModelSummary: View {
    let settings: AppSettings

    var body: some View {
        let name = ModelInfo(id: settings.model)?.name ?? settings.model
        let effort = OpenAIModels.effort(preferred: settings.reasoningEffort, for: settings.model)
        if let effort, effort != OpenAIModels.option(for: settings.model)?.efforts.first {
            Text("\(name) · \(effortTitle(effort))")
        } else {
            Text(verbatim: name)
        }
    }
}

/// Choice of the OpenAI model and its reasoning effort.
struct ModelSettingsView: View {
    @Bindable var settings: AppSettings
    @Environment(\.look) private var look

    /// The known models, plus a model typed by hand in an older version so it is not silently replaced.
    /// Kept while the screen is open, so that model can be chosen again.
    @State private var modelIDs: [String]

    init(settings: AppSettings) {
        self.settings = settings
        let known = OpenAIModels.all.map(\.id)
        _modelIDs = State(initialValue: known.contains(settings.model) ? known : known + [settings.model])
    }

    /// Shows the effort the model will actually get (Sol and Astra have no "none"); the stored preference is kept,
    /// so going back to a model that accepts "none" restores it.
    private func effortSelection(for option: OpenAIModelOption) -> Binding<String> {
        Binding(
            get: { OpenAIModels.effort(preferred: settings.reasoningEffort, for: option.id) ?? settings.reasoningEffort },
            set: { settings.reasoningEffort = $0 }
        )
    }

    var body: some View {
        LookForm {
            Section {
                ForEach(modelIDs, id: \.self) { id in
                    ModelRow(id: id, isSelected: settings.model == id) { settings.model = id }
                }
            } header: {
                HStack(alignment: .lastTextBaseline) {
                    LookHeader("Model")
                    Spacer()
                    // Legend of the right column, in the order and styles of the rows.
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("Koszt 100 tłumaczeń")
                            .foregroundStyle(look == .modern ? ModernPalette.text : .primary)
                        Text("Czas jednego tłumaczenia")
                    }
                    .font(.footnote)
                }
            }
            if let option = OpenAIModels.option(for: settings.model) {
                Section {
                    Picker(selection: effortSelection(for: option)) {
                        ForEach(option.efforts, id: \.self) { effortTitle($0).tag($0) }
                    } label: {
                        Text("Poziom")
                    }
                    .tint(look.pickerValue)
                } header: {
                    LookHeader("Rozumowanie")
                } footer: {
                    if option.supportsNoReasoning {
                        Text("Model zastanawia się przed odpowiedzią. Cena i czas tego modelu powyżej są dla poziomu „Wyłączone”, który wystarcza do tłumaczeń. Każdy wyższy jest wolniejszy i droższy.")
                    } else {
                        Text("Model zastanawia się przed odpowiedzią. Cena i czas tego modelu powyżej są dla poziomu „Niskie”, który wystarcza do tłumaczeń. Każdy wyższy jest wolniejszy i droższy.")
                    }
                }
            }
        }
        .navigationTitle(Text(verbatim: ModelInfo(id: settings.model)?.name ?? settings.model))
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: settings.model)
    }
}

private struct ModelRow: View {
    let id: String
    let isSelected: Bool
    let select: () -> Void
    @Environment(\.look) private var look

    var body: some View {
        let info = ModelInfo(id: id)
        Button(action: select) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: info?.name ?? id)
                        .fontWeight(.medium)
                    if let info {
                        Text(info.summary)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                if let info {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(info.cost)
                            .font(.subheadline)
                        Text(info.time)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .monospacedDigit()
                }
                // Always laid out, so the columns do not move with the choice.
                Image(systemName: "checkmark")
                    .fontWeight(.semibold)
                    .foregroundStyle(look.accent ?? .accentColor)
                    .opacity(isSelected ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}
