# AnkiWeb — wyniki weryfikacji protokołu (faza 1)

Data: 2026-12-19 · narzędzie: `tools/ankiweb/probe.py` · konto autora · zapis tylko na talii `_tmp_test` (usunięta)

## 1. Co działa

| Operacja | Wynik |
|---|---|
| Login (2 kroki, 2 hosty) | ✅ |
| `get-info-for-adding` | ✅ talie, typy notatek, bieżąca talia/typ |
| `get-notetype-fields` | ✅ nazwy pól w kolejności |
| `add-or-update` (tryb add) | ✅ odpowiedź **pusta** — brak ID nowej notatki |
| `search` | ✅ z limitem (§2) |
| `get-note-info` | ✅ surowe wartości pól (z HTML) |
| `create-deck` / `remove-deck` | ✅ |

Dane konta autora (referencja do testów): typ notatki `Language` (id `1758517532785`), pola `Foreign`, `Polish`; talie `Русский`, `English`.

## 2. Ustalenia, które wpływają na implementację

| # | Ustalenie | Konsekwencja |
|---|---|---|
| W1 | **`search` zwraca max 100 notatek**, brak paginacji w żądaniu. Limit dotyczy liczby *wyników*, nie zakresu przeszukiwania — serwer przeszukuje całą talię. Zweryfikowane: talia `Русский` ma 155 notatek; notatki spoza pierwszej setki są znajdowane zapytaniem regex (3/3) | Duplikaty: zapytania celowane (zwracają 0–kilka wyników). Pełne pobranie talii (gdyby było potrzebne): kolejne zapytania z `-nid:<już pobrane id>` |
| W2 | **AnkiWeb przyjmuje dokładne duplikaty bez ostrzeżenia** | Sprawdzanie duplikatów w całości po stronie aplikacji |
| W3 | **Wyszukiwanie zwykłe rozróżnia wielkość liter poza ASCII** (`ЁЛКА`, `KIBICOWAĆ`, `привет*` → 0) | Nie używać zwykłego wyszukiwania tekstu do duplikatów |
| W4 | `"Pole:re:(?i)wzorzec"` — **case-insensitive, działa dla cyrylicy i PL** | Podstawowe zapytanie do duplikatów |
| W5 | `re:(?i)…` bez nazwy pola → 0 wyników | Zawsze podawać pole |
| W6 | `"Pole:tekst"` = dopasowanie **całego** pola (białe znaki/HTML psują) | Używać `*tekst*` lub regex |
| W7 | `nc:елка` znajduje `ёлка`, zwykłe `елка` nie | `ё/е`: w regex zamieniać na `[её]` |
| W8 | Wartości pól zawierają **HTML** (`<div>…</div>`, `&nbsp;`) | Normalizacja: usuwanie HTML przed porównaniem; przy dodawaniu escapować `& < >` |
| W9 | `joined_fields` = pola rozdzielone `" / "`, HTML usunięty, nadmiarowe spacje | Tylko do podglądu; dokładne wartości przez `get-note-info` |
| W10 | Błąd składni zapytania → HTTP 200 + pole `error` (2) w `SearchResponse` | Sprawdzać pole `error` |
| W11 | Brak ID po dodaniu (W1 tabeli §1) | Jeśli potrzebne — `search` po dodaniu |
| W12 | Pełne zapytanie `DuplicateDetector` (`(?is)`, `\b`, `.*`, `\p{M}*`, `[её]`) **zweryfikowane na żywo** 2026-12-19 na `Русский`: słowo, zdanie z `?`, pole `Polish`, wielkie litery (RU i PL) → trafienie; brak słowa i fragment słowa → 0 | Zapytanie działa jak zaprojektowane |
| W13 | **Limit zapytań: HTTP 429** po ~17 wyszukiwaniach w ~1 min (test na żywo, faza 3; równolegle mogła pytać inna sesja) | 1 zapytanie na sprawdzenie duplikatu; `AnkiWebError.rateLimited` → komunikat „spróbuj za chwilę” |
| W14 | Pola mogą mieć **spacje na brzegach** (`" путешествие "`) | Normalizacja przycina — porównanie działa |

## 3. Zapytanie do wykrywania duplikatów (MVP)

```
deck:"<talia>" ("<PoleObce>:re:(?i)<wzorzec>" OR "<PolePolskie>:re:(?i)<wzorzec>")
```

- `<wzorzec>`: znormalizowany tekst, znaki specjalne regex escapowane, `е`/`ё` → `[её]`.
- Kandydaci (≤100) → porównanie lokalne po normalizacji (W8).
- Nazwy talii/pól w cudzysłowie; `"` i `\` w nazwach escapować (dodatkowo `*`, `_`, w nazwie pola `:`).
- Implementacja (`DuplicateDetector`, faza 3): flagi `(?is)`, słowa z granicami `\b`, między słowami `.*`, po każdej literze `\p{M}*` (zapisane akcenty, np. `приве́т`) — np. `\bк\p{M}*а\p{M}*к\p{M}*\b.*\b…`. Celowo luźne (HTML/interpunkcja/nowe linie między słowami); decyduje porównanie lokalne pól z `joined_fields`.

## 4. Fixtures (`AnkiCore/Tests/AnkiCoreTests/Fixtures/`)

| Plik | Zawartość |
|---|---|
| `get-info-for-adding.bin` | Odpowiedź z kontem autora (3 talie, 10 typów notatek) |
| `get-notetype-fields.bin` | Pola typu `Language` |
| `search-tmp-deck.bin` | 3 notatki z `_tmp_test` (`ёлка`×2, zdanie RU/PL) |
| `add-or-update-response.bin` | Pusta odpowiedź (0 B) |

## 5. Do weryfikacji później

- Czas życia sesji (cookie JWT) — kiedy wraca 403.
- Zachowanie przy dodaniu z pustym polem wymaganym przez szablon (karta niegenerowana).
- Czy wystarcza domyślny User-Agent `URLSession` (teraz: UA przeglądarki z `anki.py`, z którym weryfikowano protokół).
