<p align="center">
  <img src="docs/assets/icon.png" width="128" alt="Ikona Anki Translator">
</p>

<h1 align="center">Anki Translator</h1>

<p align="center">
  Aplikacja iOS: tłumaczy słowa, zwroty i zdania przez LLM (OpenAI) i dodaje je jako notatki do talii Anki przez AnkiWeb.
</p>

<p align="center">
  <img src="docs/assets/screenshot-input.png" width="240" alt="Pole wpisywania: słowo „tłumaczenie”, kierunek z polskiego na angielski, talia English">
  &nbsp;
  <img src="docs/assets/screenshot-result.png" width="240" alt="Wynik: „translation” i inne warianty z opisem, informacja o braku duplikatu, przycisk „Dodaj do Anki”">
  &nbsp;
  <img src="docs/assets/screenshot-history.png" width="240" alt="Historia: tłumaczenia angielskie, francuskie i rosyjskie w obu kierunkach">
</p>
<p align="center"><sub>Wpisywanie · wynik · historia</sub></p>

Status: **v1.0.1** (instalacja przez Xcode). Pomysły na później: [Issues](https://github.com/mkrajew/anki-translator/issues).

## Co robi

Wpisujesz słowo, zwrot lub zdanie (opcjonalnie z kontekstem, np. „zamek w bluzie”). Aplikacja pokazuje tłumaczenie i opis w stylu odpowiedzi z czatu, sprawdza, czy już masz taką kartę, i jednym tapnięciem dodaje notatkę do wybranej talii. Po synchronizacji Anki na komputerze karty są gotowe do nauki.

## Funkcje

| Funkcja | Opis |
|---|---|
| Tłumaczenie z kontekstem | Kontekst w wejściu pomaga wybrać znaczenie; nie trafia na kartę |
| Opcje i przykłady | Lista możliwych tłumaczeń z opisem znaczenia, przykłady użycia, swobodne uwagi modelu. Wybór opcji zmienia tekst na karcie |
| Rejestr i slang | Tłumaczenie dopasowane do rejestru wejścia (slang → slang); zapis fonetyczny (`priwiet`) rozpoznawany i zamieniany na oryginalny alfabet |
| Streaming | Pola karty pojawiają się pierwsze, reszta opisu dopisuje się w trakcie odpowiedzi (Responses API, SSE) |
| Wykrywanie duplikatów | Normalizacja (wielkość liter, HTML, interpunkcja, akcenty) + zapytanie do AnkiWeb przed dodaniem; dodanie duplikatu możliwe po potwierdzeniu |
| Profile pól | Profil = język obcy + talia + typ notatki + mapowanie pól; aplikacja dopasowuje się do istniejących typów notatek (podpowiedź mapowania po nazwach pól) |
| Historia | Udane tłumaczenia zapisane lokalnie (do 500), wyszukiwanie, otwarcie bez nowego zapytania do OpenAI, znacznik dodanej karty; usuwana przy wylogowaniu |
| Wymowa | Głośnik przy tekście w języku obcym (opcje, przykłady, termin źródłowy), głos systemowy; ukryty, gdy brak głosu dla języka |
| Dwa style | Basic (domyślny) i Modern, przełączane w Ustawieniach → Wygląd; „Udostępnij” zawsze Basic |
| Język interfejsu | Polski lub angielski, według wybranego języka bazowego (polski → polski, każdy inny → angielski); zmiana od razu. Po instalacji językiem bazowym jest język iPhone’a |
| Wybór modelu | Osobny ekran w ustawieniach: cztery modele OpenAI z pełną nazwą, orientacyjnym kosztem 100 tłumaczeń i czasem jednego, niżej poziom rozumowania |
| Sekrety | Hasło AnkiWeb, sesja i klucz OpenAI tylko w Keychain; własny klucz każdego użytkownika, brak serwera, brak analityki |

## Stack

| Obszar | Wybór |
|---|---|
| Platforma | iOS 27, Xcode 27 (bez wsparcia starszych systemów) |
| UI | SwiftUI, `@Observable`, `NavigationStack` |
| Język | Swift 6, strict concurrency, async/await |
| Dane | SwiftData (profile, ustawienia), Keychain (sekrety) |
| Testy | Swift Testing |
| Zależności zewnętrzne | brak |

## Struktura repozytorium

| Ścieżka | Zawartość |
|---|---|
| `AnkiTranslator/` | Projekt Xcode: aplikacja, testy i testy UI |
| `AnkiCore/` | Lokalny Swift Package z całą logiką bez UI: klient AnkiWeb, tłumaczenie (OpenAI), duplikaty, Keychain |
| `docs/PROJECT.md` | Specyfikacja, decyzje, roadmapa |
| `docs/ANKIWEB.md` | Zweryfikowane zachowanie API AnkiWeb |
| `docs/INSTALL.md` | Instalacja na iPhonie |
| `docs/design/` | Makiety i projekt ikony |
| `tools/ankiweb/` | Skrypt do sprawdzania API AnkiWeb na żywo (narzędzie deweloperskie) |

## Budowanie i instalacja

Wymagane: Mac z Xcode 27, iPhone z iOS 27 i (darmowe) Apple ID. Aplikacja nie jest dystrybuowana jako binarka — instalacja przez Xcode na własnym urządzeniu.

```bash
git clone https://github.com/mkrajew/anki-translator.git
open anki-translator/AnkiTranslator/AnkiTranslator.xcodeproj
```

Dalej: podpisanie projektu własnym Apple ID i uruchomienie na iPhonie — pełna instrukcja w [`docs/INSTALL.md`](docs/INSTALL.md). Przy darmowym Apple ID aplikację trzeba reinstalować co 7 dni.

Do działania potrzebne są: konto AnkiWeb oraz własny klucz API OpenAI.

## Testy

Logika (bez symulatora, na macOS):

```bash
cd AnkiCore && swift test
```

Testy aplikacji (view-modele z atrapami usług) — w Xcode (⌘U) lub:

```bash
cd AnkiTranslator && xcodebuild test -project AnkiTranslator.xcodeproj -scheme AnkiTranslator \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=latest' -only-testing:AnkiTranslatorTests
```

Tryb `-FakeServices` (tylko Debug) uruchamia aplikację z atrapami AnkiWeb i OpenAI, bez kont i kluczy.

## Uwaga: nieoficjalne API AnkiWeb

AnkiWeb nie ma publicznego API do dodawania notatek. Klient w `AnkiCore` jest napisany na podstawie reverse engineeringu protokołu strony i **może przestać działać bez ostrzeżenia**. Szczegóły i zweryfikowane ograniczenia (limit 100 wyników wyszukiwania, wielkość liter w wyszukiwaniu znaków nie-ASCII, HTML w polach): [`docs/ANKIWEB.md`](docs/ANKIWEB.md). Używasz na własną odpowiedzialność, na własnym koncie.

## Roadmapa

| Wersja | Zakres | Stan |
|---|---|---|
| v0.1 | MVP: logowanie, profile, tłumaczenie, duplikaty, dodanie do Anki | ✅ |
| v0.2 | ✕ „Nowe tłumaczenie”, zapis sesji AnkiWeb, walidacja klucza OpenAI | ✅ |
| v0.3.x | Odpowiedź jak z czatu (opcje, przykłady, uwagi), streaming, wybór modelu, ikona „Stos” | ✅ |
| v0.4 | Dowolny język docelowy (lista wszystkich języków, profil dobierany po języku, tłumaczenie bez profilu); automatyczny kierunek odłożony | ✅ |
| v0.4.1 | Nowa talia z aplikacji (edytor profilu → „Nowa talia…”) | ✅ |
| v0.4.2 | Wylogowanie usuwa profile (profile są związane z kontem AnkiWeb) | ✅ |
| v0.5 | Historia tłumaczeń (wyszukiwanie, otwarcie bez zapytania, limit 500; usuwana przy wylogowaniu) i wymowa (głośnik przy tekście obcym, głos systemowy) | ✅ |
| v0.6 | Tłumaczenie z okienka „Udostępnij” (Share Extension), wspólne dane aplikacji i rozszerzenia | ✅ |
| v0.6.1 | Poprawny zapis obcego słowa na karcie źródła i w historii („priwiet” → „привет”) | ✅ |
| v0.7 | Kolejne warianty jako osobne karty, nowy dolny przycisk (Liquid Glass), pola notatki edytowalne od razu, ✕ w polu wpisywania, wybór motywu (jasny / ciemny) | ✅ |
| v0.8 | Styl Modern, historia pokazuje dodany (albo ostatnio wybrany) wariant, interfejs po angielsku, język bazowy z języka iPhone’a przy nowej instalacji | ✅ |
| **v1.0** | Pierwsza pełna wersja: nowy ekran wyboru modelu (nazwy, koszt, czas), czytelne okno wylogowania | ✅ |
| v1.0.1 | Podpowiedzi przy pierwszym uruchomieniu: konto AnkiWeb, klucz OpenAI i koszt, typ notatki | ✅ |
| Później | Inteligentne duplikaty, tagi, kolejka offline, automatyczny kierunek, TestFlight, widget, kolejne języki interfejsu, inni dostawcy modeli — [Issues](https://github.com/mkrajew/anki-translator/issues) | pomysły |

Wydania: [Releases](https://github.com/mkrajew/anki-translator/releases). Pełny plan: [`docs/PROJECT.md`](docs/PROJECT.md) §11.

## Licencja

Wszelkie prawa zastrzeżone — bez zgody autora nie wolno używać, kopiować, zmieniać ani rozpowszechniać kodu ([`LICENSE`](LICENSE)). Wyjątek: klient AnkiWeb oparty na [`htlin222/ankiweb-add-card`](https://github.com/htlin222/ankiweb-add-card) (MIT, [`tools/ankiweb/LICENSE-anki.py`](tools/ankiweb/LICENSE-anki.py)).
