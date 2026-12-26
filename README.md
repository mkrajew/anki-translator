<p align="center">
  <img src="docs/assets/icon.png" width="128" alt="Anki Translator icon">
</p>

<h1 align="center">Anki Translator</h1>

<p align="center">
  An iOS app that translates words, phrases and sentences with an LLM (OpenAI) and adds them as notes to your Anki decks through AnkiWeb.
</p>

<p align="center">
  <img src="docs/assets/screenshot-input.png" width="240" alt="Input: the Polish word “tłumaczenie”, direction Polish to English, deck English">
  &nbsp;
  <img src="docs/assets/screenshot-result.png" width="240" alt="Result: “translation” and other options with descriptions, a no-duplicate message and the “Add to Anki” button">
  &nbsp;
  <img src="docs/assets/screenshot-history.png" width="240" alt="History: English, French and Russian translations in both directions">
</p>
<p align="center"><sub>Input · result · history (Polish interface; English is also available)</sub></p>

Status: **v1.0.1** (installed through Xcode). Ideas for later: [Issues](https://github.com/mkrajew/anki-translator/issues).

## What it does

You type a word, a phrase or a sentence, optionally with context (e.g. “zamek w bluzie”: *zamek* can mean a castle, a lock or a zip, and *w bluzie*, “in a hoodie”, picks the zip). The app shows the translation with a chat-style description, checks whether you already have such a card, and adds a note to the chosen deck with one tap. Once Anki on your computer syncs, the cards are ready to study.

## Features

| Feature | Description |
|---|---|
| Translation with context | Context in the input helps pick the right meaning; it does not end up on the card |
| Options and examples | A list of possible translations with their meanings, usage examples and free-form notes from the model. Choosing an option changes the text on the card |
| Register and slang | The translation matches the register of the input (slang → slang); phonetic spelling (`priwiet`) is recognised and converted to the original alphabet |
| Streaming | The card fields appear first, the rest of the description fills in as the response arrives (Responses API, SSE) |
| Duplicate detection | Normalisation (case, HTML, punctuation, accents) + an AnkiWeb query before adding; a duplicate can still be added after confirmation |
| Field profiles | Profile = foreign language + deck + note type + field mapping; the app adapts to your existing note types (the mapping is suggested from field names) |
| History | Successful translations are stored locally (up to 500), with search, opening without a new OpenAI request and a mark on added cards; deleted on sign-out |
| Pronunciation | A speaker button next to foreign-language text (options, examples, source term), using the system voice; hidden when there is no voice for the language |
| Two styles | Basic (default) and Modern, switched in Settings → Appearance; the share sheet always uses Basic |
| Interface language | Polish or English, following the chosen base language (Polish → Polish, any other → English); changes at once. After installation the base language is the iPhone’s language |
| Model choice | A separate settings screen: four OpenAI models with their full names, the approximate cost of 100 translations and the time of one, with the reasoning level below |
| Secrets | The AnkiWeb password, session and OpenAI key are kept only in the Keychain; every user brings their own key, no server, no analytics |

## Stack

| Area | Choice |
|---|---|
| Platform | iOS 27, Xcode 27 (no support for older systems) |
| UI | SwiftUI, `@Observable`, `NavigationStack` |
| Language | Swift 6, strict concurrency, async/await |
| Data | SwiftData (profiles, history), Keychain (secrets) |
| Tests | Swift Testing |
| Third-party dependencies | none |

## Repository structure

Most documents in `docs/` are in Polish.

| Path | Contents |
|---|---|
| `AnkiTranslator/` | Xcode project: app, share extension, unit tests and UI tests |
| `AnkiCore/` | Local Swift Package with all non-UI logic: AnkiWeb client, translation (OpenAI), duplicates, Keychain |
| `docs/PROJECT.md` | Specification, decisions, roadmap |
| `docs/ANKIWEB.md` | Verified behaviour of the AnkiWeb API |
| `docs/INSTALL.md` | Installing on an iPhone |
| `docs/design/` | Icon design |
| `tools/ankiweb/` | Script for probing the live AnkiWeb API (developer tool) |

## Building and installing

You need a Mac with Xcode 27, an iPhone with iOS 27 and a (free) Apple ID. The app is not distributed as a binary; you install it on your own device through Xcode.

```bash
git clone https://github.com/mkrajew/anki-translator.git
open anki-translator/AnkiTranslator/AnkiTranslator.xcodeproj
```

1. On the iPhone, turn on Developer Mode (Settings → Privacy & Security).
2. In Xcode, add your Apple ID (Settings → Accounts) and select your own team under Signing & Capabilities for the `AnkiTranslator` and `AnkiTranslatorShare` targets.
3. If the identifiers are taken, change the bundle identifiers, the App Group in `Config/*.entitlements` and `SharedData.appGroupIdentifier` in `AnkiCore`.
4. Select your iPhone and press ⌘R. On first launch, trust your Apple ID on the iPhone (Settings → General → VPN & Device Management).

Full guide (in Polish): [`docs/INSTALL.md`](docs/INSTALL.md). With a free Apple ID the app has to be reinstalled every 7 days.

To use the app you need an AnkiWeb account and your own OpenAI API key.

## Tests

Logic (no simulator, on macOS):

```bash
cd AnkiCore && swift test
```

App tests (view models with fake services), in Xcode (⌘U) or:

```bash
cd AnkiTranslator && xcodebuild test -project AnkiTranslator.xcodeproj -scheme AnkiTranslator \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=latest' -only-testing:AnkiTranslatorTests
```

The `-FakeServices` launch argument (Debug only) runs the app with fake AnkiWeb and OpenAI services, without accounts or keys.

## Note: unofficial AnkiWeb API

AnkiWeb has no public API for adding notes. The client in `AnkiCore` is based on reverse engineering the website’s protocol and **may stop working without warning**. Details and verified limitations (100 search results at most, case-sensitive search for non-ASCII characters, HTML in fields): [`docs/ANKIWEB.md`](docs/ANKIWEB.md) (in Polish). Use it at your own risk, with your own account.

## Roadmap

| Version | Scope | Status |
|---|---|---|
| v0.1 | MVP: sign-in, profiles, translation, duplicates, adding to Anki | ✅ |
| v0.2 | ✕ “New translation”, saved AnkiWeb session, OpenAI key validation | ✅ |
| v0.3.x | Chat-style answer (options, examples, notes), streaming, model choice, the “Stos” (stack) icon | ✅ |
| v0.4 | Any target language (list of all languages, profile picked by language, translation without a profile); automatic direction postponed | ✅ |
| v0.4.1 | Creating a deck in the app (profile editor → “New deck…”) | ✅ |
| v0.4.2 | Signing out deletes profiles (they are tied to the AnkiWeb account) | ✅ |
| v0.5 | Translation history (search, opening without a request, limit of 500; deleted on sign-out) and pronunciation (speaker next to foreign text, system voice) | ✅ |
| v0.6 | Translating from the share sheet (Share Extension), data shared by the app and the extension | ✅ |
| v0.6.1 | Correct spelling of the foreign word on the source card and in history (“priwiet” → “привет”) | ✅ |
| v0.7 | Further options as separate cards, new bottom button (Liquid Glass), note fields editable right away, ✕ in the input field, theme choice (light / dark) | ✅ |
| v0.8 | Modern style, history shows the added (or last chosen) option, English interface, base language taken from the iPhone on a new installation | ✅ |
| **v1.0** | First full version: new model choice screen (names, cost, time), clear sign-out sheet | ✅ |
| v1.0.1 | First-launch hints: AnkiWeb account, OpenAI key and cost, note type | ✅ |
| Later | Smart duplicates, tags, offline queue, automatic direction, TestFlight, widget, more interface languages, other model providers: [Issues](https://github.com/mkrajew/anki-translator/issues) | ideas |

Versions: [Releases](https://github.com/mkrajew/anki-translator/releases). Full plan (in Polish): [`docs/PROJECT.md`](docs/PROJECT.md) §11.

## License

See [`LICENSE`](LICENSE).
