# Anki Translator — dokumentacja projektu

Status: **v0.3** · 2026-12-19 · zakres: założenia, wymagania, decyzje (plan implementacji i UI — osobne dokumenty)

---

## 1. Cel

Aplikacja iOS do szybkiego tłumaczenia słów, zwrotów i zdań przez LLM i dodawania ich jako notatek do talii Anki przez AnkiWeb. Po synchronizacji Anki na komputerze nowe karty są dostępne do nauki.

## 2. Założenia

| # | Założenie |
|---|---|
| A1 | Użytkownicy: autor + kilka osób. App Store — nie teraz, architektura nie może tego blokować. |
| A2 | Rozwój iteracyjny: najpierw najprostsza działająca wersja, potem rozbudowa. Uproszczenia akceptowalne. |
| A3 | Język tłumaczeń (bazowy) — ustawienie globalne, domyślnie **polski**, zmienialny (np. na angielski). |
| A4 | Języki obce — dowolne; nowy język = nowy profil (§3 F2), bez zmian w kodzie. |
| A5 | Integracja z Anki wyłącznie przez **AnkiWeb** (brak AnkiConnect, brak Anki na telefonie). |
| A6 | Tłumaczenie przez **OpenAI API**; każdy użytkownik podaje **własny klucz**. |
| A7 | Aplikacja dodaje **notatkę**; karty (np. 2 kierunki) generuje Anki z szablonu typu notatki. |
| A8 | Brak własnego backendu. |

## 3. Wymagania funkcjonalne

### F1. Tłumacz (ekran główny)
- Wejście: słowo, zwrot lub 1–2 zdania. Na kartę trafia dokładnie to, co przetłumaczono.
- **MVP:** kierunek wybierany ręcznie — para języków z przyciskiem zamiany (PL ⇄ RU).
- Zapis fonetyczny w kierunku obcy → bazowy (np. `priwiet` → `привет` → `cześć`) — reguła w prompcie, działa od MVP.
- Odpowiedź: **tylko tłumaczenie**, bez komentarzy. Slang, mowa potoczna i kontekst obsługiwane przez LLM.
- Bez akcentów (np. ударение w RU).
- **Później:** automatyczne wykrywanie kierunku (PL / obcy / zapis fonetyczny).

### F2. Profile (dopasowanie do typów notatek użytkownika)
AnkiWeb nie udostępnia tworzenia typów notatek, więc aplikacja dopasowuje się do istniejących.

Profil = `język obcy + talia + typ notatki + mapowanie pól`:

| Pole profilu | Źródło |
|---|---|
| Talia, typ notatki | lista pobrana z AnkiWeb (`get-info-for-adding`) |
| Pole „tekst obcy”, pole „tłumaczenie” | pola typu notatki (`get-notetype-fields`) |

- Automatyczna podpowiedź mapowania po nazwach pól (`Front/Back`, `Foreign/Polish`, `Przód/Tył`, `Word/Translation`); użytkownik potwierdza.
- Pozostałe pola typu notatki — puste.
- Poza zakresem MVP: typy cloze.

### F3. Wykrywanie duplikatów
- **MVP:** normalizacja (lowercase, bez HTML, interpunkcji, akcentów, `ё→е`) + zapytanie regex per pole (`"Pole:re:(?i)…"`, szczegóły: `docs/ANKIWEB.md` §3) → dopasowanie znormalizowane.
- **Później** (porównanie „inteligentne”):
  1. Fuzzy lokalnie (Levenshtein / trigramy) → top-N kandydatów.
  2. Dopasowanie po formie bazowej (lemma) z LLM.
  3. Werdykt LLM: `duplicate` / `related` / `new`.

Wynik w UI: „już jest: `замок — zamek`” / brak. Dodanie duplikatu dozwolone po potwierdzeniu.

### F4. Dodanie do Anki
- 1 tap po tłumaczeniu → `add-or-update` na AnkiWeb z polami wg profilu.
- Możliwość edycji pól przed dodaniem.

### F5. Ustawienia
- Konto AnkiWeb (e-mail/hasło), klucz OpenAI, model, język bazowy, profile.

### Później (poza MVP)
Historia tłumaczeń, kolejka offline, automatyczne tagi, rozszerzenie „Udostępnij” (Share Extension), wymowa (TTS).

## 4. Integracja z AnkiWeb

### 4.1 Analiza repozytoriów

Wszystkie trzy korzystają z tego samego **nieoficjalnego, zreverse-engineerowanego API** `/svc/*` AnkiWeb (protobuf przez HTTP POST). Żadne nie jest gotową biblioteką dla iOS.

