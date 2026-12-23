import AnkiCore
import SwiftUI

// Shared by the test looks (`AppLook.marker`, `AppLook.deck`): environment, colours, status, small controls.

extension EnvironmentValues {
    @Entry var look: AppLook = .current
}

extension Color {
    /// A colour given as hex for light and dark mode.
    nonisolated init(light: UInt32, dark: UInt32) {
        let lightColor = UIColor(hex: light), darkColor = UIColor(hex: dark)
        self.init(uiColor: UIColor { @Sendable traits in traits.userInterfaceStyle == .dark ? darkColor : lightColor })
    }
}

private extension UIColor {
    nonisolated convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

/// Variant A: white page, blue from the app icon, lemon highlighter.
enum MarkerPalette {
    static let ground = Color(light: 0xFFFFFF, dark: 0x0F1218)
    static let surface = Color(light: 0xF1F4F9, dark: 0x1B1F28)
    static let text = Color(light: 0x10141D, dark: 0xF3F5FA)
    static let secondary = Color(light: 0x59616F, dark: 0xA6AEBD)
    static let accent = Color(light: 0x1B5DD0, dark: 0x74ABFF)
    static let button = Color(light: 0x1B5DD0, dark: 0x2B69D8)
    static let separator = Color(light: 0xDDE2EA, dark: 0x2B303B)
    static let marker = Color(light: 0xFFDD6E, dark: 0x6B5400)
    static let markedText = Color(light: 0x10141D, dark: 0xFFF1B8)
    static let success = Color(light: 0x1B7A3D, dark: 0x67D08B)
    static let warning = Color(light: 0xA84300, dark: 0xFFB35C)
}

/// Variant A 2: the colours of variant A, with blocks that stand out from the ground (more so in dark mode).
enum Marker2Palette {
    static let ground = Color(light: 0xECEFF4, dark: 0x06080C)
    static let block = Color(light: 0xFFFFFF, dark: 0x20262F)
    static let separator = Color(light: 0xDDE2EA, dark: 0x3A424F)
    /// Between rows lying directly on the ground.
    static let groundSeparator = Color(light: 0xD0D6E0, dark: 0x2B313B)
}

/// Variant C: the app icon opened up. Blue ground, white cards, the lemon deck.
enum DeckPalette {
    static let ground = Color(light: 0x1F63D2, dark: 0x0A1C3B)
    static let onGround = Color.white
    static let onGroundSecondary = Color(light: 0xE1ECFF, dark: 0xC3D2EF)
    static let card = Color(light: 0xFFFFFF, dark: 0x21396A)
    /// Cards further down the stack get darker, from `cardBelow` to `cardLowest`.
    static let cardBelow = Color(light: 0xD8E6FC, dark: 0x1B3160)
    static let cardLowest = Color(light: 0xC6DAFA, dark: 0x162A55)
    static let text = Color(light: 0x0D2450, dark: 0xFFFFFF)
    static let secondary = Color(light: 0x42577F, dark: 0xB8C8E8)
    static let accent = Color(light: 0x1F63D2, dark: 0x8FBBFF)
    static let button = Color(light: 0x1F63D2, dark: 0x2F6BD6)
    static let separator = Color(light: 0xD5E0F2, dark: 0x3A5488)
    static let lemon = Color(light: 0xFFDD6E, dark: 0xF2CB52)
    static let onLemon = Color(light: 0x2A2000, dark: 0x2A2000)
    static let success = Color(light: 0x1B7A3D, dark: 0x7BE0A0)
    static let warning = Color(light: 0xA84300, dark: 0xFFC27A)
    static let form = Color(light: 0xE4EEFC, dark: 0x10244A)
    static let formRow = Color(light: 0xFFFFFF, dark: 0x1B3160)
}

extension AppLook {
    /// Controls (tint) in sheets and forms; `nil` keeps the app's accent colour.
    var accent: Color? {
        switch self {
        case .current: nil
        case .marker, .marker2: MarkerPalette.accent
        case .deck: DeckPalette.accent
        }
    }

    /// Values of the pickers in Settings: grey as in the current look, not tinted.
    var pickerValue: Color? { self == .current ? nil : .secondary }

    var fontDesign: Font.Design? { self == .deck ? .rounded : nil }

