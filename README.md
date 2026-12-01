<div align="center">

<img src="Docs/app-icon-rounded.png" width="180" alt="Smash app icon" />

# Smash

Free, open-source badminton tracking for iPhone and iPad.

[![Platform](https://img.shields.io/badge/platform-iOS%2018+-black)](#)
[![Swift](https://img.shields.io/badge/swift-6-orange)](#)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

</div>

## App Preview

<p align="center">
<img width="27%" alt="iphone-dashboard" src="https://github.com/user-attachments/assets/fdbbef2f-e8d0-4d0d-a91c-0a586671bc15" />
&nbsp;&nbsp;&nbsp;&nbsp;
<img width="27%"alt="iphone-players" src="https://github.com/user-attachments/assets/b1ad0438-3d0f-4f70-b377-e16e9a84c7dc" />
&nbsp;&nbsp;&nbsp;&nbsp;
<img width="27%" alt="iphone-profile" src="https://github.com/user-attachments/assets/b7b2aabe-c18a-4c5c-80af-8d48b37f6583" />
</p>


<p align="center">
<img width="27%" alt="iphone-sessions" src="https://github.com/user-attachments/assets/6dd3256c-6e4f-458e-ae0d-8ff14af445a8" />
&nbsp;&nbsp;&nbsp;&nbsp;
<img width="27%" alt="iphone-tournaments" src="https://github.com/user-attachments/assets/72efe7e6-6f02-4c27-bf81-c2d65ad34f7b" />
&nbsp;&nbsp;&nbsp;&nbsp;
</p>


</div>

## What it does

Smash keeps your badminton records on your device. Log court time (with the score in the same form), the drills you work on, and the tournaments you enter. There's no account and no sign-in. It works offline, and iCloud sync is there if you want the same data on more than one device.

## Features

- Sessions. One tab for everything you log. Tap the plus button, pick Singles, Doubles or Training, and the form opens straight away. The list below keeps play sessions, scored matches and training together in date order.

- Players. Keep a list of the people you play with. Pick one when you log a session or match and the name and level carry over. Partners come from the same list.

- Court time and scoring. Log a date, start time and duration on court. Scoring lives inside the same form: 15-point and 21-point rules can be best-of-three or any number of games, while Continuous has no point cap and no best-of-three. Add games, intensity, your opponent's level and a partner for doubles. Smash works out your win rate and how you do with each partner.

- Training. Add as many drills as you worked on, each with its own sets and difficulty, plus focus areas and notes on what to repeat next time. Pick a drill from the inline menu or type your own — there's no separate library to browse.

- Tournaments. Round robin, knockout, league or ladder. Link matches to an event, track your placement and keep notes on what worked.

- Dashboard. Sessions this week, matches, win rate and loss rate in four cards, followed by form rating, goal progress and an activity chart. The chart counts sessions — its caption reads "in number of sessions". Light and dark are a tap away at the top.

- Form rating. An Elo-style score built from your last 30 days. Everyone starts at 1400; wins lift it, losses pull it down, and beating a stronger player moves it more. It appears on the Dashboard and Profile.

- Coach's Corner. Short reads from your recent matches — form, opponents, partnerships and game patterns — with the matches behind each one and a practical next step.

- Personalization. Appearance and 12- or 24-hour time. Goal cadence lives in Profile. A short tour runs once after setup and you can replay it whenever you like.

- Backup and restore. Export everything as JSON, encrypted if you want. Restore from backup offers a local file or iCloud. A file adds records without replacing anything; iCloud reconnects your records, profile and settings.

- Profile. Your avatar (a black badge with an icon you can tint), name and skill level, plus Settings, the policies, Support Smash and the version number.

- Goals. Set a weekly or monthly target, like five sessions a week. The Dashboard counts play and training sessions toward it and lets you know when you hit it.

- Home Screen widgets. A medium stats widget puts your form rating across the top, with court time, matches and win rate below. The win rate card also shows the loss rate. A small goal widget shows progress toward your goal. Both follow the appearance you chose in Settings.

No accounts, no analytics, no tracking. Your records are local by default; switch on iCloud in Settings if you want them on more than one device. Switching fills an empty storage once. After that the two stores keep their own records. In iCloud mode, your profile and settings (name, skill, avatar, goal, appearance, dashboard view and time format) follow you through iCloud key-value storage.

## Policies

- [Privacy Policy](Docs/PRIVACY.md)
- [Terms of Use](Docs/TERMS.md)
- [Usage Guide](Docs/USAGE.md)

These are linked from Profile in the app and used for the App Store policy fields.

## Design

Smash follows Apple's Human Interface Guidelines. Motion is spring-based and interruptible, presses give instant feedback, materials sit over hard borders, and type scales with Dynamic Type. Haptics fire on the same frame as the visual change.

## Building

You need Xcode 26 or later with the iOS 26 SDK, plus [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`). App Store Connect requires that SDK.

```bash
git clone https://github.com/ciscosub9/Smash.git
cd Smash
xcodegen generate   # creates Smash.xcodeproj from project.yml
open Smash.xcodeproj
```

Pick the **Smash** scheme and run it on an iPhone simulator with ⌘R. Tests run with ⌘U.

Icon generators in `Scripts/` run locally with `swift Scripts/<name>.swift`. They aren't part of the app target.

The app and widget share the App Group `group.com.smashapp.smash`. Enable that group on both App IDs in Apple Developer. The widget reads a small snapshot the app writes; it never opens the app's database.

### iCloud sync

Sync uses CloudKit and needs your own development team.

1. Replace both `DEVELOPMENT_TEAM` values in `project.yml` with your team ID, then run `xcodegen generate` again.
2. Both targets need the iCloud capability. The container `iCloud.com.smashapp.smash` is already declared.
3. In the app, go to **Settings → Storage → iCloud**.

If the capability isn't there, the app just stays on local storage.

## Architecture

```
Smash/
├── Models/       SwiftData models: PlaySession, TrainingSession, Match, Tournament, Player
├── Services/     SmashStore (container + sync), Backup, Stats (pure aggregation logic)
├── Views/        Dashboard, Sessions, Players, Tournaments, Profile, Settings
├── Design/       Shared components: press styles, stat cards, empty states
└── Tests/        Swift Testing suites for scoring, stats, backup and coach-insights logic
```

It's Swift 6 with main-actor-by-default isolation. SwiftData handles storage. Scoring and stats are pure functions with unit tests, so they don't depend on the database. No third-party dependencies.

## Contributing

Issues and pull requests are welcome. If you're planning a big change, open an issue first so we can talk it through. All contributions land under the MIT license.

## License

Smash is free and open source under the [MIT license](LICENSE).

Use it, study it, change it and share it. Forks and commercial or App Store releases are welcome, closed source included. A credit and a link back here are appreciated but not required.

MIT keeps things simple for App Store distribution: there's no copyleft requirement and no tension with Apple's terms.