| Repo | Język | Licencja | Co daje | Ocena |
|---|---|---|---|---|
| `htlin222/ankiweb-add-card` | Python (stdlib) | MIT | ~540 linii: login, add, search, get-note-info, talie, typy notatek | **Główna referencja** — dokładnie nasz zakres |
| `mohammadamin16/ikna` | TS + **Swift** (macOS) | **AGPL-3.0** | Pełny schemat `.proto` (57 endpointów), klient Swift | Tylko referencja; **nie kopiować kodu** (AGPL vs App Store) |
| `athulkrishna2015/ankiweb-api` | Python | MIT | 41 endpointów, dokumentacja pól | Referencja schematu wiadomości |

**Decyzja:** własny, minimalny klient AnkiWeb w Swift (URLSession + ręczny koder protobuf dla kilku wiadomości). Bez zależności.

### 4.2 Protokół (potrzebny podzbiór)

| Operacja | Host | Endpoint |
|---|---|---|
| Login (krok 1) | ankiweb.net | `POST /svc/account/login` `{1: user, 2: pass}` → `{1: status, 2: token}` |
| Login (krok 2) | ankiuser.net | `GET /account/ankiuser-login?t=<token>` |
| Talie, typy notatek, pola | ankiuser.net | `POST /svc/editor/get-info-for-adding` |
| Pola typu notatki | ankiuser.net | `POST /svc/editor/get-notetype-fields` `{1: notetype_id}` |
| Dodanie notatki | ankiuser.net | `POST /svc/editor/add-or-update` `{1: fields[], 2: tags, 3: {1: notetype_id, 2: deck_id}}` |
| Wyszukiwanie | ankiweb.net | `POST /svc/search/search` `{1: query}` → `[{1: note_id, 2: joined_fields}]` |
| Szczegóły notatki | ankiuser.net | `POST /svc/editor/get-note-info` `{1: note_id}` |

- Dwa hosty, **osobne cookie sesji** (`ankiweb` JWT) per host; cookie z jednego hosta → 404 na drugim.
- `403` = sesja wygasła → automatyczny re-login (wymaga przechowywania hasła).
- Body: `Content-Type: application/octet-stream`; odpowiedzi to surowy protobuf.
- ID (note/deck/notetype): int64 (~1.7e12).

### 4.3 Ryzyka

| Ryzyko | Mitygacja |
|---|---|
| API nieoficjalne — może się zmienić | Izolacja w module `AnkiWebClient`; testy na fixture'ach |
| Brak endpointu usuwania notatek | Testy tylko na tymczasowej talii `_tmp_test`, usuwanej w całości |
| `search` zwraca max 100 notatek; AnkiWeb przyjmuje duplikaty | Zweryfikowane w fazie 1 (`docs/ANKIWEB.md`); zapytania celowane, duplikaty sprawdza aplikacja |
| Konflikt sync (zmiany na AnkiWeb i niezsynchronizowane na komputerze) | Normalny sync scala obie strony; przy *full sync* wybrać kierunek świadomie |
| Regulamin AnkiWeb | Tylko własne konta, niski wolumen zapytań |

## 5. Architektura

### 5.1 Bez serwera
- Telefon łączy się bezpośrednio z OpenAI i AnkiWeb.
- Klucz OpenAI: Keychain, wpisywany w ustawieniach. **Nigdy wkompilowany w aplikację.**
- `TranslationService` za protokołem → ewentualne proxy w przyszłości bez zmian w reszcie aplikacji.

### 5.2 Stack (natywny, bez generatorów projektu)

| Obszar | Wybór |
|---|---|
| IDE / projekt | Xcode 27, zwykły projekt z szablonu *iOS App*, foldery synchronizowane (*buildable folders*) |
| Minimalny iOS | Wersja z iPhone'a autora (najnowsza); brak wsparcia starszych systemów |
| Logika | Lokalny Swift Package `AnkiCore` (testy przez `swift test`, bez symulatora) |
| UI | SwiftUI, `NavigationStack`, `@Observable` |
| Język | Swift 6, strict concurrency, async/await |
| Testy | Swift Testing (`@Test`, `#expect`) |
| Dane | SwiftData (konfiguracja, profile, historia) + Keychain (sekrety) |
| Teksty | String Catalog (`.xcstrings`) |
| Zależności zewnętrzne | brak |

### 5.3 Moduły

```
AnkiTranslator (app, SwiftUI)
 ├── TranslatorFeature      — ekran tłumacza, akcja "Dodaj"
 └── SettingsFeature        — konta, klucze, język bazowy, profile

AnkiCore (Swift Package)
 ├── TranslationService     — OpenAI, prompt, Structured Outputs
 ├── DuplicateDetector      — normalizacja (MVP), fuzzy + LLM (później)
 ├── AnkiWebClient          — login, sesja per host, endpointy z §4.2 (actor)
 │    ├── ProtoWire         — minimalny koder/dekoder protobuf
 │    └── AnkiFieldText     — escapowanie HTML pól / tekst z HTML
 ├── HTTPTransport          — protokół transportu (URLSession / fake w testach)
 └── KeychainStore          — Keychain (hasło, sesja AnkiWeb, klucz OpenAI)
```