    var formBackground: Color? {
        switch self {
        case .current: nil
        case .marker: MarkerPalette.ground
        case .marker2: Marker2Palette.ground
        case .deck: DeckPalette.form
        }
    }

    var formRow: Color? {
        switch self {
        case .current: nil
        case .marker: MarkerPalette.surface
        case .marker2: Marker2Palette.block
        case .deck: DeckPalette.formRow
        }
    }

    /// Colours of the bottom button; `nil`: the current ones.
    var actionPalette: ActionPalette? {
        switch self {
        case .current:
            nil
        case .marker, .marker2:
            ActionPalette(
                translate: .init(fill: MarkerPalette.button, text: .white),
                add: .init(fill: MarkerPalette.button, text: .white),
                beside: .init(fill: Color(light: 0xE3E8F0, dark: 0x343A47), text: MarkerPalette.text)
            )
        case .deck:
            // Lemon means the deck: only adding is lemon.
            ActionPalette(
                translate: .init(fill: Color(light: 0xFFFFFF, dark: 0x2F6BD6), text: Color(light: 0x1F63D2, dark: 0xFFFFFF)),
                add: .init(fill: DeckPalette.lemon, text: DeckPalette.onLemon),
                beside: .init(fill: Color(light: 0xFFFFFF, dark: 0x2B4377), text: Color(light: 0x1F63D2, dark: 0xFFFFFF))
            )
        }
    }
}

extension View {
    /// Tint and font of a look, for the root of a sheet (they are not inherited there).
    func lookTheme(_ look: AppLook) -> some View {
        fontDesign(look.fontDesign).tint(look.accent)
    }
}

/// `Form` with the background and row colour of the current look.
struct LookForm<Content: View>: View {
    @ViewBuilder var content: Content
    @Environment(\.look) private var look

    var body: some View {
        if let background = look.formBackground {
            Form { Group { content }.listRowBackground(look.formRow) }
                .scrollContentBackground(.hidden)
                .background(background)
        } else {
            Form { content }
        }
    }
}

/// Settings icon: a coloured square in the current look, one accent colour in the others.
struct LookIcon: View {
    let systemImage: String
    let color: Color
    @Environment(\.look) private var look

    var body: some View {
        if let accent = look.accent {
            Image(systemName: systemImage).foregroundStyle(accent)
        } else {
            SettingsIcon(systemImage: systemImage, color: color)
        }
    }
}

struct LookHeader: View {
    let title: LocalizedStringKey
    @Environment(\.look) private var look

    init(_ title: LocalizedStringKey) { self.title = title }

    var body: some View {
        switch look {
        case .current: Text(title)
        case .marker, .marker2: Text(title).font(.title3.bold()).foregroundStyle(MarkerPalette.text)
        case .deck: Text(title).font(.headline.weight(.heavy)).foregroundStyle(DeckPalette.text)
        }
    }
}

/// What a variant of the translator screen needs from `TranslatorView`, which keeps the logic.
struct TranslatorScreenContext {
    let profile: LanguageProfile?
    let profiles: [LanguageProfile]
    let selectProfile: @MainActor (UUID) -> Void
    let createProfile: @MainActor (Language) -> Void
    let pickLanguage: @MainActor () -> Void
    let translate: @MainActor () -> Void
    let add: @MainActor () -> Void
    let startNew: @MainActor () -> Void
}

/// The state of the card in the deck, as every variant words it.
struct CardStatus: Equatable {
    enum Kind { case checking, new, duplicate, unavailable, added }

    let kind: Kind
    let title: LocalizedStringKey
    var details: [String] = []

    /// `nil` without a profile: there is no deck to compare with.
    init?(_ viewModel: TranslatorViewModel) {
        guard let deck = viewModel.result?.profile?.deckName else { return nil }
        if viewModel.hasAdded {
            kind = .added
            title = "Dodano do talii **\(deck)**. Zsynchronizuj Anki na komputerze, aby zobaczyć nowe karty."
            return
        }
        switch viewModel.duplicateStatus {
        case .checking:
            kind = .checking
            title = "Sprawdzam, czy jest już w talii **\(deck)**…"
        case .new:
            kind = .new
            title = "Nowe — nie ma tego jeszcze w talii **\(deck)**."
        case .duplicate(let hits):
            kind = .duplicate
            title = "Już masz to w talii **\(deck)**"
            details = hits.prefix(3).map { $0.fields.joined(separator: " — ") }
        case .unavailable(let message):
            kind = .unavailable
            title = "Nie sprawdzono duplikatów"
            details = [message]
        }
    }

