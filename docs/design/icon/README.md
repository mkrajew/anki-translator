# Ikona aplikacji (v0.5)

Kopia canvasu z koncepcjami ikony (artefakt „Anki Translator — koncepcje ikony”, https://claude.ai/artifact/N6i4w8JnVwFkaX6GWqR2Bx) — stan z 2026-12-20, rundy 1–8.

## Zawartość

| Ścieżka | Co |
|---|---|
| `concepts/canvas.json` | Układ canvasu: plansze (pozycje, tytuły), nagłówki rund |
| `concepts/*.dc.html` | Plansze; każda zawiera ikony jako inline SVG (viewBox 1024). Otwierają się w zwykłej przeglądarce |
| `concepts/r8/*.png` | Rendery gotowych ikon (runda 8) z `ictool` |
| `generators/gen*.py` | Skrypty generujące plansze rund 2–7 (Python 3, bez zależności). Runda 1 (`Main`, `Obrot`, `Iskra`, `Monogram`) i runda 8 pisane ręcznie |
| `generators/build_icons.py` | Buduje gotowe ikony `.icon` (patrz niżej) |
| `generators/glyph.swift` | Kontury liter A i 文 (bez fontów — własne rysunki), wklejone jako stałe do `build_icons.py` |

Skrypty odtwarzają pliki w `concepts/` bajt w bajt (sprawdzone). Uruchamiać po kolei, z dowolnego katalogu:

```bash
cd docs/design/icon/generators && for g in gen gen3 gen4 gen5 gen6 gen7; do python3 $g.py; done
```

Podglądy SVG do sprawdzenia lądują w `generators/_check/` (ignorowane przez git).

## Rundy

| Runda | Plansze | Uwagi autora |
|---|---|---|
| 1 — klasyczne | `Main` (Talia), `Obrot`, `Iskra`, `Monogram` | 3–4 odrzucone; 1–2 „oklepane”, Talia najlepsza |
| 2 — nowe kierunki | `Zagiecie`, `Rownosc`, `Soczewka`, `Ogonek` | Odrzucone: brak związku z tłumaczeniem |
| 3 — globus i alfabety | `Orbita`, `Mapa`, `Glob`, `Polkule` | Odrzucone: „wyglądają tanio” |
| 4 — w duchu Talii, premium | `Szron`, `Noc`, `Stos`, `Mowi` | Kierunek OK; Stos i Noc za ciemne |
| 5 — rozwinięcia | `SzronV`, `NocV`, `StosV`, `MowiV` | Paleta „błękit i cytryna”; ikony większe |
| 6 — większe, z akcentem | `Szron2`, `Talia2`, `Stos2`, `Mowi2` | Stos: jeden akcent |
| 7 — znak 文 i szklana karta | `Stos3`, `Mowi3` | Wybór trzech ikon |
| 8 — gotowe ikony Liquid Glass | `AppIcon8Stos`, `AppIcon8Talia`, `AppIcon8Fiszka` | — |

## Wybór autora (2026-12-20)

| Ikona | Plansza → wariant | Rola |
|---|---|---|
| Stos | `Stos3` → „Szkło i cytryna” | Główna ikona |
| Talia | `Talia2` → „Błękit z cytryną” | Alternatywna |
| Fiszka na talii | `Mowi3` → „Cytrynowa talia” | Alternatywna |

## Gotowe ikony (krok 5.2)

| Plik | Ikona | Warstwy (grupy, od góry) |
|---|---|---|
| `AnkiTranslator/AnkiTranslator/AppIcons/Stos.icon` | Stos — **główna** | Top (A, 文, karta) · Lemon · Glass |
| `AnkiTranslator/AnkiTranslator/AppIcons/Talia.icon` | Talia | Front (A, karta) · Back (文, karta) |
| `AnkiTranslator/AnkiTranslator/AppIcons/Fiszka.icon` | Fiszka na talii | Bubble (A, 文, dymek) · Lemon · Glass |

- Format Icon Composera: `icon.json` (gradient tła, grupy, ustawienia szkła) + płaskie SVG w `Assets/`. Cienie, połysk i wersje ciemna / tinted / przezroczysta dodaje system.
- Litery to krzywe (Icon Composer nie przyjmuje tekstu w SVG); kolor liter w ciemnym motywie: biały w Talii i Fiszce (karta robi się niebieska), bez zmian w Stosie.
- Odtworzenie: `python3 docs/design/icon/generators/build_icons.py` (nadpisuje `AppIcons/`). Ręczne poprawki w Icon Composerze zostaną nadpisane — po takiej poprawce nie uruchamiać skryptu albo przenieść zmianę do skryptu.
- Podgląd bez Xcode: `ictool` z Icon Composera, np. `"/Applications/Xcode.app/Contents/Applications/Icon Composer.app/Contents/Executables/ictool" Stos.icon --export-image --output-file stos.png --platform iOS --rendition Dark --width 1024 --height 1024 --scale 1`.

### Zmiana ikony głównej

Ustawienie `ASSETCATALOG_COMPILER_APPICON_NAME` w `AnkiTranslator.xcodeproj/project.xcproj` (target `AnkiTranslator`) = nazwa pliku bez `.icon`: `Stos`, `Talia` albo `Fiszka`. Do aplikacji trafia tylko wskazana ikona; pozostałe leżą w repo. W Xcode: target → Build Settings → *Primary App Icon Set Name*.
