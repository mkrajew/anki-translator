import AnkiCore
import Foundation

enum AppError: Error, Equatable {
    case notSignedIn
}

/// User-facing error texts (`docs/PROJECT.md` §3), in the interface language.
enum ErrorMessage {
    static func text(for error: Error, in language: InterfaceLanguage) -> String {
        switch error {
        case let error as AnkiWebError: text(for: error, in: language)
        case let error as TranslationError: text(for: error, in: language)
        case let error as URLError: text(for: error, in: language)
        case let error as KeychainError: text(for: error, in: language)
        case let error as AppError: text(for: error, in: language)
        default: language.text("Coś poszło nie tak. Spróbuj ponownie.")
        }
    }

    private static func text(for error: AnkiWebError, in language: InterfaceLanguage) -> String {
        switch error {
        case .invalidCredentials, .loginFailed:
            language.text("Nieprawidłowy e-mail lub hasło AnkiWeb.")
        case .sessionExpired, .missingSessionCookie:
            language.text("Sesja AnkiWeb wygasła. Zaloguj się ponownie w Ustawieniach.")
        case .rateLimited:
            language.text("AnkiWeb ogranicza liczbę zapytań. Spróbuj za chwilę.")
        case .http, .searchFailed, .malformedResponse:
            language.text("AnkiWeb odpowiedział nieoczekiwanie. Spróbuj za chwilę.")
        case .noteNotFound:
            language.text("Nie znaleziono notatki w AnkiWeb.")
        case .emptyNote:
            language.text("Notatka jest pusta — uzupełnij pola.")
        case .invalidDeckName:
            language.text("Wpisz nazwę talii.")
        case .deckNotCreated:
            language.text("Nie udało się utworzyć talii. Sprawdź listę talii w AnkiWeb.")
        }
    }

    private static func text(for error: TranslationError, in language: InterfaceLanguage) -> String {
        switch error {
        case .emptyInput:
            language.text("Wpisz tekst do przetłumaczenia.")
        case .missingAPIKey:
            language.text("Brak klucza OpenAI. Dodaj go w Ustawieniach.")
        case .invalidAPIKey:
            language.text("Nieprawidłowy klucz OpenAI. Sprawdź go w Ustawieniach.")
        case .rateLimited:
            language.text("Limit zapytań OpenAI wyczerpany. Spróbuj za chwilę.")
        case .quotaExceeded:
            language.text("Brak środków na koncie OpenAI. Doładuj konto na platform.openai.com.")
        case .refused, .incomplete, .api, .malformedResponse:
            language.text("Nie udało się przetłumaczyć. Spróbuj ponownie.")
        }
    }

    private static func text(for error: URLError, in language: InterfaceLanguage) -> String {
        switch error.code {
        case .notConnectedToInternet, .networkConnectionLost, .timedOut, .cannotFindHost,
             .cannotConnectToHost, .dnsLookupFailed, .dataNotAllowed, .internationalRoamingOff:
            language.text("Brak połączenia z internetem.")
        default:
            language.text("Błąd sieci. Spróbuj ponownie.")
        }
    }

    private static func text(for error: KeychainError, in language: InterfaceLanguage) -> String {
        language.text("Nie udało się zapisać danych w pęku kluczy.")
    }

    private static func text(for error: AppError, in language: InterfaceLanguage) -> String {
        switch error {
        case .notSignedIn: language.text("Zaloguj się do AnkiWeb w Ustawieniach.")
        }
    }
}
