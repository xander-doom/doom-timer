# Doom Timer

A free interval timer for iPhone, built natively in SwiftUI. HIIT, Tabata, EMOM, circuits, runs and hangboard repeaters, with loud cues, a Live Activity on the Lock Screen and Dynamic Island, and a workout log. No ads, no accounts, no tracking.

<p align="center"><img src="store/banner_preview.png" alt="Doom Timer screenshots"></p>

## Features
- **Timer types:** Countdown, Interval, Double interval (side 1, switch, side 2), Repeaters (reps with a short set break, grouped into sets with a long rest), Tabata, EMOM and Custom sequences.
- **Timer screen:** whole-second countdown, a dial that empties clockwise, phase colors, next segment, total time left and a timeline with segments sized by duration. Tap to pause; double-tap right or left to skip forward or back. No swipe gestures, so leaving the app never skips a segment.
- **Cues:** beep, voice, ding, haptic or muted. Optional 15-second and halfway cues. Music is lowered for each cue and comes straight back. Volume up to 200%.
- **Background:** keeps counting with the screen locked, with a Live Activity on the Lock Screen and in the Dynamic Island.
- **History:** completed workouts are logged automatically, with optional notes.

## Building
Building and running it on your own devices to evaluate it is welcome. Publishing it or an app based on it is not; see [License](#license).

1. Open `DoomTimer.xcodeproj` in Xcode 26 or later.
2. Under **Signing & Capabilities**, choose your team for both the `DoomTimer` and `DoomTimerWidgets` targets, and change the bundle IDs to your own (the widget's must start with the app's, e.g. `com.you.DoomTimer.Widgets`).
3. Run on an iPhone or iPad (iOS 18+). Background audio, ducking, haptics and the Dynamic Island need a real device.

Core logic tests: `cd Packages/DoomTimerCore && swift test`.

## Layout
- `Packages/DoomTimerCore`: pure Swift logic with tests: workout types → segments, clock maths, cue planning, saved-timer migration.
- `DoomTimer/`: the app. `Engine/TimerEngine.swift` runs workouts; `Audio/CuePlayer.swift` synthesizes cues, renders voice cues and handles ducking off the main thread; `Views/` has the screens; `Model/` has SwiftData models and settings.
- `DoomTimerWidgets/`: the Live Activity extension.
- `Shared/`: compiled into both the app and the widget (activity attributes, phase colors, Live Activity views).
- `Config/`: Info.plist fragments.
- `store/`: App Store listing text and screenshots.
- `docs/`: the support and privacy pages, served with GitHub Pages.

## Debug launch arguments (Debug builds only)
- `-autostart <n>` starts saved timer n (muted unless `-sound <mode>`); `-autoskip <k>` skips k segments; `-autopause` pauses after ~2s.
- `-autoedit <n>` opens the editor for saved timer n; `-autocreate` opens a new one.
- `-autosettings` opens Settings; `-autohistory` opens History.
- `-autorounds <k>` (with `-autostart`) counts k rounds in an AMRAP / For Time block; `-autofinish` taps Finish (For Time) or ends the block (AMRAP) after ~4s. `-autointro <n>` starts timer n through the first-time AMRAP/For Time dialog.
- `-autoduplicate <n>` duplicates saved timer n, as the long-press menu does.
- `-supportlink` shows the Ko-fi row in Settings outside the US App Store.
- `-fakelandscape` draws the app at landscape size turned sideways, so iPad landscape layouts can be screenshotted in the simulator (rotate the image afterwards).
- `-lockpreview` (with `-autostart`) draws the Lock Screen Live Activity on a mock lock screen, for screenshots.
- `-workoutcount <n>` sets the completed-workout counter to n (and clears the tip-prompt opt-out), so the next finish is workout n + 1: use 2 to test the rating prompt, 14 for the tip prompt (also needs `-supportlink` outside the US).
- `-demohistory` adds sample History entries (only when History is empty), for screenshots.

## Support
Doom Timer is free. If it's useful to you, you can [support it on Ko-fi](https://ko-fi.com/xanderdoom). Questions and bugs: support@xanderdoom.com.

## License
Source-available, not open source. You're welcome to read, review and build the code for personal evaluation, but publishing it or an app based on it, redistributing it, or using it commercially needs written permission. See [LICENSE](LICENSE).
