# Instalacja na iPhonie (darmowe Apple ID)

Wymagania: Mac z Xcode 27, iPhone z iOS 27, kabel USB-C (pierwsze połączenie), to samo Apple ID w Xcode i na iPhonie.

## Kroki

| # | Co zrobić |
|---|---|
| 1 | iPhone: **Ustawienia → Prywatność i ochrona → Tryb dewelopera** → włącz → restart → potwierdź po restarcie |
| 2 | Podłącz iPhone'a kablem, odblokuj, wybierz **Ufaj temu komputerowi** |
| 3 | Xcode: otwórz `AnkiTranslator/AnkiTranslator.xcodeproj` |
| 4 | Xcode → **Settings → Accounts**: dodaj swoje Apple ID (darmowe wystarcza) |
| 5 | Target `AnkiTranslator` → **Signing & Capabilities** → *Automatically manage signing* + wybierz **Team** (swoje Apple ID). Jeśli Xcode zgłosi zajęty identyfikator, zmień `Bundle Identifier` na własny (np. `com.twojanazwa.AnkiTranslator`) |
| 6 | Pasek narzędzi Xcode: wybierz **swojego iPhone'a** jako urządzenie (zamiast symulatora) |
| 7 | **⌘R** (Run). Przy pierwszym uruchomieniu Xcode przygotowuje urządzenie (chwila) |
| 8 | iPhone: **Ustawienia → Ogólne → VPN i zarządzanie urządzeniem** → Twoje Apple ID → **Zaufaj** |
| 9 | Uruchom aplikację z ekranu głównego (lub ponownie ⌘R) |

## Pierwsze uruchomienie

1. Zaloguj się kontem AnkiWeb (e-mail + hasło).
2. Wklej własny klucz API OpenAI (`sk-…`).
3. Utwórz pierwszy profil: język obcy, talia, typ notatki (np. `Language`), pola — aplikacja podpowie przypisanie po nazwach pól.

## Udostępnianie tekstu (od v0.6)

Aplikacja zawiera rozszerzenie „Udostępnij” (target `AnkiTranslatorShare`, wspólna grupa danych `group.com.mkrajew.AnkiTranslator`). Xcode podpisuje oba targety automatycznie tym samym zespołem; przy zmienionym Bundle Identifier zmień też grupę App Group w `Config/*.entitlements` i `SharedData.appGroupIdentifier` (`AnkiCore`).

1. Zainstaluj aplikację z Xcode (⌘R) i **uruchom ją raz** — przenosi dane do wspólnej grupy (nic nie tracisz).
2. Safari: zaznacz słowo lub zdanie → **Udostępnij**.
3. Jeśli nie ma ikony Anki Translator: przewiń rząd aplikacji w arkuszu w prawo → **Więcej** (lub „Edytuj akcje”) → włącz **Anki Translator**; opcjonalnie przypnij do ulubionych.

## Ograniczenia darmowego Apple ID

| Ograniczenie | Skutek |
|---|---|
| Profil podpisu ważny **7 dni** | Po tygodniu aplikacja przestaje się uruchamiać → podłącz iPhone'a i **⌘R** ponownie (dane w Keychain i profile zostają, jeśli nie usuniesz aplikacji) |
| Max 3 aplikacje z darmowym ID na urządzeniu | Usuń inne aplikacje deweloperskie, jeśli Xcode zgłosi limit |
| Bez TestFlight / App Store | Udostępnienie znajomym wymaga Apple Developer Program |

Odinstalowanie aplikacji usuwa profile (SwiftData); Keychain może zachować dane logowania do ponownej instalacji.