## 6. Kontrakt LLM (tłumaczenie)

- OpenAI **Responses API** (`POST /v1/responses`) ze **Structured Outputs** (`text.format`: `json_schema`, `strict: true`) → stały format, zero komentarzy.
- Model konfigurowalny, domyślnie `gpt-6-luna` (najtańszy aktualny, do prostych zadań) z `reasoning.effort: "none"` — zamiast temperatury (dokumentacja GPT-6 nie opisuje `temperature`). `store: false`.
- Krótki prompt systemowy (`TranslationPrompt`):
  - przetłumacz z `source_lang` na `target_lang` (MVP: kierunek podany),
  - wejście w języku obcym może być zapisane fonetycznie alfabetem języka bazowego → odtwórz oryginalny zapis,
  - zachowaj rejestr (slang ↔ slang), bez wyjaśnień,
  - max 3 alternatywy tylko przy realnej wieloznaczności.

Schemat odpowiedzi (MVP; wszystkie pola wymagane, `additionalProperties: false`):

```json
{
  "source_normalized": "привет",
  "translation": "cześć",
  "alternatives": ["…"]
}
```

- `alternatives`: limit 3 egzekwowany po stronie aplikacji (przycięcie, bez pustych i powtórzeń tłumaczenia).
- Odmowa (`refusal`), `status: incomplete`, 401/429 → osobne błędy `TranslationError`.

## 7. Wymagania niefunkcjonalne

| | |
|---|---|
| Czas tłumaczenia | < 2 s (p50) |
| Dodanie do Anki | 1 tap po tłumaczeniu |
| UI | Prosto, nowocześnie, natywnie (systemowe fonty, materiały, kolory, tryb ciemny) |
| Prywatność | Sekrety tylko w Keychain; brak analityki |

## 8. Dystrybucja

| Etap | Sposób |
|---|---|
| Teraz | Xcode → własny iPhone, darmowe Apple ID (ponowna instalacja co 7 dni) |
| Udostępnienie znajomym | Apple Developer Program + TestFlight (autor założy konto, gdy będzie potrzebne) |

## 9. Poza zakresem (MVP)

Nauka/powtórki w aplikacji, edycja i usuwanie istniejących notatek, media, Android, synchronizacja protokołem `/sync`, typy cloze, akcenty.

## 10. Decyzje

