import AnkiCore
import SwiftUI

/// Texts built outside views. Views get the language from the environment (`interfaceLanguage(_:)`), but
/// `String(localized:)` would follow the iPhone's language.
extension InterfaceLanguage {
    func text(_ resource: LocalizedStringResource) -> String {
        var resource = resource
        resource.locale = locale
        return String(localized: resource)
    }
}

extension AppServices {
    var interfaceLanguage: InterfaceLanguage { InterfaceLanguage(base: baseLanguage) }
}

extension View {
    /// Texts, language names and dates of this view tree in `language`, changing at once.
    func interfaceLanguage(_ language: InterfaceLanguage) -> some View {
        environment(\.locale, language.locale)
    }
}
