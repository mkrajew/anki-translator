import SwiftUI

/// The look of the app, chosen in Settings; same data and logic, different screens. The Share Extension is always Basic.
enum AppLook: String, CaseIterable, Identifiable {
    /// Tiles on a grey ground (since v0.4).
    case basic
    /// Full-page input, blocks and a highlighter (`ModernTranslator`).
    case modern

    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .basic: "Basic"
        case .modern: "Modern"
        }
    }
}