    var systemImage: String {
        switch kind {
        case .checking: "magnifyingglass"
        case .new: "checkmark.circle.fill"
        case .duplicate: "exclamationmark.triangle.fill"
        case .unavailable: "questionmark.circle.fill"
        case .added: "checkmark.circle.fill"
        }
    }
}

/// One line with an icon instead of a banner; details (the notes found) under it.
struct CardStatusLine: View {
    let status: CardStatus
    let success: Color
    let warning: Color
    let secondary: Color

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Image(systemName: status.systemImage)
                .foregroundStyle(iconColor)
                .contentTransition(.symbolEffect(.replace))
            VStack(alignment: .leading, spacing: 2) {
                Text(status.title)
                ForEach(status.details, id: \.self) { Text(verbatim: $0) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(secondary)
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }

    private var iconColor: Color {
        switch status.kind {
        case .checking: secondary
        case .new, .added: success
        case .duplicate, .unavailable: warning
        }
    }
}

/// Speaker without the grey circle; the tap area stays 44 pt. Hidden without a voice for the language.
struct PlainSpeakButton: View {
    let text: String
    let languageCode: String
    let id: String
    var isProminent = false
    @Environment(SpeechController.self) private var speech

    var body: some View {
        if speech.canSpeak(languageCode: languageCode) {
            let isSpeaking = speech.speakingID == id
            PlainIconButton(isSpeaking ? "Zatrzymaj" : "Odczytaj", systemImage: isSpeaking ? "stop.fill" : "speaker.wave.2", isProminent: isProminent) {
                speech.toggle(text, languageCode: languageCode, id: id)
            }
        }
    }
}

struct PlainIconButton: View {
    let title: LocalizedStringKey
    let systemImage: String
    var isProminent: Bool
    let action: () -> Void

    init(_ title: LocalizedStringKey, systemImage: String, isProminent: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.isProminent = isProminent
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(isProminent ? .title3.weight(.semibold) : .body)
                .contentTransition(.symbolEffect(.replace))
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}

/// Copies the text; the icon turns into a checkmark for a moment.
struct CopyButton: View {
    let text: String
    var isProminent = false
    @State private var copies = 0
    @State private var showsCheckmark = false

    var body: some View {
        PlainIconButton("Kopiuj tłumaczenie", systemImage: showsCheckmark ? "checkmark" : "doc.on.doc", isProminent: isProminent) {
            UIPasteboard.general.string = text
            copies += 1
        }
        .sensoryFeedback(.selection, trigger: copies)
        .task(id: copies) {
            guard copies > 0 else { return }
            withAnimation(.snappy) { showsCheckmark = true }
            // Copied again meanwhile: the newer task keeps the checkmark.
            guard (try? await Task.sleep(for: .seconds(1.2))) != nil else { return }
            withAnimation(.snappy) { showsCheckmark = false }
        }
    }
}

/// Large text whose size follows Dynamic Type and gets smaller for sentences (`DisplaySize`).
struct HeroFont: ViewModifier {
    let text: String
    let size: CGFloat
    let weight: Font.Weight
    /// Growth above 1.35× would leave room for a few letters only.
    @ScaledMetric(relativeTo: .largeTitle) private var scale: CGFloat = 1

    func body(content: Content) -> some View {
        content.font(Self.font(for: text, size: size, weight: weight, scale: scale))
    }

    static func font(for text: String, size: CGFloat, weight: Font.Weight, scale: CGFloat) -> Font {
        .system(size: max(size * DisplaySize.factor(for: text), 20) * min(scale, 1.35), weight: weight)
    }
}

extension View {
    func heroFont(for text: String, size: CGFloat, weight: Font.Weight) -> some View {
        modifier(HeroFont(text: text, size: size, weight: weight))
    }
}

/// Placeholder of the large input: wraps onto more lines (the system one is cut after the first).
struct InputPlaceholder: View {
    let isShown: Bool
    let color: Color
    var font = Font.title.weight(.semibold)

    var body: some View {
        if isShown {
            Text("Wpisz słowo, zwrot lub zdanie…")
                .font(font)
                .foregroundStyle(color.opacity(0.75))
                .fixedSize(horizontal: false, vertical: true)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}
