import SwiftUI

/// The looks compared on the branch `warianty-wygladu`; same data and logic, different screens.
/// After the choice the switch and the rejected looks go away.
enum AppLook: String, CaseIterable, Identifiable {
    /// The look of v0.7.
    case current
    /// Variant A: one clean page, a lemon highlighter marks what goes on the card.
    case marker
    /// Variant A after the first tests: separate blocks, the deck next to the card, a steady input size.
    case marker2
    /// Variant C: the translation is a flashcard on a stack, the deck lies at the bottom.
    case deck

    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .current: "Obecna"
        case .marker: "Zakreślacz"
        case .marker2: "Zakreślacz 2"
        case .deck: "Talia"
        }
    }
}
