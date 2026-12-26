# see-screen

SeeScreen is a macOS 14+ menu bar app with a `see-screen` command. The user captures a region or window, adds arrows and text, and sends the result to the clipboard or to a coding agent that waits for it.

## Known stack — use what you already know

Standard, used the standard way: read the code and apply the usual idioms.

- **SwiftPM**, Swift 5 language mode, no dependencies, no Xcode project. The `Makefile` builds and signs the `.app` bundle.
- **One executable, two roles**: `main.swift` starts the app without arguments, and the CLI with arguments.
- **AppKit in code**, no SwiftUI or nibs: `AppDelegate` (menu and flow), `AnnotateWindow`, `CanvasView`.
- **Carbon `RegisterEventHotKey`** for the global hotkey (`HotKey.swift`), because it needs no Accessibility permission.
- **`DistributedNotificationCenter`** between CLI and app (`Remote.swift`). `Receivers.swift` tracks waiting agents and takes the time as an argument, so tests need no waiting.
- **`/usr/sbin/screencapture -i`** is the region and window picker.
- **Swift Testing** (`@Test`, `#expect`), not XCTest. UI tests send synthetic events to windows that are never shown.

The prompt for waiting agents is in `AgentPrompt.swift`; `skill/SKILL.md` is the Claude skill that `make install` copies.

## Commands

- Build and sign: `make app`
- Test: `make test` (one test: `swift test --filter watchOptions`)
- Install and restart the app: `make install` (writes to `~/Applications`, `~/.local/bin`, `~/.claude/skills`)
- Agent tools: `make tools` (status), `make tools_update`

## Code health

- Hooks report new or worsened smells after edits. Before committing, run `aihealth delta` and fix what it reports in code you touched (exit code 1 = health degraded).
- `aihealth scan .` gives an overview of the codebase.
- The hooks use the `aihealth` on `PATH`, 0.8.1 or later. To install it: `uv tool install "git+https://github.com/epatel/ai-health@78f091bad7ab79df679a454915fec103564b2c57"` (v0.8.1)

## Cards

- [capture-invariants](cards/capture-invariants.md) — changing capture, triggers, image loading, delivery to agents, signing or install, or running a test that talks to the app

When you commit a change that adds non-obvious logic, settles an architectural choice, or makes a card above wrong, update or add the card in that commit and keep this index in sync. Proposed diffs and answers need no card edits. Cards stay self-contained: no card links to another.

@CARDS.md
