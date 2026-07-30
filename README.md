# DeadLane

**A 60 fps lane-runner built entirely in SwiftUI — no sprites, no audio files, no game engine.**

A squad of survivors drives down a ruined highway. You drag them across the lanes, through multiplier gates, while they auto-fire at the horde. There is **no aim assist**: soldiers outside the firing arc simply miss the wave, so positioning *is* the skill. 20 levels across two modes — a run-and-gun offensive and a stationary last-stand with waves and a boss.

Everything on screen is drawn with `Canvas` and `Path`. Everything you hear is synthesized at runtime. The repository contains **zero image assets and zero audio assets**.

---

## Screenshots

| Menu | Choose a gate | Multiplier gates |
|---|---|---|
| ![Menu](docs/screenshots/01-menu.jpg) | ![Gates](docs/screenshots/02-gates.jpg) | ![Multipliers](docs/screenshots/03-multipliers.jpg) |

| Boss | Squad | Mission clear |
|---|---|---|
| ![Boss](docs/screenshots/04-boss.jpg) | ![Squad](docs/screenshots/05-squad.jpg) | ![Clear](docs/screenshots/06-mission-clear.jpg) |

Every pixel above is `Canvas` output — the bridge, the squad, the horde, the gates and the tracers are all drawn at runtime. There are no sprites in this repository.

**iPad** — the board scales proportionally from iPhone SE upward:

![iPad](docs/screenshots/ipad-gameplay.jpg)

---

## The interesting parts

**Procedural audio — [`Shared/SoundManager.swift`](DeadLane/Shared/SoundManager.swift), 270 lines.**
Eleven sound effects and a looping minor-key drone are synthesized as PCM buffers through `AVAudioEngine`. Sustained gunfire runs on a separate state-driven player so it loops instead of stacking. The whole subsystem is guarded: if the audio engine fails to start, the game runs silently rather than crashing, and `XCODE_RUNNING_FOR_PREVIEWS` keeps it quiet in previews. `scenePhase` in `ContentView` drives `enterBackground()` / `enterForeground()`, so backgrounding the app actually stops the music.

**Deterministic level generation — [`Services/GameContent.swift`](DeadLane/Services/GameContent.swift), 254 lines.**
A hand-rolled `SeededRNG` (xorshift64) means `generate(id:)` produces a byte-identical level every time. Replaying level 12 gives you the same level 12 — no stored level data, no drift.

**Combat math — `enum Balance`, same file.**
A single source of truth for the entire combat model: `survivors(_ squad:vs:enemyCoeff:)` applies Lanchester's square law, with `perSoldierDPS` and a boss coefficient on top. Tuning the game means editing one enum.

**The game loop — [`Features/Game/GameEngine.swift`](DeadLane/Features/Game/GameEngine.swift), 395 lines.**
A 1/60 s timer driving `update(_ dt:)`: track scrolling, wave feeding, enemy spawn walls, running, firing, melee, deaths, bullets, pickups and floating damage text.

**The renderer — [`Features/Game/GameField.swift`](DeadLane/Features/Game/GameField.swift), 466 lines.**
84 `Canvas` / `Path` / `GeometryReader` blocks render the bridge, the squad, zombies, bosses, gates, tracers and obstacles.

## Architecture

Unlike a typical single-store SwiftUI app, state here is split across four focused observables:

| Object | Responsibility |
|---|---|
| `AppRouter` | `enum Screen { home, levels, game, shop, upgrades, trophy, settings }` — no `TabView`, no `NavigationView`, no sheets anywhere |
| `DataManager` | Coins, stars, skin ownership, upgrade levels, achievements, aggregates. All 9 `@Published` are `private(set)` — mutation only through intent methods |
| `GameEngine` | Live match state, owned per-match |
| `SoundManager` | `@MainActor` singleton, procedural audio |

`GameView` is keyed on `router.gameToken` via `.id(...)`, so replaying a level tears down and rebuilds the scene cleanly instead of hand-resetting a dozen properties.

```
DeadLane/
├── DeadLaneApp.swift       # entry point only
├── ContentView.swift       # Loader → Onboarding → RootView, scenePhase → audio
├── Shared/
│   ├── AppRouter.swift · SoundManager.swift
│   ├── ColorPalette.swift · UIComponents.swift
├── Services/
│   ├── GameContent.swift   # SeededRNG, Balance, generators, catalogs
│   └── DataManager.swift
└── Features/
    ├── Loader/ · Onboarding/ · Home/ · Levels/
    ├── Game/ (GameEngine, GameField, GameView)
    └── Shop/ · Upgrades/ · Trophy/ · Settings/
```

## Content

20 generated levels · 2 modes (run-and-gun, last-stand + boss) · skins, upgrades that are read by the engine for real effects, and achievements — all progress persisted to `UserDefaults` as JSON.

## Tech stack

- **SwiftUI**, iOS 16.0+, Swift 5.0, universal (iPhone + iPad)
- **Frameworks:** SwiftUI, Combine, UIKit, AVFoundation
- **No external dependencies**, no network access, no ads, no IAP, no tracking
- Layout scales from iPhone SE to iPad through `GeometryReader` and proportional sizing — no per-device branching

## Scale

20 Swift files · ~3,500 lines · 119 Canvas art blocks · 0 asset files

## Known trade-offs

- **No unit tests yet.** Verification is currently by running the app — across device sizes, and over existing saved data rather than only a clean install. The pure functions are the obvious first targets.

- `GameEngine.swift` owns the whole simulation and would benefit from splitting out the boss behaviours.

## Build

```bash
open DeadLane.xcodeproj
```

Xcode 15+, iOS 16.0+. Clone and run — there is nothing to configure.

---

## How this was built

Built with Claude, Anthropic's AI assistant, as a coding partner. I wrote the specification and the architecture constraints, ran the review cycle and tested on device sizes from iPhone SE to iPad; the assistant wrote code against that spec. More on how I work: [github.com/comixcap](https://github.com/comixcap)
