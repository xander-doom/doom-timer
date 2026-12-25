# Doom Timer: App Store listing

Everything to paste into App Store Connect for version 1.0. Character limits are Apple's.

## App information

| Field | Value |
|---|---|
| Name (30) | **Doom Timer: Interval Timer** (26). If taken: *Doom Timer – Workout Timer* |
| Subtitle (30) | **HIIT, Tabata, EMOM & Repeaters** (30) |
| Bundle ID | com.xanderdoom.DoomTimer |
| SKU | doomtimer-ios-1 (anything unique; only you see it) |
| Primary category | Health & Fitness |
| Secondary category | Sports |
| Content rights | Does not contain third-party content |
| Age rating | Answer "None" / "No" to every question → **4+** |
| Price | Free |
| Copyright | 2026 [your legal name] |

## Version 1.0

**Promotional text (170).** Can be changed any time without a new build.

> A loud, simple interval timer for HIIT, Tabata, EMOM, AMRAP, circuits, runs and hangboard repeaters. Big countdown, clear cues, and a live countdown in the Dynamic Island.

**Description (4000)**

> Doom Timer is an interval timer that stays out of your way. Pick a workout, hit start, and let the cues tell you when to go and when to rest.
>
> EVERY KIND OF INTERVAL
> • Interval: work and rest for as many rounds as you like
> • Double interval: work one side, a quick switch, then the other side, in reps and sets. Made for single-arm and single-leg moves
> • Repeaters: reps with a short break, grouped into sets with a longer rest. Built for hangboard training
> • Tabata, EMOM and plain countdowns
> • AMRAP and For Time: tap anywhere to count rounds, with split times for every round
> • Custom: any sequence of named steps, repeated
>
> MADE TO USE MID-WORKOUT
> • A huge whole-second countdown and a dial that empties as you go
> • A color for every phase, so you know where you are at a glance
> • Tap anywhere to pause. Double-tap right to skip ahead, left to go back
> • See what's next and how much time is left
>
> CUES YOU CAN HEAR OVER YOUR MUSIC
> • Beeps, voice, dings or haptics
> • Optional 15-second and halfway cues
> • Your music dips for each cue, then comes right back
> • Volume up to 200%
>
> ALWAYS IN VIEW
> • Live countdown in the Dynamic Island and on the Lock Screen
> • Keeps running with the screen locked
>
> LOG EVERY SESSION
> • Finished workouts are saved automatically, with your AMRAP rounds and For Time results
> • Add notes on weights, grades and how it felt
>
> No account, no ads, no tracking. Everything stays on your phone.

**Keywords (100)**: `hangboard,climbing,circuit,workout,gym,crossfit,wod,boxing,run,round,rest,countdown,amrap,plank` (95)
Words already in the name ("Interval Timer") or subtitle (HIIT, Tabata, EMOM, Repeaters) are searched anyway, so they aren't repeated here. Commas, no spaces; singular words cover plurals.

**Support URL**: https://xander-doom.github.io/doom-timer/support.html
**Marketing URL**: https://xander-doom.github.io/doom-timer/ (optional)
**Privacy Policy URL**: https://xander-doom.github.io/doom-timer/privacy.html

**Screenshots**: each set is slices of one banner, so upload in order or the red line breaks.
- **iPhone 6.9" Display**: `screenshots/1_free.png` … `7_island.png` (1320 × 2868). Apple scales them down for smaller phones. If App Store Connect asks for the 6.3" slot specifically, use `screenshots/6.3in/` (1206 × 2622).
- **iPad 13" Display**: `screenshots/ipad13/1_free.png` … `7_bigscreen.png` (2064 × 2752). Apple scales them for smaller iPads. Rebuild with `store/tools/banner_ipad.py`.

## App Privacy

App Store Connect → App Privacy → Get Started → **"No, we do not collect data from this app."** This matches `PrivacyInfo.xcprivacy` in the app.

## App Review information

- **Sign-in required**: No
- **Contact**: your name, phone, email (only Apple sees these)
- **Notes**:

> Doom Timer is a workout interval timer. It uses the background audio mode to play timer cues (beeps, voice or dings) while the screen is locked or another app is open, so the user hears when to start and stop each interval mid-workout. When the cue style is set to Muted or Haptic, the app does not use background audio. Live Activities show the running countdown. No account or network access is needed.
>
> Settings includes a "Support the app!" link to the developer's Ko-fi tip page, opened in Safari. It unlocks nothing in the app. It is shown only on the United States storefront, under guideline 3.1.1(a).

## Export compliance

Already answered in the build (`ITSAppUsesNonExemptEncryption = NO`), so App Store Connect won't ask.
