# Agent guide

Instructions for AI coding agents working in this repository.

## Project

Brain Fried is a tiny native macOS app (Swift, AppKit and SwiftUI, no dependencies): an egg in
the menu bar that fries when its owner juggles too many apps and agents. Its one
goal is to make a frying attention impossible to miss.

Before adding anything, ask whether it needs the person to manage it. If so,
leave it out. The only switch is telling chats and tabs apart, because macOS makes people allow it.

## Code map

| Path | What it does |
| --- | --- |
| `Sources/Egg/Pan.swift` | Every cooking rule. No windows, no clock of its own. |
| `Sources/Egg/Trace.swift` | The last ten minutes of attention, and what pattern they make. |
| `Sources/Egg/Senses.swift` | Input counts and the front window, without permissions. |
| `Sources/Egg/Spots.swift` | Which chat or browser tab is in front, once someone allows it. |
| `Sources/Egg/Agents.swift` | Counts coding agents that are working, and spots the one you just talked to. |
| `Sources/Egg/App.swift` | The menu bar egg: listens for app switches, talks back, opens the card. |
| `Sources/Egg/Card.swift` | The expanded view: the egg in its pan, heat, and the last ten minutes. |
| `Sources/Egg/Guide.swift` | Sits beside the macOS permission windows and shows what to press. |
| `Sources/Egg/Drop.swift` | The window that springs out of the menu bar icon and back. |
| `Sources/Egg/Art.swift` | The drawings. |
| `Sources/Egg/Smoke.swift` | The smoke over every screen. |

## Commands

- `./build.sh run` builds and opens `build/Brain Fried.app`.
- `./build.sh dmg` also packs it into `build/BrainFried.dmg`.
- `swift test` runs the tests.
- `./release.sh` signs, notarizes and publishes the version in `App/Info.plist`. It
  needs an Xcode that is signed in to Intellogic's Apple team.

## Conventions

- Rules go in `Pan.swift` with a test.
- **Only hands make heat:** typing in different places and talking to different agents. An
  agent working on its own, or just looking around, never does.
- **It must cost nothing to leave on.** A calm egg stays under 0.5% of a core. Prefer
  notifications to polling and Core Animation to timers. Animate only when hot or while the card is open.
- The smoke must never take the keyboard, block a click, or cover the menu bar, and
  clicking the egg must always clear it.
- Ask for the permission in words anyone knows. The card asks, never macOS on its own, and
  "Not now" ends it. Don't say Accessibility in the app.
- Everything but telling chats and tabs apart works without a macOS permission. The only text
  ever read is the window title of an agent app, and only its hash is kept. Never read a
  tab's title, an address, a page or a message. No network calls. No dependencies.
