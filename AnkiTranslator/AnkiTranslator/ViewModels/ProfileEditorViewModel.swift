import AnkiCore
import Foundation
import Observation

/// Create/edit a profile: lists from AnkiWeb, field mapping with an automatic suggestion.
@Observable
final class ProfileEditorViewModel {
    var language: Language
    private(set) var decks: [AnkiDeck] = []
    private(set) var notetypes: [AnkiNotetype] = []
    var selectedDeckID: Int64?
    private(set) var selectedNotetypeID: Int64?
    var mapping: FieldMapping
    /// The mapping came from the automatic name-based suggestion and was not changed by the user.
    private(set) var isAutoMatched = false
    private(set) var isLoading = false
    private(set) var isLoadingFields = false
    private(set) var isCreatingDeck = false
    var errorMessage: String?

    private let services: any AppServices
    private let editingID: UUID?

    init(services: any AppServices, editing profile: LanguageProfile? = nil, language preset: Language? = nil) {
        self.services = services
        editingID = profile?.id
        language = profile?.language ?? preset
            ?? .defaultForeign(base: services.baseLanguage)
        selectedDeckID = profile?.deckID
        selectedNotetypeID = profile?.notetypeID
        mapping = profile?.mapping ?? FieldMapping(fieldNames: [])
    }

    var selectedNotetype: AnkiNotetype? { notetypes.first { $0.id == selectedNotetypeID } }
    var selectedDeck: AnkiDeck? { decks.first { $0.id == selectedDeckID } }

    var isCloze: Bool {
        selectedNotetype.map { FieldMapping.isCloze(notetypeName: $0.name) } ?? false
    }

    var canSave: Bool {
        selectedDeck != nil && selectedNotetype != nil && !isCloze && mapping.isComplete && !isLoading && !isLoadingFields
    }

    /// Fetches decks and note types; a new profile starts from the account's last used deck and type.
    func load() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let info = try await services.ankiService().getInfoForAdding()
            decks = info.decks.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            notetypes = info.notetypes.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            if editingID != nil {
                // Keep the saved mapping; drop ids that no longer exist on AnkiWeb.
                if selectedDeck == nil { selectedDeckID = nil }
                if selectedNotetype == nil {
                    selectedNotetypeID = nil
                    mapping = FieldMapping(fieldNames: [])
                } else if let id = selectedNotetypeID {
                    // Fields may have changed on AnkiWeb since the profile was saved.
                    let fields = try await services.ankiService().notetypeFields(notetypeID: id)
                    if fields != mapping.fieldNames {
                        var refreshed = FieldMapping(fieldNames: fields)
                        refreshed.foreignField = fields.contains(mapping.foreignField ?? "") ? mapping.foreignField : nil
                        refreshed.translationField = fields.contains(mapping.translationField ?? "") ? mapping.translationField : nil
                        mapping = refreshed
                    }
                }
            } else {
                selectedDeckID = info.currentDeckID.flatMap { id in decks.contains { $0.id == id } ? id : nil } ?? decks.first?.id
                let preferred = info.currentNotetypeID.flatMap { id in
                    notetypes.first { $0.id == id && !FieldMapping.isCloze(notetypeName: $0.name) }
                }
                if let notetype = preferred ?? notetypes.first(where: { !FieldMapping.isCloze(notetypeName: $0.name) }) {
                    await selectNotetype(notetype.id)
                } else {
                    selectedNotetypeID = notetypes.first?.id
                }
            }
        } catch {
            errorMessage = ErrorMessage.text(for: error, in: services.interfaceLanguage)
        }
    }

    /// Creates a deck on AnkiWeb and selects it. Returns `false` (with `errorMessage`) on failure.
    @discardableResult
    func createDeck(named name: String) async -> Bool {
        guard !isCreatingDeck else { return false }
        isCreatingDeck = true
        errorMessage = nil
        defer { isCreatingDeck = false }
        do {
            let deck = try await services.ankiService().createDeck(name: name)
            if !decks.contains(where: { $0.id == deck.id }) {
                decks.append(deck)
                decks.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            }
            selectedDeckID = deck.id
            return true
        } catch {
            errorMessage = ErrorMessage.text(for: error, in: services.interfaceLanguage)
            return false
        }
    }

    /// Selects a note type, fetches its fields and suggests the mapping.
    func selectNotetype(_ id: Int64?) async {
        selectedNotetypeID = id
        mapping = FieldMapping(fieldNames: [])
        isAutoMatched = false
        guard let id, let notetype = notetypes.first(where: { $0.id == id }),
              !FieldMapping.isCloze(notetypeName: notetype.name) else { return }
        isLoadingFields = true
        errorMessage = nil
        defer { isLoadingFields = false }
        do {
            let fields = try await services.ankiService().notetypeFields(notetypeID: id)
            guard selectedNotetypeID == id else { return }
            mapping = .suggested(for: fields)
            isAutoMatched = mapping.isComplete
        } catch {
            errorMessage = ErrorMessage.text(for: error, in: services.interfaceLanguage)
        }
    }

    func setForeignField(_ name: String?) {
        mapping.foreignField = name
        isAutoMatched = false
    }

    func setTranslationField(_ name: String?) {
        mapping.translationField = name
        isAutoMatched = false
    }

    /// The profile to store; `nil` while `canSave` is false.
    func makeProfile() -> LanguageProfile? {
        guard canSave, let deck = selectedDeck, let notetype = selectedNotetype else { return nil }
        return LanguageProfile(
            id: editingID ?? UUID(),
            languageCode: language.code,
            deckID: deck.id,
            deckName: deck.name,
            notetypeID: notetype.id,
            notetypeName: notetype.name,
            mapping: mapping
        )
    }
}
