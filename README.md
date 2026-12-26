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
<p align="center"><sub>Input, result and history. The interface is shown in Polish and is also available in English.</sub></p>

## Overview

Anki Translator turns vocabulary you come across into Anki flashcards without leaving your iPhone. Enter a word, phrase or sentence, and the app returns the possible translations with their meanings and usage examples. It then checks the selected deck for duplicates and adds the note through AnkiWeb. The new cards appear in Anki on other devices after the next sync.

Adding context resolves ambiguous words. The Polish word *zamek*, for example, can mean a castle, a lock or a zip; entering *zamek w bluzie* (“in a hoodie”) selects the zip.

## Features

| Feature | Description |
|---|---|
| Context-aware translation | Context in the input determines the meaning and is left out of the card |
| Multiple options | Possible translations with meanings, usage examples and notes; the selected option is used on the card |
| Register and spelling | Translations match the register of the input, including slang; phonetic input (`priwiet`) is converted to the original script (`привет`) |
| Streaming | Card fields appear first, and the remaining details load as the response arrives |
| Duplicate detection | Checks the deck before adding, ignoring case, HTML, punctuation and accents; duplicates can be added after confirmation |
| Profiles | Each profile combines a language, deck, note type and field mapping, so existing note types work without changes |
| Share extension | Translates text selected in other apps and adds it to Anki from the share sheet |
| History | Stores up to 500 translations on the device, with search and no repeated API requests |
| Pronunciation | Reads foreign-language text aloud using system voices |
| Model selection | Four OpenAI models with approximate cost and response time, and an adjustable reasoning level |
| Appearance | Two styles (Basic and Modern), light and dark themes |
| Interface languages | English and Polish, based on the selected base language |
| Privacy | Credentials are stored in the Keychain; the app has no backend and no analytics, and connects directly to OpenAI and AnkiWeb |

## Tech stack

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

### Requirements

- Mac with Xcode 27
- iPhone with iOS 27
- Apple ID (a free account is sufficient)
- AnkiWeb account
- OpenAI API key

### Installation

The app is not distributed as a binary and is installed through Xcode.

```bash
git clone https://github.com/mkrajew/anki-translator.git
open anki-translator/AnkiTranslator/AnkiTranslator.xcodeproj
```

1. On the iPhone, turn on Developer Mode (Settings → Privacy & Security).
2. In Xcode, add your Apple ID (Settings → Accounts) and select your own team under Signing & Capabilities for the `AnkiTranslator` and `AnkiTranslatorShare` targets.
3. If the identifiers are taken, change the bundle identifiers, the App Group in `Config/*.entitlements` and `SharedData.appGroupIdentifier` in `AnkiCore`.
4. Select your iPhone and press ⌘R. On first launch, trust your Apple ID on the iPhone (Settings → General → VPN & Device Management).

Apps signed with a free Apple ID expire after 7 days and must then be reinstalled. A detailed guide is available in [`docs/INSTALL.md`](docs/INSTALL.md) (in Polish).

## Tests

Core logic (runs on macOS, no simulator required):

```bash
cd AnkiCore && swift test
```

App tests, in Xcode (⌘U) or from the command line:

```bash
cd AnkiTranslator && xcodebuild test -project AnkiTranslator.xcodeproj -scheme AnkiTranslator \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=latest' -only-testing:AnkiTranslatorTests
```

The `-FakeServices` launch argument (Debug only) runs the app with fake AnkiWeb and OpenAI services, without accounts or keys.

## AnkiWeb API

AnkiWeb does not provide a public API for adding notes. The client in `AnkiCore` is based on reverse engineering of the website’s protocol and **may stop working without notice**. Verified behaviour and limitations are documented in [`docs/ANKIWEB.md`](docs/ANKIWEB.md) (in Polish).

This is an independent project, not affiliated with or endorsed by Anki, AnkiWeb or OpenAI. Use it at your own risk.

## Roadmap

Planned features and ideas are tracked in [Issues](https://github.com/mkrajew/anki-translator/issues), including offline queueing, smarter duplicate detection, automatic language direction and support for other model providers. Completed work is listed in [Releases](https://github.com/mkrajew/anki-translator/releases).

## License

See [`LICENSE`](LICENSE).
