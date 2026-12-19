# CLAUDE.md

iOS app: translate words/phrases/sentences with an LLM (OpenAI) and add them as notes to the user's Anki decks via AnkiWeb.
Spec, decisions and roadmap: `docs/PROJECT.md` — read only the sections the task needs.
The user writes in Polish; answer in Polish. Docs: Polish, engineering style (tables, bullets, no fluff).

## Workflow
- Work phase by phase (`docs/PROJECT.md` §11). **Do not start a new phase or an outward action without the user's explicit OK.**
- Start from the simplest working version, then iterate.
- Small commits; never commit secrets.

## Layout
| Path | What |
|---|---|
| `AnkiTranslator/` | Xcode project (app target `AnkiTranslator`, tests `AnkiTranslatorTests`, UI tests `AnkiTranslatorUITests`) |
| `AnkiCore/` | Local Swift Package: all non-UI logic (AnkiWeb client, translation, duplicate detection, Keychain) |
| `docs/` | Project docs |

## Commands
```bash
# Logic tests (fast, no simulator) — default way to test
cd AnkiCore && swift test

# App build / unit tests — prefer delegating to the build-runner agent (logs are huge)
cd AnkiTranslator && xcodebuild build -project AnkiTranslator.xcodeproj -scheme AnkiTranslator -destination 'generic/platform=iOS Simulator' 2>&1 | grep -E "(error|warning): |\*\* BUILD"
cd AnkiTranslator && xcodebuild test -project AnkiTranslator.xcodeproj -scheme AnkiTranslator -destination 'platform=iOS Simulator,name=iPhone 17,OS=latest' -only-testing:AnkiTranslatorTests 2>&1 | grep -E "(error|warning): |✘|Test run with|\*\* TEST"
```
Never print unfiltered `xcodebuild` output.

## Code rules
- Swift 6, strict concurrency, async/await. App target defaults to `MainActor` isolation; `AnkiCore` does not.
- SwiftUI + `@Observable`, `NavigationStack`. SwiftData for local data, Keychain for secrets.
- Swift Testing (`@Test`, `#expect`) — no XCTest for new tests.
- Logic goes into `AnkiCore` and must stay platform-independent (no SwiftUI/UIKit imports) so `swift test` runs on macOS.
- No third-party dependencies without asking the user.
- Deployment target: iOS 27. Use the newest APIs; no backward compatibility.

## Xcode project file
- Xcode 27 format: `AnkiTranslator.xcodeproj/project.xcproj` (readable JSON-like, no `project.pbxproj`).
- Folders are synchronized: new files in `AnkiTranslator/AnkiTranslator/` are picked up automatically — **do not edit the project file to add sources.**
- If the project file must change, edit minimally, then run `xcrun xcprojformatter --update AnkiTranslator/AnkiTranslator.xcodeproj` and build. Local package link format:
  - top level: `"packages": [ { "kind": "local", "path": "../AnkiCore" } ]`
  - target: `"package-product-members": [ { "package": "AnkiCore", "product-name": "AnkiCore", "build-phase": { "build-phase": "frameworks" } } ]`

## AnkiWeb (unofficial API)
- Protocol summary: `docs/PROJECT.md` §4.2; **verified behaviour and gotchas** (100-result search cap, case-sensitive non-ASCII search, duplicates accepted, HTML in fields): `docs/ANKIWEB.md`. Reverse-engineered, can change anytime — keep it isolated in `AnkiWebClient`.
- Live probing: `tools/ankiweb/probe.py` (credentials in `tools/ankiweb/.env`, created by the user). Recorded responses: `AnkiCore/Tests/AnkiCoreTests/Fixtures/`.
- Reference implementation: `htlin222/ankiweb-add-card` (MIT, OK to port). `mohammadamin16/ikna` is **AGPL — read only, never copy code**.
- No note-delete endpoint. Mutating tests only on a throwaway deck `_tmp_test`, removed afterwards. **Never add test notes to real decks.**
- Prefer fixtures (recorded protobuf bytes) for unit tests over live calls.

## Secrets
- AnkiWeb password, cookies, OpenAI key: Keychain only. Never hard-code, log or commit them (`.env`, `*.har`, `cookies*.json` are gitignored).

## Agents
- `build-runner` (Haiku): xcodebuild build/test, returns only errors. Use it instead of running xcodebuild in the main session when output may be long.
- `code-reviewer` (Sonnet): read-only review of the diff against these rules before a commit.