| # | Temat | Decyzja |
|---|---|---|
| D1 | Typy notatek różnych użytkowników | Profile z mapowaniem pól (F2) |
| D2 | Zawartość karty | To, co przetłumaczono: słowo / zwrot / 1–2 zdania |
| D3 | Języki | Dowolne; język bazowy konfigurowalny, domyślnie PL |
| D4 | Klucz OpenAI | Własny klucz każdego użytkownika, Keychain, bez serwera |
| D5 | Kierunek tłumaczenia | MVP: ręczny; automatyczny później |
| D6 | Duplikaty | MVP: normalizacja + search; „inteligentne” później |
| D7 | Projekt Xcode | Natywny (kreator Xcode, foldery synchronizowane) + lokalny Swift Package; bez XcodeGen/Tuist |
| D8 | Klient AnkiWeb | Własny w Swift; referencja `htlin222` (MIT); bez kodu z `ikna` (AGPL) |
| D9 | Modele Claude | Domyślnie Sonnet; Opus tylko do projektu UI i trudnego debugowania |
| D10 | UI | Opcja A (natywny iOS: systemowa czcionka, szare tło grupowane, białe karty, systemowy niebieski #0064D2); wynik na tym samym ekranie co tłumacz; [makieta](https://claude.ai/artifact/RMtTKRns1TaLCCgirzhAiw) |
| D11 | Model OpenAI | Responses API + Structured Outputs; domyślnie `gpt-6-luna`, `reasoning.effort: none`; model zmienialny w ustawieniach |

## 11. Roadmapa

| Faza | Zakres | Wynik |
|---|---|---|
| 0. Setup ✅ | Prywatne repo GitHub, projekt Xcode, `AnkiCore`, `CLAUDE.md`, agenci | Pusta aplikacja w symulatorze |
| 1. Test AnkiWeb ✅ | Login / search / add na `_tmp_test` (skrypt z `htlin222`) | Zweryfikowany protokół, limity |
| 2. UI/UX ✅ | Makieta ekranów: tłumacz, wynik, ustawienia/profile, pierwsze uruchomienie — [makieta](https://claude.ai/artifact/RMtTKRns1TaLCCgirzhAiw) | Zaakceptowany wygląd |
| 3. Logika ✅ | `ProtoWire`, `AnkiWebClient`, `DuplicateDetector`, `TranslationService`, `KeychainStore` + testy (`swift test`, bez sieci) | Logika bez UI |
| 4. MVP ✅ | UI SwiftUI + integracja ([instalacja](INSTALL.md), [architektura UI](#12-ui-faza-4)) | **v0.1 na iPhonie** |
| 5. Iteracje | Auto-kierunek, inteligentne duplikaty, historia, Share Extension, TestFlight | Kolejne wersje |

### Backlog fazy 5 (z testów v0.1)

| Pozycja | Opis |
|---|---|
| Walidacja klucza OpenAI | Przy zapisie klucza wykonać próbne tłumaczenie losowego słowa (np. wylosowane z krótkiej listy) i od razu pokazać „zły klucz” zamiast czekać do pierwszego tłumaczenia. Koszt: 1 tanie zapytanie |
| Czyszczenie profili przy zmianie konta | Po zalogowaniu na inne konto AnkiWeb stare profile (ID talii/typów z poprzedniego konta) są nieprawidłowe — usuwać je lub pytać użytkownika. **Wrócić do tego później** |
| Zapis sesji AnkiWeb | Zapisać `AnkiWebSession` w Keychain, żeby uruchomienie nie wymagało automatycznego logowania w tle (2 żądania) |

## 12. UI (faza 4)

Kod: `AnkiTranslator/AnkiTranslator/` (`Model/`, `ViewModels/`, `Views/`). Logika wspólna: `AnkiCore` (`FieldMapping`, `Language`, protokoły `AnkiNoteService` i `SecretStore`).

| Element | Realizacja |
|---|---|
| Routing startowy | `RootView`: brak konta AnkiWeb → login; brak klucza OpenAI → klucz; brak profili (przy pierwszym uruchomieniu) → pierwszy profil; w przeciwnym razie tłumacz. Stan wynika z Keychain i SwiftData, nie z osobnego „kroku” |
| Dane | Profile: SwiftData (`ProfileRecord` → wartość `LanguageProfile`); sekrety: Keychain; ustawienia (język bazowy, model, wybrany profil): `UserDefaults` (`AppSettings`) |
| View-modele (`@Observable`) | `AccountViewModel` (login, klucz), `ProfileEditorViewModel` (listy z AnkiWeb, mapowanie), `TranslatorViewModel` (tłumaczenie, duplikaty, dodanie); zależą od `AppServices` → atrapy w testach |
| Ekran tłumacza | Wynik na tym samym ekranie: pole wejściowe zastępuje kompaktowa karta źródła (dotknięcie = edycja), pod nią tłumaczenie z alternatywami, status duplikatu, podgląd notatki (edytowalny) |
| Alternatywy | Wybór zamienia miejscami z głównym tłumaczeniem (można wrócić) i ponawia sprawdzenie duplikatu |
| Duplikat | 1 zapytanie `findDuplicates` (pole obce, talia profilu). Błąd sprawdzenia (np. 429) nie blokuje dodania — status „Nie sprawdzono duplikatów” |
| Pola notatki | `FieldMapping.values(foreign:translation:)`; kierunek PL→RU: pole obce = tłumaczenie, pole tłumaczenia = tekst znormalizowany; RU→PL odwrotnie |
| Błędy | `ErrorMessage` — polskie komunikaty (brak sieci, zły login, zły klucz, 429 AnkiWeb/OpenAI, błąd tłumaczenia) |
| Teksty | `Localizable.xcstrings`, język źródłowy `pl` (klucz = polski tekst); tłumaczenia na inne języki — później. Xcode z CLI nie uzupełnia katalogu — nowe teksty dodaje Xcode w IDE |
| Tryb testowy | `-FakeServices` (tylko Debug): atrapy AnkiWeb/OpenAI w pamięci, do przejścia UI bez kont |

### Ograniczenia v0.1

- Typ cloze rozpoznawany po nazwie (`Cloze`) — AnkiWeb nie podaje rodzaju typu.
- Zmiana pól typu notatki na AnkiWeb po zapisaniu profilu → edytuj profil (lista pól to migawka).
- Sesja AnkiWeb nie jest zapisywana — przy każdym uruchomieniu jedno logowanie (2 żądania).
- Logowanie na inne konto AnkiWeb nie czyści profili (ID talii/typów są per konto) — usuń profile ręcznie.
- Klucz OpenAI nie jest sprawdzany przy zapisie — zły klucz wychodzi przy pierwszym tłumaczeniu.
- Przejście UI w symulatorze nie zostało wykonane przez agenta (brak zgody użytkownika na dostęp do symulatora); pokrycie: testy view-modeli + test na żywo logiki (`AnkiCore`) na talii `_tmp_test`.
