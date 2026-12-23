# Anki Translator — dokumentacja projektu

Status: **v0.4.2** · 2026-12-20 · zakres: założenia, wymagania, decyzje (plan implementacji i UI — osobne dokumenty)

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
- Kierunek wybierany **ręcznie** — para języków z przyciskiem zamiany („PL ⇄ [język]”). Od v0.4 język obcy to dowolny język z listy wszystkich języków (`Locale`, nazwy po polsku, ostatnio używane na górze, wyszukiwanie), wybierany niezależnie od profili.
- Profil dobierany po języku: jeden profil → jak dotąd; kilka profili dla języka → wybór (menu talii); brak profilu → tłumaczenie działa, zamiast „Dodaj do Anki” jest informacja „Brak profilu dla języka: X” ze skrótem „Utwórz profil” (formularz z ustawionym językiem; po zapisaniu profil dołącza do tłumaczenia na ekranie). Duplikaty sprawdzane tylko, gdy jest profil.
- Zapis fonetyczny w kierunku obcy → bazowy (np. `priwiet` → `привет` → `cześć`) — reguła w prompcie, działa od MVP.
- Odpowiedź: do v0.2 **tylko tłumaczenie**; od v0.3 na ekranie także znaczenie, przykłady, opisane warianty i uwaga, a na kartę trafia nadal tylko termin + tłumaczenie (D12, §6.1). Slang, mowa potoczna i kontekst obsługiwane przez LLM.
- Od v0.3 wejście może zawierać kontekst („zamek w bluzie”) — nie trafia na kartę.
- Bez akcentów (np. ударение w RU).
- **Później (odłożone, D5):** automatyczne wykrywanie kierunku (PL / obcy / zapis fonetyczny) — [#4](https://github.com/mkrajew/anki-translator/issues/4).

### F6. Historia i wymowa (v0.5)
- **Historia:** każde udane (zakończone) tłumaczenie trafia do historii razem z pełnym wynikiem; przerwane i błędne — nie. To samo wejście w tych samych językach i kierunku aktualizuje wpis (nowy wynik, nowa data). Limit 500 wpisów (najstarsze znikają). Przycisk zegara w pasku tłumacza: lista (najnowsze u góry, wyszukiwanie po wejściu i opcjach, usuwanie przesunięciem, „Wyczyść historię” z potwierdzeniem). Dotknięcie wpisu pokazuje wynik na ekranie tłumacza **bez zapytania do OpenAI**; profil dobierany po języku, duplikat sprawdzany jak zwykle. Pokazywane są wpisy dla bieżącego języka bazowego.
- **Wariant we wpisie** (w obu stylach):

| Sytuacja | Wpis pokazuje | Oznaczenie dodania |
|---|---|---|
| Coś dodano | ostatnio dodaną opcję | ✓ (Modern: też zakreślenie) |
| Nic nie dodano | ostatnio wybraną opcję | brak |
| Wpis „dodany” sprzed zapisywania opcji | pierwszą opcję (jak dotąd) | ✓ |

- Otwarcie wpisu zaznacza pokazywaną opcję i wypełnia jej pola fiszki (pola poprawione ręcznie przed dodaniem nie są zapisywane). Nowa odpowiedź na to samo wejście kasuje zapisany wybór, dodana opcja zostaje; jeśli nowa odpowiedź jej nie zawiera, po otwarciu jest na końcu listy.
- **Wymowa:** głośnik przy opcjach (gdy celem jest język obcy), przy przykładach i przy terminie źródłowym (gdy źródłem jest język obcy). Czyta tylko tekst obcy, głosem systemowym o najwyższej jakości dla języka; bez głosu przycisk jest ukryty; ponowne dotknięcie zatrzymuje, dotknięcie innego zastępuje.

### F7. Udostępnianie tekstu (Share Extension, v0.6)
- Zaznaczony tekst w Safari lub innej aplikacji → **Udostępnij → Anki Translator**: w okienku rozszerzenia od razu rusza tłumaczenie (streaming), z opcjami, przykładami, uwagami i sprawdzeniem duplikatu; „Dodaj do Anki” jak w aplikacji; wybór języka i talii (profilu); kierunek ręcznie (dotknięcie karty źródła → zamień → Przetłumacz); „Zamknij”. Wynik trafia do historii.
- Przyjmowany jest zwykły tekst (do 300 znaków; dłuższy jest skracany z informacją). Sam link → komunikat „To jest link, nie tekst”. Brak konta AnkiWeb lub klucza OpenAI → „Otwórz aplikację, aby się zalogować”. Profili i logowania w rozszerzeniu nie ma.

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
- **Później** (porównanie „inteligentne”, [#2](https://github.com/mkrajew/anki-translator/issues/2)):
  1. Fuzzy lokalnie (Levenshtein / trigramy) → top-N kandydatów.
  2. Dopasowanie po formie bazowej (lemma) z LLM.
  3. Werdykt LLM: `duplicate` / `related` / `new`.

Wynik w UI: „już jest: `замок — zamek`” / brak. Dodanie duplikatu dozwolone po potwierdzeniu.

### F4. Dodanie do Anki
- 1 tap po tłumaczeniu → `add-or-update` na AnkiWeb z polami wg profilu.
- Pola notatki edytowalne od razu (wyglądają jak tekst, dotknięcie = kursor; v0.7); po dodaniu tylko do odczytu.
- Kolejne warianty (v0.7): po dodaniu można wybrać inną opcję i dodać ją jako kolejną kartę; opcja już dodana → zwykłe sprawdzenie duplikatu („już jest”, „Dodaj mimo to”).

### F5. Ustawienia
- Konto AnkiWeb (e-mail/hasło), klucz OpenAI, model, język bazowy, profile.
- **Język interfejsu** wynika z języka bazowego (nie z ustawień iPhone’a): polski → polski, każdy inny → angielski. Zmiana działa od razu, także w „Udostępnij”; dotyczy tekstów aplikacji, komunikatów błędów, nazw języków i dat w historii. Elementy rysowane przez system mogą zostać w języku iPhone’a.
- **Domyślny język bazowy:** przy pierwszym uruchomieniu nowej instalacji pierwszy język iPhone’a, który aplikacja zna (inaczej angielski). Zapisywany raz; późniejsza zmiana języka iPhone’a go nie rusza. Instalacja sprzed tej zmiany (ma już bazę) zostaje przy polskim.

### Później (poza MVP)
Kolejka offline ([#3](https://github.com/mkrajew/anki-translator/issues/3)), automatyczne tagi ([#1](https://github.com/mkrajew/anki-translator/issues/1)). Pomysły na później: [GitHub Issues](https://github.com/mkrajew/anki-translator/issues). (Historia i wymowa — v0.5, rozszerzenie „Udostępnij” — v0.6.)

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

Schemat odpowiedzi v1 (MVP, do v0.2; wszystkie pola wymagane, `additionalProperties: false`):

```json
{
  "source_normalized": "привет",
  "translation": "cześć",
  "alternatives": ["…"]
}
```

- `alternatives`: limit 3 egzekwowany po stronie aplikacji (przycięcie, bez pustych i powtórzeń tłumaczenia).
- Odmowa (`refusal`), `status: incomplete`, 401/429 → osobne błędy `TranslationError`.

### 6.1 Kontrakt v2 (v0.3, zaakceptowany 2026-12-20; v0.3.1 — styl „odpowiedź jak z czatu”)

Ekran: odpowiedź w stylu czatu — lista opcji („jak to powiedzieć”) z prostym wyjaśnieniem po polsku, pod spodem przykłady (wzorzec: odpowiedzi czatu na „jak powiedzieć kasa po rosyjsku”). Karta: **tylko termin + tłumaczenie** (D12). Kolejność pól = kolejność generowania → przy streamingu pola karty są gotowe pierwsze.

```json
{
  "source_normalized": "zamek",
  "translation": "молния",
  "meaning": "zamek błyskawiczny (w ubraniu, torbie)",
  "alternatives": [{ "text": "застёжка", "source": "zamek, ogólnie", "meaning": "ogólnie: zapięcie (guziki, rzepy, zamek)" }],
  "examples": [{ "text": "Застегни молнию.", "translation": "Zapnij zamek." }],
  "notes": [{ "label": "Uwaga", "text": "„Zamek” do drzwi i budowla to po rosyjsku inne słowo: замок" }]
}
```

| Pole | Na kartę | Zawartość | Puste, gdy |
|---|---|---|---|
| `source_normalized` | ✅ | Termin źródłowy **bez słów kontekstu** z wejścia; zapis fonetyczny → oryginalny zapis. Gdy źródłem jest język bazowy i termin jest wieloznaczny (lub kontekst wybrał sens): dopisek 1–3 słowa po przecinku (nie w nawiasie), np. `kasa, pieniądze`, `zamek, w ubraniu` (v0.3, na prośbę autora). Dla języka obcego bez dopisku — to pole służy do wykrywania duplikatów. UI (v0.6.1): przy obcym wejściu ten zapis zastępuje wpisany tekst na karcie źródła i w edycji (ołówek); w historii tytuł, obok szaro wpisany tekst, gdy inny | — |
| `translation` | ✅ | **Pierwsza opcja**: tłumaczenie w języku docelowym, bez akcentów. Dla gołego, wieloznacznego wejścia — najbardziej prawdopodobny sens („kasa” → `касса`), dla wejścia potocznego — odpowiednik potoczny („kasa w sensie pieniądze” → `бабки`) | — |
| `meaning` | — | Proste wyjaśnienie po polsku, kilka słów: odpowiedniki + sens + rejestr, gdy nie neutralny („kasa sklepowa, fiskalna”, „potocznie: kasa, hajs”) | wejście to zdanie |
| `alternatives` | — | ≤ 6 × `{text, meaning, source}` (v0.3.6: `source` po `meaning` — glosa wynika z opisu; limit bezpieczeństwa; razem z `translation` zwykle 3–5 opcji): kolejne opcje w kolejności: inne sensy (od najbardziej do najmniej prawdopodobnego), potem rejestry (neutralnie / potocznie / slang / formalnie), z wszystkimi powszechnymi słowami potocznymi. `source`: tekst `source_normalized`, jaki trafia na kartę po wybraniu tej opcji (każda opcja ma własny dopisek sensu: `kasa, pieniądze` przy `бабки`, `kasa, w sklepie` przy `касса`; dla obcego wejścia `""`). `meaning` jak przy `translation` | proste, jednoznaczne słowo bez realnych opcji; zdanie |
| `examples` | — | tyle, ile zaproponuje model (zwykle 2–4; limit bezpieczeństwa 6) × `{text, translation}`: `text` zawsze w języku obcym, `translation` w bazowym; krótkie; używają różnych opcji z listy | para/lista terminów; zdanie |
| `notes` | — | 0–5 × `{label, text}` (tyle, ile zaproponuje model) — **model sam decyduje**, czy jest coś naprawdę wartego uwagi (fałszywy przyjaciel, gramatyka, ciekawostka; lista otwarta). `label`: krótki nagłówek po polsku, `text`: 1–2 zdania. Zwykle puste — porównanie opcji niosą opisy `meaning` | nic wartego uwagi |

Schemat: wszystkie pola wymagane (`strict: true`, `additionalProperties: false`, także w obiektach list); „puste” = `""` / `[]`. Limity list przycinane po stronie aplikacji: alternatywy 6, przykłady 6, uwagi 5 — dwa ostatnie to tylko limity bezpieczeństwa, liczbę wybiera model; puste elementy i powtórzenia tłumaczenia odpadają.

Implementacja (v0.3):
- **Kolejność właściwości schematu = kolejność generowania.** Ciało żądania jest budowane ręcznie (`JSONOut`), bo `JSONSerialization` z `.sortedKeys` ustawiłby pola alfabetycznie i pola karty przestałyby być pierwsze. Test pilnuje kolejności w surowym ciele.
- **Streaming:** `stream: true` → zdarzenia SSE; czytane tylko linie `data:` (każda ma własny `type`; `URLSession.AsyncBytes.lines` gubi puste linie, więc na nich nic nie polega). `response.output_text.delta` → bufor → `PartialJSON` zwraca tylko to, co dotarło w całości (zamknięte stringi, kompletne elementy list). Stan częściowy to ten sam typ `Translation` z `isComplete == false`, brak = `""` / `[]`; `cardFieldsReady` = `source_normalized` i `translation` zamknięte. Ostatni stan pochodzi ze ścisłego dekodowania `response.completed`.
- Żądanie (v0.3.6): przy `reasoning.effort: none` także `max_output_tokens: 1500` (bezpiecznik; zwykła odpowiedź to 40–300 tokenów); przy innych wysiłkach bez limitu (obejmowałby tokeny rozumowania). Temperatura: domyślna serwera (1.0) — decyzja autora: woli różnorodność niż stałą kolejność; `temperature: 0` jest możliwe (parametr `temperature`, wysyłany tylko przy `none`), ale powtarza każde pominięcie sensu. Jedna współdzielona `URLSession` dla wszystkich tłumaczeń (ponowne użycie połączenia), 120 s ciszy w strumieniu przed timeoutem (wysokie wysiłki rozumowania).
- Błędy: `response.refusal.done` / refusal w `completed` → `refused`; `response.incomplete` → `incomplete`; `response.failed` i zdarzenie `error` (płaskie lub zagnieżdżone `error`) → `rateLimited` / `quotaExceeded` / `invalidAPIKey` / `api(500)`; HTTP 401/429 przed strumieniem (429 `insufficient_quota` → `quotaExceeded`, „Brak środków na koncie OpenAI”); zdarzenie końcowe o nieoczekiwanym kształcie → odpowiedź z delt; strumień bez zdarzenia końcowego → `malformedResponse`; zerwane połączenie → `URLError` (wcześniejsze stany zostają dostarczone).
- Fixtures: `Tests/AnkiCoreTests/Fixtures/sse-*.sse` — prawdziwe odpowiedzi `gpt-6-luna` (2 zapytania, 2026-12-20), z podmienionymi identyfikatorami; nagrywa `RecordSSEFixture` (wyłączony domyślnie, klucz z env).
- **Obserwacje z testów na żywo (2026-12-20):** pierwszy prompt v0.3 (zbyt ostrożny, „nie wypełniaj na siłę”) dawał puste `alternatives` i `examples`; prompt v0.3.1 (styl czatu) wypisuje 3–5 opcji, ale dla gołego, wieloznacznego wejścia („kasa”) kolejność sensów zależała od losowania: serwer stosował domyślne `temperature: 1.0`. `gpt-6-luna` przy `effort: none` przyjmuje `temperature` (sprawdzone v0.3.6). Fixtures pochodzą z pierwszego promptu — służą testom parsera i strumienia, nie jakości odpowiedzi.
- **Ewaluacja promptu (v0.3.6):** `PromptEval` (wyłączony domyślnie, `RUN_PROMPT_EVAL=1`, klucz z env) — 32 wejścia PL⇄RU (wieloznaczne, z nazwanym sensem, potoczne, literówka, fonetyczne, pary, zdania), 7 z nich powtarzanych; ok. 44 zapytania, sprawdzenia strukturalne + raport Markdown ze wszystkimi odpowiedziami i tokenami. Wyniki (Luna, 44 zapytania):

  | Wariant | Słowa promptu PL→RU / RU→PL | Tokeny wejścia | Bez uwag | Stabilne 3 pierwsze opcje | Karta po |
  |---|---|---|---|---|---|
  | v0.3.5, T=1 (domyślna) | 550 / 480 | 881 / 777 | 39/44 | 1/7 | 0,52 s |
  | v0.3.5, T=0 | 550 / 480 | 881 / 777 | 38/44 | 7/7 | 0,37 s |
  | Krótki prompt (odrzucony), T=0 | 362 / 328 | 632 / 589 | 43/44 | 7/7 | 0,33 s |
  | **v0.3.6 (wydany): prompt v0.3.5 + 2 poprawki, T=1** | **558 / 479** | **890 / 775** | — (nowe sprawdzenia sensów) | 1/7 | 0,54 s |

  Przy T=0 błędy też są powtarzalne. Granica Luny: nie zawsze wymienia wszystkie sensy („zamek” bez `молния`, „babka” bez ciasta); Terra pokrywa je lepiej (ok. 3× wolniej). Dłuższe podpowiedzi o pokryciu sensów pogarszały stabilność i dodawały zmyślone opcje — odrzucone.

  **Decyzja (2026-12-20):** krótki prompt v0.3.6 dawał mniej opcji (śr. 2,8 na słowo, „kasa” 3 zamiast 5) — ewaluacja wtedy tego nie mierzyła. Przywrócony prompt v0.3.5 z dwiema poprawkami sprzeczności (zdanie/lista w `translation`; przykład reguły potocznej „hajs” zamiast drugiej „kasy”), temperatura domyślna. Wynik: 558 / 479 słów, 890 / 775 tokenów wejścia, śr. 3,4 opcji na słowo, „kasa” 5 opcji; kolejność znowu losowa. Ewaluacja liczy teraz opcje i sprawdza obecność sensów.
- Koszt (pierwszy prompt v2): ~500 tokenów wejścia + ~70–100 wyjścia na zapytanie; po rozszerzeniu zakresu opcji (v0.3.1: kilka opcji z wyjaśnieniem, kilka przykładów) wyjście rośnie do kilkuset tokenów — nadal grosze.

- **Ewaluacja v0.4 (2026-12-20, Luna, 65 zapytań; 21 nowych wejść PL⇄EN/DE/ES):** po oznaczeniu rosyjskich przykładów („e.g. Polish → Russian”) PL⇄RU: 32/44 odpowiedzi bez uwag (przed: 33/44), 3,33 opcji na słowo (przed 3,36), „brak sensu” 7 (przed 8); te same klasy uwag, różnice w granicach losowości (temperatura 1; „powtórzone alternatives.source” 3 zamiast 1 — do obserwacji). Nowe języki: EN 8/9, DE 4/6, ES 5/6 bez uwag, 2,75–3,14 opcji na słowo; dwie „pierwsza opcja” w DE to artykuł/dopisek w poprawnej odpowiedzi (`die Gurke`, `dworzec kolejowy`), nie błąd.

Reguły promptu (v0.3.1–v0.3.6, krótki prompt w roli „tutora”: *jak powiedzieć X po …*, potem pola; reguły zależne od kierunku wybiera kod):
- **Kolejność opcji:** (1) wejście o kilku sensach, bez kontekstu → sensy od najbardziej do najmniej prawdopodobnego („kasa”: kasa w sklepie, potem pieniądze); wejście z nazwanym sensem („kasa w sensie pieniądze”, „zamek w bluzie”) → tylko ten sens, słowa kontekstu poza `source_normalized` i `translation`. (2) W obrębie sensu: neutralnie, potocznie, slang, formalnie; wejście potoczne zaczyna od odpowiednika potocznego (przykład w promptcie: „hajs” → `бабки`, żeby „kasa” nie miała dwóch różnych pierwszych opcji).
- Lista/para („przyloty / odloty”) → zachowaj dosłownie, tłumacz każdy element, ten sam separator. Forma zostaje (słowo → słowo, zdanie → zdanie).
- Wszystkie objaśnienia wyłącznie po polsku (język bazowy), słowa obce tylko jako omawiane terminy; bez akcentów (aplikacja usuwa U+0301 ze wszystkich pól). Bez wymowy / transkrypcji (autor jej nie potrzebuje).
- Kierunek obcy → bazowy: `translation` (pole bazowe, nie jest szukane przy duplikatach) może mieć do 3 bliskich równoważników po przecinku („świetnie, fajnie, super”). Bazowy → obcy: jeden termin (pole obce służy do duplikatów).
- `source_normalized` dla języka bazowego z wieloznacznym terminem: dopisek po przecinku (`kasa, pieniądze`); dla obcego — czysty termin.
- `notes`: tylko gdy naprawdę przydatne (zwykle puste, limit 5); swobodne etykiety.

Przykłady referencyjne (PL ⇄ RU; przypadki testowe promptu i UI). Kolumna „Karta”: strona bazowa dostaje od v0.3.1 dopisek sensu, np. `zamek, w ubraniu`, `zamek, budowla`, `odloty, lotnisko`; kolumna „Ekran” to szkic z v0.3 — zakres opcji i przykładów wg reguł wyżej:

| Wejście | Kierunek | Karta | Ekran (skrót) |
|---|---|---|---|
| `zamek w bluzie` | PL → RU | `молния` · `zamek` | znaczenie, 2 przykłady, wariant `застёжка`, uwaga: `замок` to inne słowo |
| `zamek` | PL → RU | `замок` · `zamek` | znaczenie „do drzwi albo budowla”, warianty `молния`, `крепость`, uwaga: zАмок / замОк |
| `priwiet` | RU → PL | `привет` · `cześć` | `priwiet → привет`, znaczenie „nieformalne powitanie”, wariant `hej`, uwaga: formalnie `здравствуйте` |
| `odloty w sensie lotniska` | PL → RU | `вылеты` · `odloty` | znaczenie, 1 przykład, uwaga: na tablicach `Вылет / Прилёт` |
| `przyloty / odloty` | PL → RU | `прилёты / вылеты` · `przyloty / odloty` | znaczenie, bez przykładów, note j.w. |
| `Gdzie jest najbliższa apteka?` | PL → RU | `Где ближайшая аптека?` · zdanie PL | tylko tłumaczenie + uwaga: pomijanie „быть” w czasie teraźniejszym |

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
| Udostępnienie znajomym | Apple Developer Program + TestFlight (autor założy konto, gdy będzie potrzebne) — [#5](https://github.com/mkrajew/anki-translator/issues/5) |

## 9. Poza zakresem (MVP)

Nauka/powtórki w aplikacji, edycja i usuwanie istniejących notatek, media, Android, synchronizacja protokołem `/sync`, typy cloze, akcenty.

## 10. Decyzje

| # | Temat | Decyzja |
|---|---|---|
| D1 | Typy notatek różnych użytkowników | Profile z mapowaniem pól (F2) |
| D2 | Zawartość karty | To, co przetłumaczono: słowo / zwrot / 1–2 zdania |
| D3 | Języki | Dowolne: język bazowy konfigurowalny (domyślnie PL), język obcy wybierany na ekranie tłumacza z listy wszystkich języków ISO 639-1 (`Language.all` = dotychczasowa krótka lista na początku + reszta z `Locale`), niezależnie od profili; profil tylko dobiera talię i pola dla wybranego języka (v0.4) |
| D4 | Klucz OpenAI | Własny klucz każdego użytkownika, Keychain, bez serwera |
| D5 | Kierunek tłumaczenia | Ręczny (przycisk zamiany). Automatyczny **odłożony** decyzją autora (2026-12-20): wymagałby przebudowy promptu na dwa kierunki naraz (pole `input_language`), co ryzykuje jakość małego modelu, a prompt był długo dopracowywany (v0.3.1–v0.3.6). Wariant na później: wykrywanie w aplikacji — po piśmie (np. cyrylica ≠ język bazowy) i przez `NaturalLanguage` — bez zmiany promptu |
| D6 | Duplikaty | MVP: normalizacja + search; „inteligentne” później |
| D7 | Projekt Xcode | Natywny (kreator Xcode, foldery synchronizowane) + lokalny Swift Package; bez XcodeGen/Tuist |
| D8 | Klient AnkiWeb | Własny w Swift; referencja `htlin222` (MIT); bez kodu z `ikna` (AGPL) |
| D9 | Modele Claude | Domyślnie Sonnet; Opus tylko do projektu UI i trudnego debugowania |
| D10 | UI | Opcja A (natywny iOS: systemowa czcionka, szare tło grupowane, białe karty, systemowy niebieski #0064D2); wynik na tym samym ekranie co tłumacz; [makieta](https://claude.ai/artifact/RMtTKRns1TaLCCgirzhAiw) |
| D11 | Model OpenAI | Responses API + Structured Outputs; domyślnie `gpt-6-luna`, `reasoning.effort: none`; model i rozumowanie wybierane z list w ustawieniach (v0.3.2): Luna (domyślny), Terra, Sol, Astra; Sol i Astra nie mają `none` (minimum `low`) — aplikacja dobiera najniższe dopuszczalne, a preferencję zostawia na później. Pomiar (17 słów, 2026-12-20): Luna karta po 0,4–0,6 s i ułamek grosza za zapytanie; Terra karta po 1,1–1,5 s, całość 2,5–4,5 s, ok. 1 gr, bogatsze listy; Sol 5 s / ok. 2 gr; Astra 8 s / ok. 8 gr. Prosty prompt „jak powiedzieć X” wypadł gorzej niż obecny (kontekst na karcie, zła kolejność rejestru, brak uwag) |
| D12 | Zawartość odpowiedzi | Ekran: znaczenie, przykłady, warianty z opisem, swobodne uwagi — model sam wybiera, co warto powiedzieć (pomijane, gdy nic nie wnoszą); karta: tylko termin + tłumaczenie; streaming (§6.1) |
| D13 | Historia (v0.5) | SwiftData (`HistoryRecord`), wynik jako JSON (`Translation`) — otwarcie bez zapytania; zapis po zakończeniu strumienia; klucz = języki + kierunek + znormalizowane wejście; limit 500. Wybrana i dodana opcja zapisywane jako wartość (`Alternative` w JSON), nie numer: kolejna odpowiedź na to samo wejście może mieć inną listę. Nowe pola są opcjonalne (lekka migracja SwiftData, bez `VersionedSchema`). Lokalnie; **usuwana razem z profilami przy wylogowaniu** (arkusz „Wylogować?” podaje liczbę profili i wpisów) |
| D14 | Wymowa (v0.5) | `AVSpeechSynthesizer` w aplikacji (nie w `AnkiCore`); wybór głosu i tekstów wydzielony (`VoiceChooser`, `SpeechController` + protokół `SpeechSynthesizing`) i testowany z atrapą. Bez TTS z OpenAI (koszt, sieć) |
| D15 | Share Extension i wspólne dane (v0.6) | Wariant A: rozszerzenie tłumaczy samo (OpenAI + AnkiWeb z okienka), bez przekazywania tekstu do aplikacji. Dane wspólne: Keychain w grupie `<team>.com.mkrajew.AnkiTranslator.shared`, `UserDefaults` i SwiftData w App Group `group.com.mkrajew.AnkiTranslator`; ten sam kod widoków i view-modeli (folder `Shared/`, dwa targety). Migracja ze starych miejsc tylko w aplikacji (rozszerzenie nie widzi starej grupy Keychain i nie tworzy bazy, żeby nie zasłonić starej; błąd przeniesienia bazy = aplikacja zostaje przy starej do następnego uruchomienia) — do czasu pierwszego uruchomienia aplikacji po aktualizacji rozszerzenie pokaże „Otwórz aplikację”. Sesja AnkiWeb w Keychain jest wspólna, więc odświeżenie sesji w rozszerzeniu jest widoczne w aplikacji. Profile tworzy się tylko w aplikacji |

## 11. Roadmapa

| Faza | Zakres | Wynik |
|---|---|---|
| 0. Setup ✅ | Prywatne repo GitHub, projekt Xcode, `AnkiCore`, `CLAUDE.md`, agenci | Pusta aplikacja w symulatorze |
| 1. Test AnkiWeb ✅ | Login / search / add na `_tmp_test` (skrypt z `htlin222`) | Zweryfikowany protokół, limity |
| 2. UI/UX ✅ | Makieta ekranów: tłumacz, wynik, ustawienia/profile, pierwsze uruchomienie — [makieta](https://claude.ai/artifact/RMtTKRns1TaLCCgirzhAiw) | Zaakceptowany wygląd |
| 3. Logika ✅ | `ProtoWire`, `AnkiWebClient`, `DuplicateDetector`, `TranslationService`, `KeychainStore` + testy (`swift test`, bez sieci) | Logika bez UI |
| 4. MVP ✅ | UI SwiftUI + integracja ([instalacja](INSTALL.md), [architektura UI](#12-ui-faza-4)) | **v0.1 na iPhonie** |
| 5. Iteracje ✅ | v0.2–v1.0 (plan niżej, wszystko wydane). Dalsze pomysły: [GitHub Issues](https://github.com/mkrajew/anki-translator/issues) | Kolejne wersje ([wydania](#wydania)) |

### Plan fazy 5 (uzgodniony 2026-12-20)

Źródło: backlog z testów v0.1 + uwagi autora (U1–U10). Każda wersja: `swift test` → build → `code-reviewer` → commit → instalacja na iPhonie → test autora → **OK autora przed następną wersją**.

| Wersja | Zakres | Uwagi autora |
|---|---|---|
| v0.2 ✅ | Poprawki: „Nowe tłumaczenie” zawsze, zapis sesji AnkiWeb, walidacja klucza OpenAI | U7 + backlog |
| v0.3 ✅ | Nowa odpowiedź modelu: kontekst, opis, przykłady, opisane warianty, streaming; poprawki v0.3.1–v0.3.6 | U5, U6, U10 (U9) |
| v0.4 ✅ | Dowolny język docelowy (4.1 ✅); automatyczny kierunek (4.2) **odłożony** | U3 (U4 odłożone) |
| ikona ✅ | Ikona aplikacji — wydana w v0.3.1 (dawne „v0.5”; numer v0.5 jest teraz historią i wymową) | U1 |
| v0.5 ✅ | Historia tłumaczeń + wymowa (TTS) — z listy „Później” | — |
| talie i profile ✅ | Nowa talia (6.2) i profile a konto (6.1) wydane w v0.4.1–v0.4.2 | U2 + backlog |
| v0.6 ✅ | Share Extension (wariant A): tłumaczenie w okienku „Udostępnij”, wspólne dane aplikacji i rozszerzenia | decyzja autora |
| v0.7 ✅ | Dopracowanie ekranu tłumaczenia (uwagi z testów na iPhonie): kolejne warianty, dolny przycisk, edycja notatki, pole wpisywania, motyw | uwagi autora |
| v0.8 ✅ | Styl Modern (obok Basic), właściwy wariant w historii, interfejs PL/EN wg języka bazowego, domyślny język bazowy z iPhone’a | uwagi autora |
| v1.0 ✅ | Pierwsza pełna wersja: ekran wyboru modelu, okno wylogowania | uwagi autora |

### Wydania

Tagi z adnotacją + [GitHub Releases](https://github.com/mkrajew/anki-translator/releases) (bez binariów — instalacja przez Xcode, [INSTALL.md](INSTALL.md)). Numeracja: `v0.N.P`; ikona weszła do linii v0.3.x, więc plan v0.4 i v0.6 bez zmian.

| Tag | Commit | Zawartość |
|---|---|---|
| v0.1.0 | `90e18bc` | MVP (faza 4) |
| v0.2.0 | `2d3c275` | Sesja AnkiWeb, walidacja klucza, ✕ |
| v0.3.0 | `411c31f` | Kontrakt v2, streaming, nowy ekran wyniku, prompt v2.1 |
| v0.3.1 | `11d85c3` | Odpowiedź jak z czatu, ikona „Stos” |
| v0.3.2 | `24273b4` | Źródło karty per opcja, wybór modelu i rozumowania |
| v0.3.3 | `638e7b7` | Precyzyjny tekst źródłowy opcji, tytuły inline |
| v0.3.4 | `e10a53b` | Glosa po przecinku zamiast nawiasów |
| v0.3.5 | `9acdd22` | Stabilna lista opcji, wybór rozwija w miejscu |
| v0.3.6 | `bc93354` | Poprawki integracji OpenAI, prompt bez sprzeczności, ewaluacja na żywo |
| v0.4.0 | `4cb0562` | Dowolny język docelowy, profil po języku, tłumaczenie bez profilu |
| v0.4.1 | `e0985cc` | Nowa talia z edytora profilu (6.2) |
| v0.4.2 | `9bb4aa4` | Wylogowanie usuwa profile (6.1, uproszczone) |
| v0.5.0 | `91778de` | Historia tłumaczeń, wymowa (TTS), wylogowanie usuwa też historię |
| v0.6.0 | `2ea98ad` | Share Extension: tłumaczenie w okienku „Udostępnij”, wspólne dane (App Group, Keychain) |
| v0.6.1 | `bb2b50b` | Poprawny zapis obcego wejścia na karcie źródła, w edycji i w historii |
| v0.7.0 | `bd24957` | Dopracowany ekran tłumaczenia: kolejne warianty, nowy dolny przycisk, pola notatki od razu edytowalne, ✕ w polu, zwykły Enter, motyw, ptaszek na liście języków |
| v0.8.0 | `5edbba0` | Styl Modern, historia z dodanym/wybranym wariantem, interfejs po angielsku, język bazowy nowej instalacji z języka iPhone’a |
| v1.0.0 | `f70a6fb` | Pierwsza pełna wersja: ekran wyboru modelu (nazwy, koszt, czas), nowe okno wylogowania |
| v1.0.1 | `5c34969` | Podpowiedzi przy pierwszym uruchomieniu (konto AnkiWeb, klucz OpenAI i koszt, typ notatki) |

Bez zmian w kodzie: **U8** (najpierw tłumaczenie, potem duplikat) — tak już działa; **U9** (karta typu „przyloty / odloty”) — działa (pola edytowalne); w v0.3 jako przypadek testowy promptu.

#### v0.2 — poprawki z testów ✅

| # | Zadanie | Szczegóły | Testy / weryfikacja |
|---|---|---|---|
| 2.1 | „Nowe tłumaczenie” w każdym stanie wyniku (U7) | Przycisk ✕ na karcie źródła (obok „edytuj”) — czyści wejście i wynik, fokus na pole, klawiatura. Dotychczasowy przycisk „Nowe tłumaczenie” po dodaniu zostaje | Test VM: `startNewTranslation()` z wyniku przed dodaniem; ręcznie na iPhonie |
| 2.2 | Zapis sesji AnkiWeb (`AnkiCore`) | `AnkiWebClient`: powiadomienie o zmianie sesji (closure `onSessionChange`) po logowaniu i po odświeżeniu ciasteczek; bez zależności od Keychain | Fake transport: start z zapisaną sesją → 0 zapytań logowania; 403 → logowanie → ponowienie → powiadomienie z nową sesją |
| 2.3 | Zapis sesji AnkiWeb (aplikacja) | `AppEnvironment`: odczyt `ankiweb.session` (JSON `AnkiWebSession`) przy tworzeniu klienta; zapis w `onSessionChange` i po `signIn`; nieczytelny zapis → ignoruj, zwykłe logowanie. Usuwanie przy wylogowaniu — już jest | Testy `AppEnvironment` z `SecretStore` w pamięci |
| ~~2.4~~ | ~~Czas życia sesji~~ — **skreślone** (decyzja autora 2026-12-21): niepotrzebne, wygasła sesja → automatyczne ponowne logowanie (v0.2) | — | — |
| 2.5 | Walidacja klucza OpenAI | Przy zapisie: próbne tłumaczenie słowa z krótkiej listy. 401 → „Nieprawidłowy klucz”, klucz niezapisany; brak sieci / 429 → zapis z informacją „nie sprawdzono”. Sprawdza też nazwę modelu | Testy VM z atrapą tłumacza (OK / 401 / brak sieci) |
| 2.6 | Dokumentacja | §12 „Ograniczenia v0.1”: usunąć rozwiązane punkty | — |

Wynik: **v0.2 na iPhonie**.

#### v0.3 — nowa odpowiedź modelu ✅

Zmienia F1 → decyzja D12. Kontrakt v2, reguły i przykłady referencyjne: **§6.1** (zaakceptowane 2026-12-20).

| # | Zadanie | Szczegóły | Testy / weryfikacja |
|---|---|---|---|
| 3.1 ✅ | Kontrakt v2 | §6.1 | Zaakceptowany przez autora 2026-12-20 |
| 3.2 ✅ | `AnkiCore`: model i parser v2 | `Translation` + `Alternative {text, meaning}`, `Example`; przycięcie list jak dziś | Testy dekodowania na zapisanych odpowiedziach (fixtures) |
| 3.3 ✅ | `AnkiCore`: streaming | Responses API `stream: true` (SSE) → `AsyncThrowingStream` częściowych wyników; parser niekompletnego JSON. Nagranie prawdziwej odpowiedzi SSE do fixture — 1 zapytanie kluczem autora, **za zgodą** | Testy na fixture SSE: kolejne stany częściowe, błąd w trakcie, `incomplete` |
| 3.4 ✅ | UI wyniku | Tłumaczenie + `meaning` od razu; pod spodem przykłady, warianty z opisem (dotknięcie = zamiana, jak dziś), `notes` (nagłówek od modelu + tekst). Podgląd notatki bez zmian (2 pola). Sprawdzenie duplikatu startuje, gdy `source_normalized` + `translation` są kompletne, nie po końcu strumienia | Testy VM ze strumieniem z atrapy; ręcznie: przykłady referencyjne z §6.1 |
| 3.5 ✅ | Dokumentacja | §6.1 (zmiany po implementacji), §12 | — |

Ryzyka: dłuższa odpowiedź = większy koszt (nadal grosze na zapytanie) i czas do pełnego opisu — łagodzi streaming.

#### v0.4 — języki (automatyczny kierunek odłożony)

| # | Zadanie | Szczegóły | Testy / weryfikacja |
|---|---|---|---|
| 4.1 ✅ | Dowolny język docelowy (U3) | Wybór języka niezależny od profili: pasek „PL ⇄ [język]”, lista wszystkich języków (`Locale`), ostatnio używane na górze. Profil dobierany po języku; kilka profili dla języka → wybór; brak profilu → tłumaczenie działa, zamiast „Dodaj do Anki” informacja „Brak profilu dla X” + skrót do utworzenia | Testy VM: z profilem / bez / dwa profile |
| 4.2 ⏸ odłożone | Automatyczny kierunek (U4) — decyzja autora: kierunek zostaje ręczny, prompt bez przebudowy (D5). Pierwotny pomysł: pole schematu `input_language: "base" \| "target"`. Pismo wejścia inne niż języka bazowego (np. cyrylica) → kierunek pewny; to samo pismo → decyduje model (zapis fonetyczny: `dom` = „dom” czy `дом`). Wykryty kierunek widoczny; dotknięcie = odwróć i przetłumacz ponownie. Ręczna zamiana zostaje | Testy heurystyki pisma (`AnkiCore`); ręcznie: `dom`, `priwiet`, `привет`, `cześć` |
| 4.3 ✅ | Dokumentacja | F1, D3, D5, §11, §12 | — |

#### v0.5 — historia i wymowa

Decyzje: historia zapisuje tylko **udane, zakończone** tłumaczenia (nie przerwane, nie błędne); wpis zawiera pełny wynik, więc otwarcie z historii **nie wysyła zapytania do OpenAI**; powtórzone wejście (te same języki i kierunek) aktualizuje wpis; limit 500 wpisów (najstarsze usuwane). Wymowa: systemowa (`AVSpeechSynthesizer`), tylko tekst w języku obcym, bez głosu dla języka → przycisk ukryty.

| # | Zadanie | Szczegóły | Testy / weryfikacja |
|---|---|---|---|
| 7.1 ✅ | Model historii | `HistoryRecord` (SwiftData: klucz, wejście, języki, kierunek, `Translation` jako JSON, data, „dodano do Anki”); `HistoryStore` (zapis/aktualizacja, `markAdded`, usuwanie, czyszczenie, limit 500); wyszukiwanie po wejściu i tłumaczeniach | Testy `HistoryStore` na SwiftData w pamięci: zapis, powtórka, limit, usuwanie, wyszukiwanie |
| 7.2 ✅ | Zapis z tłumacza | `TranslatorViewModel`: zapis po zakończeniu strumienia (nie po błędzie / przerwaniu / resecie); `markAdded` po dodaniu karty; `open(entry:profile:)` pokazuje wynik bez zapytania, z kontrolą duplikatu i profilem po języku | Testy VM: zapis po sukcesie, brak po błędzie i resecie, otwarcie bez zapytania, dodanie z historii |
| 7.3 ✅ | Ekran historii | Przycisk w pasku narzędzi tłumacza → lista (najnowsze na górze, wyszukiwanie, usuwanie przesunięciem, „Wyczyść historię” z potwierdzeniem); dotknięcie otwiera wynik | Ręcznie na iPhonie |
| 7.4 ✅ | Logika wymowy | `SpeechController` (`@Observable`) + protokół `SpeechSynthesizing`; wybór głosu (`VoiceChooser`: najwyższa jakość dla języka), wybór tekstów do czytania; ponowne dotknięcie zatrzymuje, nowe zastępuje poprzednie | Testy z atrapą syntezatora: start / stop / zastąpienie / brak głosu |
| 7.5 ✅ | Przyciski głośnika | Przy opcjach (gdy cel to język obcy), przykładach i terminie źródłowym (gdy źródło to język obcy); ukryte bez głosu; zatrzymanie przy resecie wyniku | Ręcznie na iPhonie (symulator bez głosów) |
| 7.6 ✅ | Dokumentacja | F1/F6, D13–D14, §11, §12, README, wydanie | — |

#### Ikona ✅ (dawne „v0.5”, wydana w v0.3.1)

| # | Zadanie | Szczegóły |
|---|---|---|
| 5.1 | Koncepcje | 2–3 projekty do wyboru (podgląd w artefakcie) |
| 5.2 | Warstwy | Wybrany projekt jako warstwy SVG/PNG → autor składa ikonę Liquid Glass w Icon Composer → plik `.icon` w projekcie (możliwa minimalna zmiana ustawień projektu + `xcprojformatter`) |

#### v0.6 — Share Extension (wariant A) ✅

Zaznaczasz tekst (Safari, inna aplikacja) → Udostępnij → Anki Translator → **tłumaczenie w okienku rozszerzenia**, bez otwierania aplikacji; stamtąd „Dodaj do Anki”. Wspólne: Keychain, profile, ustawienia, historia. Wydane jako v0.6.0 (przetestowane przez autora na iPhonie: Wiadomości, Safari, Notatki).

| # | Zadanie | Szczegóły | Testy / weryfikacja |
|---|---|---|---|
| 8.0 ✅ | Krok 0: podpis | Target `AnkiTranslatorShare` + App Group `group.com.mkrajew.AnkiTranslator` + grupa Keychain `<team>.com.mkrajew.AnkiTranslator.shared` (`Config/*.entitlements`, `Config/Share-Info.plist`); build `generic/platform=iOS` z `-allowProvisioningUpdates`. **Wynik:** darmowe konto (zespół `D29QBPLP69`) dostaje profile z obiema capabilities dla aplikacji i rozszerzenia (iPhone autora zarejestrowany, ważność 7 dni jak dotąd) | Build + `codesign -d --entitlements` |
| 8.1 ✅ | Wspólny kod | Folder `AnkiTranslator/Shared/` należy do obu targetów (model, `TranslatorViewModel`, `ResultSections`, `Components`, `LanguagePickerView`, katalog tekstów); części ekranu tłumacza wyciągnięte do `TranslatorParts.swift` (`DirectionCard`, `DeckMenu`, `NoProfileChip`, `TranslatorActionButton`) — aplikacja i rozszerzenie używają tych samych widoków | Build obu targetów |
| 8.2 ✅ | Wspólne dane | `SharedData` / `SharedDataMigration` (`AnkiCore`): `UserDefaults` w grupie, baza SwiftData w kontenerze grupy (`AnkiTranslator.store`), Keychain z jawną grupą. Migracja przy starcie aplikacji (idempotentna, nic nie kasuje przed udaną kopią; stara baza zostaje jako kopia): ustawienia z `.standard`, baza z `default.store`, sekrety ze starej grupy (App ID) do wspólnej | `swift test`: ustawienia, pliki bazy (+ `-wal`), nadpisanie, sekrety (atrapa), błąd zapisu |
| 8.3 ✅ | Rozszerzenie | `ShareViewController` → `ShareView`: odbiór zwykłego tekstu (`SharedText`), link → komunikat, brak konta/klucza → „Otwórz aplikację, aby się zalogować”; tłumaczenie od razu (streaming), opcje, przykłady, uwagi, duplikat, „Dodaj do Anki”, wybór języka i talii, kierunek ręcznie (dotknięcie karty źródła → zamień → Przetłumacz), „Zamknij”; wpisy trafiają do historii | Testy `ShareModel`, `SharedText`, view-model z atrapami, wspólna baza dwoma kontenerami |
| 8.4 ✅ | Dokumentacja | F7, D15, §12, README, INSTALL | — |

Poza zakresem v0.6: tworzenie profili i logowanie w rozszerzeniu (tylko w aplikacji), automatyczny kierunek (D5), rozszerzenie dla samych linków.

#### Talie i profile ✅ (dawne „v0.6”, wydane w v0.4.1–v0.4.2)

| # | Zadanie | Szczegóły | Testy / weryfikacja |
|---|---|---|---|
| 6.1 ✅ | Profile a konto (decyzja autora, uproszczone) | Profile zawierają ID talii i typów notatek z jednego konta, więc **wylogowanie usuwa wszystkie profile** (bez zapamiętywania kont i bez nieaktywnych profili). Po „Wyloguj” arkusz „Wylogować?”: lista „Zostaną usunięte” (profile i od v0.5 historia, z liczbami), pod nią co zostaje (fiszki, klucz OpenAI) (przyciski „Wyloguj i usuń dane” / „Anuluj”; na ekranie konta samego opisu nie ma) (profil = lokalne ustawienie, fiszki w AnkiWeb nietknięte). Reset `selectedProfileID` i `onboardingCompleted` → po ponownym logowaniu onboarding pierwszego profilu | Testy: reset ustawień przy wylogowaniu, usunięcie rekordów (SwiftData w pamięci) |
| 6.2 ✅ | Nowa talia (U2) | W edytorze profilu: „Nowa talia…” → nazwa → `create-deck` → odświeżenie listy → wybór. Typ notatki: istniejący (AnkiWeb nie tworzy typów) | `AnkiCore`: testy na fixture (`createDeck`); w VM: utworzenie, istniejąca nazwa, błąd. Na żywo (Swift) jeszcze nie sprawdzone — tylko `_tmp_test`, usunięta po teście; sam endpoint zweryfikowany w fazie 1 |

#### Później (bez zmian)

Inteligentne duplikaty [#2](https://github.com/mkrajew/anki-translator/issues/2), kolejka offline [#3](https://github.com/mkrajew/anki-translator/issues/3), automatyczny kierunek [#4](https://github.com/mkrajew/anki-translator/issues/4), TestFlight [#5](https://github.com/mkrajew/anki-translator/issues/5), automatyczne tagi [#1](https://github.com/mkrajew/anki-translator/issues/1). (Historia i TTS — v0.5, Share Extension — v0.6.)

**Porządki techniczne (bez wpływu na użytkownika):** `TranslatorView` tworzy `TranslatorViewModel` w `init`, więc nowy (wyrzucany) egzemplarz powstaje przy każdym przeliczeniu widoku nadrzędnego — przenieść do `@State` z leniwą inicjalizacją albo do `AppEnvironment`, jak `SpeechController` (v0.5). Wyszukiwanie w historii: litery bez rozkładu na akcent mapowane ręcznie (`ł`, `đ`, `ø`) — inne (np. `ß`, `æ`) ewentualnie później.

## 12. UI (faza 4)

Kod: `AnkiTranslator/AnkiTranslator/` (tylko aplikacja), `AnkiTranslator/Shared/` (aplikacja + rozszerzenie), `AnkiTranslator/AnkiTranslatorShare/` (tylko rozszerzenie). Logika wspólna: `AnkiCore` (`FieldMapping`, `Language`, protokoły `AnkiNoteService` i `SecretStore`).

| Element | Realizacja |
|---|---|
| Routing startowy | `RootView`: brak konta AnkiWeb → login; brak klucza OpenAI → klucz; brak profili (przy pierwszym uruchomieniu) → pierwszy profil; w przeciwnym razie tłumacz. Stan wynika z Keychain i SwiftData, nie z osobnego „kroku” |
| Dane | Profile: SwiftData (`ProfileRecord` → wartość `LanguageProfile`); sekrety: Keychain; ustawienia (język bazowy, model, wybrany profil, motyw): `UserDefaults` (`AppSettings`) |
| Motyw (v0.7) | `AppSettings.appearance` (`Appearance`: systemowy / jasny / ciemny) → `preferredColorScheme` w `RootView` i w korzeniu rozszerzenia |
| Dolny przycisk (v0.7) | `TranslatorActionButton`: duży `.glassProminent` (`controlSize(.large)`) w `safeAreaInset` bez tła paska; jeden przycisk na stany (Przetłumacz / Dodaj do Anki / Dodaj mimo to / Nowe tłumaczenie) — zmienia napis i kolor zamiast podmiany widoku. Gdy można dodać: obok okrągły szary „Nowe tłumaczenie” (ikona). Po dodaniu: tylko „Nowe tłumaczenie” na całą szerokość |
| Pole wpisywania (v0.7) | Wielowierszowe `TextField` (zawija tekst), zwykły Return (nowa linia — `.onSubmit` nie działa w polu wielowierszowym); ✕ (`ClearInputButton`) czyści tekst |
| View-modele (`@Observable`) | `AccountViewModel` (login, klucz), `ProfileEditorViewModel` (listy z AnkiWeb, mapowanie), `TranslatorViewModel` (tłumaczenie, duplikaty, dodanie); zależą od `AppServices` → atrapy w testach |
| Ekran tłumacza | Wynik na tym samym ekranie: pole wejściowe zastępuje kompaktowa karta źródła (dotknięcie = edycja), pod nią karta tłumaczenia (tłumaczenie, `meaning`, alternatywy z opisem), status duplikatu, notatka (2 pola edytowalne od razu, ponowne sprawdzenie duplikatu po wyjściu z pola), karta „Przykłady” i karta uwag (nagłówek `label` od modelu + tekst). Puste sekcje są ukryte |
| Streaming | `TranslatorViewModel.translate` czyta `translateStream`: wynik pojawia się, gdy pola karty są kompletne (do tego czasu spinner na przycisku); wtedy startuje sprawdzenie duplikatu (osobne zadanie, nie czeka na koniec strumienia), a reszta opisu dopisuje się z animacją. Pod tłumaczeniem spinner do końca strumienia. Reset (✕, edycja źródła, zmiana profilu) w trakcie odrzuca resztę i zrywa żądanie. Błąd po polach karty: wynik zostaje, baner „Nie udało się pobrać pełnego opisu.” |
| Opcje | Jedna lista w karcie tłumaczenia: pierwsza opcja modelu i alternatywy w stałej kolejności (`Translation.options`). Wybrana opcja jest rozwinięta (duże słowo, pełny opis, znacznik), pozostałe zwinięte (słowo + jedna linia opisu). Dotknięcie przesuwa tylko zaznaczenie (`Result.selectedIndex`), lista się nie zmienia; pole obce i bazowe notatki oraz sprawdzenie duplikatu podążają za wyborem (tekst źródłowy z `source` opcji, a gdy pusty — wspólny `source_normalized`). Nieaktywne do końca strumienia (lista jeszcze rośnie) i po dodaniu
| Język obcy | `TranslatorViewModel.foreignLanguage` (zapamiętany w `AppSettings.foreignLanguageCode`, ostatnie: `recentLanguageCodes`, 5 sztuk); wybór: pasek „PL ⇄ [język]” → `LanguagePickerView` (ostatnie, wszystkie języki wg nazwy, wyszukiwanie; `Language.picker`). Zmiana języka czyści wynik, zostawia tekst. Po aktualizacji z v0.3 język pochodzi z wybranego wcześniej profilu. `canTranslate` nie wymaga profilu; `Result.profile` jest opcjonalny: bez profilu brak sprawdzania duplikatów, notatki i „Dodaj do Anki” — jest baner „Brak profilu dla języka” + „Utwórz profil” (`attachProfile` dołącza nowy profil do widocznego wyniku) |
| Nowa talia | Edytor profilu: „Nowa talia…” → alert z nazwą → `AnkiWebClient.createDeck(name:)` (`POST ankiweb.net/svc/decks/create-deck`, odpowiedź pusta → ID z `get-info-for-adding`; `::` tworzy podtalię; istniejąca nazwa zwraca tę talię) → talia trafia na listę i jest wybrana. Typ notatki: istniejący |
| Duplikat | Po zmianie opcji lub edycji notatki poprzedni status zostaje na ekranie do końca sprawdzenia (`isCheckingDuplicates` blokuje dodanie), przycisk dodawania to jeden widok (pomarańczowy „Dodaj mimo to” dla duplikatu), zmiana statusu animowana — bez migotania. 1 zapytanie `findDuplicates` (pole obce, talia profilu). Błąd sprawdzenia (np. 429) nie blokuje dodania — status „Nie sprawdzono duplikatów” |
| Pola notatki | `FieldMapping.values(foreign:translation:)`; kierunek PL→RU: pole obce = tłumaczenie, pole tłumaczenia = tekst znormalizowany; RU→PL odwrotnie |
| Sesja AnkiWeb | Ciasteczka (JSON `AnkiWebSession`) w Keychain (`ankiweb.session`); `AnkiWebClient.onSessionChange` zapisuje je po logowaniu i zmianie ciasteczek; start bez logowania; 403 → automatyczne logowanie hasłem i zapis nowej sesji; wylogowanie usuwa sesję |
| Klucz OpenAI | Zapis poprzedzony próbnym tłumaczeniem (losowe słowo z krótkiej listy): 401 → „Nieprawidłowy klucz”, nie zapisuje; brak sieci / 429 / inny błąd → zapis + „nie udało się sprawdzić”; 400/404 → zapis + informacja o odrzuconym modelu |
| Model i rozumowanie | Jeden wiersz w ustawieniach → ekran `ModelSettingsView`: modele z pełną nazwą, opisem, czasem i orientacyjnym kosztem 100 tłumaczeń (najniższe rozumowanie), niżej poziom rozumowania; koszt wyższych poziomów niemierzony, więc tylko opisany słownie. Kwoty z pomiaru w D11 i cennika OpenAI (2026-12-23), wpisane w `ModelInfo` — przy zmianie cen poprawić ręcznie (`OpenAIModels` w `AnkiCore`: modele i dopuszczalne `reasoning.effort`). Wartość spoza listy (wpisana ręcznie w starszej wersji) zostaje jako dodatkowa pozycja i nie dostaje `effort`. Przy zmianie modelu wybór rozumowania jest korygowany do dopuszczalnego (zapamiętana preferencja wraca po powrocie na model z `none`) |
| Błędy | `ErrorMessage` — polskie komunikaty (brak sieci, zły login, zły klucz, 429 AnkiWeb/OpenAI, błąd tłumaczenia) |
| Teksty | `Localizable.xcstrings`, język źródłowy `pl` (klucz = polski tekst), tłumaczenie `en`. Xcode z CLI nie uzupełnia katalogu — nowe teksty dodaje Xcode w IDE; **każdy nowy tekst potrzebuje `en`**. Teksty z samego rozszerzenia (`ShareView`) nie są wykrywane automatycznie — wpisywane ręcznie |
| Język interfejsu | `InterfaceLanguage` (`AnkiCore`) z języka bazowego. Widoki: `interfaceLanguage(_:)` na korzeniu aplikacji i rozszerzenia (`\.locale`), nazwy języków przez `localizedName(in: locale)`. Teksty poza widokami: `InterfaceLanguage.text(_:)` — nie `String(localized:)`, który bierze język iPhone’a |
| Historia | `HistoryStore` (SwiftData, `HistoryRecording` dla view-modelu): `TranslatorViewModel.history` zapisuje `HistoryEntry` po zakończeniu strumienia, `markSelected` po wyborze opcji, `markAdded` po dodaniu karty; `HistoryEntry.shownOption` / `opened` (`AnkiCore`) wybierają pokazywaną opcję; `open(_:using:)` pokazuje wpis bez zapytania. `HistoryView` (`@Query`, wyszukiwanie, usuwanie, czyszczenie) otwierany z paska narzędzi; `TranslatorView.openFromHistory` ustawia język i profil |
| Wymowa | `SpeechController` (`@Observable`, w środowisku widoku wyniku) + `SystemSpeechSynthesizer`; `SpeakButton` w `ResultSections`; sesja audio `.playback` / `.spokenAudio` (działa przy wyciszeniu dzwonka), `duckOthers` |
| Share Extension (v0.6) | `AnkiTranslatorShare` (`com.apple.share-services`, reguła: tekst `public.plain-text`): `ShareViewController` hostuje `ShareView`; `ShareModel` (stan: ładowanie / gotowe / problem) wkłada tekst do `TranslatorViewModel`, tłumaczenie startuje od razu. Ekran składa te same widoki co aplikacja (`DirectionCard`, `DeckMenu`, `ResultSections`, `TranslatorActionButton`). `NoProfileChip` bez akcji (profile tylko w aplikacji). Baza i ustawienia z kontenera grupy (`SharedStorage`) |
| Tryb testowy | `-FakeServices` (tylko Debug): atrapy AnkiWeb/OpenAI w pamięci, do przejścia UI bez kont |

### Style: Basic i Modern

Dwa wyglądy tej samej aplikacji: wspólny view-model, dane i historia. Odrzucone warianty (Zakreślacz, Talia) są w historii gita (gałąź `warianty-wygladu`, do commita `829492e`).

| Element | Realizacja |
|---|---|
| Przełącznik | Ustawienia → Wygląd → „Styl”: Basic (domyślny, wygląd v0.7) / Modern; `AppSettings.look` → środowisko `\.look`. Zmiana działa od razu i zachowuje wynik na ekranie |
| Zakres Modern | Tłumacz, wynik, historia, ustawienia. Logowanie i wybór języka: wspólne; rozszerzenie Udostępnij: zawsze Basic |
| Kod | `AnkiTranslator/AnkiTranslator/Looks/`: `ModernTranslator`, `MarkedText`, `LookHistory`, `LookSupport` (kolory, status, formularze). `TranslatorView` wybiera ekran i trzyma akcje (`TranslatorScreenContext`) |
| Zakreślenie | `MarkedText` (`TextRenderer`) = trafia na kartę: wybrana opcja, pole fiszki, wpis w historii |
| Wpisywanie | Cały ekran jest polem tekstowym, stały rozmiar tekstu |
| Wynik | Szare tło: zapytanie na tle, blok odpowiedzi, blok fiszki z wyborem talii w nagłówku, pod nią status („Nowe”, duplikat, „Dodano”). Zmiana talii zostawia tłumaczenie i ponawia sprawdzenie duplikatu (`changeProfile`, tylko Modern) |
| Rozmiar słowa | `DisplaySize` (`AnkiCore`) wg długości, potem `FittingFont`: najdłuższe słowo mieści się w wierszu; Dynamic Type do 1,35× |
| Ruch | Części wyniku wjeżdżają od dołu (`SlideIn`), przy wyjściu zjeżdżają (`SlideDown`): ołówek — zapytanie przechodzi w pole edycji, nowe tłumaczenie — odpływa do góry (`ResultExit`). Reduce Motion: tylko pojawianie się i znikanie |
| Podgląd bez kont | `-FakeServices -FakeReady -look modern` (Debug): konto, profile i historia z atrap; `-FakeInput spoko` od razu tłumaczy |

### Ograniczenia (stan v0.3)

- (v0.6) Rozszerzenie nie było uruchamiane na iPhonie przez agenta (telefon offline); sprawdzono podpis, osadzenie w `.app` i testy logiki. Limit pamięci rozszerzeń (ok. 120 MB) — nie mierzony; rozszerzenie nie ładuje niczego poza widokiem, bazą i syntezatorem mowy.
- (v0.6) Widok historii w działającej aplikacji nie odświeża się sam po zapisie z rozszerzenia, jeśli aplikacja była w tle — po ponownym otwarciu ekranu historii wpis jest widoczny.

- Przykłady nie zależą od wybranej opcji — model dobiera je tak, by używały różnych opcji z listy.
- Prompt v2 po poprawce (przykłady/alternatywy) nie był jeszcze sprawdzony na żywym API; przejście UI na iPhonie dla przykładów z §6.1 — do wykonania przez autora.
- Typ cloze rozpoznawany po nazwie (`Cloze`) — AnkiWeb nie podaje rodzaju typu.
- Zmiana pól typu notatki na AnkiWeb po zapisaniu profilu → edytuj profil (lista pól to migawka).
- Przejście UI w symulatorze nie zostało wykonane przez agenta (brak zgody użytkownika na dostęp do symulatora); pokrycie: testy view-modeli + test na żywo logiki (`AnkiCore`) na talii `_tmp_test`.
