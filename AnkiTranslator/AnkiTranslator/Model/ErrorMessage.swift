import AnkiCore
import Foundation

enum AppError: Error, Equatable {
    case notSignedIn
}

/// User-facing error texts (`docs/PROJECT.md` §3, Polish).
enum ErrorMessage {
    static func text(for error: Error) -> String {
        switch error {
        case let error as AnkiWebError: text(for: error)
        case let error as TranslationError: text(for: error)
        case let error as URLError: text(for: error)
        case let error as KeychainError: text(for: error)
        case let error as AppError: text(for: error)
        default: String(localized: "Coś poszło nie tak. Spróbuj ponownie.")
        }
    }

    private static func text(for error: AnkiWebError) -> String {
        switch error {
        case .invalidCredentials, .loginFailed:
            String(localized: "Nieprawidłowy e-mail lub hasło AnkiWeb.")
        case .sessionExpired, .missingSessionCookie:
            String(localized: "Sesja AnkiWeb wygasła. Zaloguj się ponownie w Ustawieniach.")
        case .rateLimited:
            String(localized: "AnkiWeb ogranicza liczbę zapytań. Spróbuj za chwilę.")
        case .http, .searchFailed, .malformedResponse:
            String(localized: "AnkiWeb odpowiedział nieoczekiwanie. Spróbuj za chwilę.")
        case .noteNotFound:
            String(localized: "Nie znaleziono notatki w AnkiWeb.")
        case .emptyNote:
            String(localized: "Notatka jest pusta — uzupełnij pola.")
        case .invalidDeckName:
            String(localized: "Wpisz nazwę talii.")
        case .deckNotCreated:
            String(localized: "Nie udało się utworzyć talii. Sprawdź listę talii w AnkiWeb.")
        }
    }

    private static func text(for error: TranslationError) -> String {
        switch error {
        case .emptyInput:
            String(localized: "Wpisz tekst do przetłumaczenia.")
        case .missingAPIKey:
            String(localized: "Brak klucza OpenAI. Dodaj go w Ustawieniach.")
        case .invalidAPIKey:
            String(localized: "Nieprawidłowy klucz OpenAI. Sprawdź go w Ustawieniach.")
        case .rateLimited:
            String(localized: "Limit zapytań OpenAI wyczerpany. Spróbuj za chwilę.")
        case .quotaExceeded:
            String(localized: "Brak środków na koncie OpenAI. Doładuj konto na platform.openai.com.")
        case .refused, .incomplete, .api, .malformedResponse:
            String(localized: "Nie udało się przetłumaczyć. Spróbuj ponownie.")
        }
    }

    private static func text(for error: URLError) -> String {
        switch error.code {
        case .notConnectedToInternet, .networkConnectionLost, .timedOut, .cannotFindHost,
             .cannotConnectToHost, .dnsLookupFailed, .dataNotAllowed, .internationalRoamingOff:
            String(localized: "Brak połączenia z internetem.")
        default:
            String(localized: "Błąd sieci. Spróbuj ponownie.")
        }
    }

    private static func text(for error: KeychainError) -> String {
        String(localized: "Nie udało się zapisać danych w pęku kluczy.")
    }

    private static func text(for error: AppError) -> String {
        switch error {
        case .notSignedIn: String(localized: "Zaloguj się do AnkiWeb w Ustawieniach.")
        }
    }
}
