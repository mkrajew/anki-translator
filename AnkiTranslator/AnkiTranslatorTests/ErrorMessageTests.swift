import AnkiCore
import Foundation
import Testing
@testable import AnkiTranslator

@MainActor
struct ErrorMessageTests {
    @Test(arguments: [
        (URLError(.notConnectedToInternet) as any Error, "Brak połączenia z internetem."),
        (URLError(.timedOut) as any Error, "Brak połączenia z internetem."),
        (URLError(.badServerResponse) as any Error, "Błąd sieci. Spróbuj ponownie."),
        (AnkiWebError.invalidCredentials as any Error, "Nieprawidłowy e-mail lub hasło AnkiWeb."),
        (AnkiWebError.rateLimited as any Error, "AnkiWeb ogranicza liczbę zapytań. Spróbuj za chwilę."),
        (TranslationError.invalidAPIKey as any Error, "Nieprawidłowy klucz OpenAI. Sprawdź go w Ustawieniach."),
        (TranslationError.rateLimited as any Error, "Limit zapytań OpenAI wyczerpany. Spróbuj za chwilę."),
        (TranslationError.quotaExceeded as any Error, "Brak środków na koncie OpenAI. Doładuj konto na platform.openai.com."),
        (TranslationError.malformedResponse as any Error, "Nie udało się przetłumaczyć. Spróbuj ponownie."),
        (TranslationError.api(status: 500, message: nil) as any Error, "Nie udało się przetłumaczyć. Spróbuj ponownie."),
        (AppError.notSignedIn as any Error, "Zaloguj się do AnkiWeb w Ustawieniach."),
    ])
    func polishMessages(error: any Error, expected: String) {
        #expect(ErrorMessage.text(for: error, in: .polish) == expected)
    }
}
