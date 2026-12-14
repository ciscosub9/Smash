<div align="center">

<img src="Docs/app-icon-rounded.png" width="180" alt="Smash app icon" />

# Smash

Free, open-source badminton tracking for iPhone and iPad.

[![Platform](https://img.shields.io/badge/platform-iOS%2018+-black)](#)
[![Swift](https://img.shields.io/badge/swift-6-orange)](#)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE)
[![Buy Me a Coffee](https://img.shields.io/badge/Buy%20Me%20a%20Coffee-support%20Smash-FFDD00?logo=buymeacoffee&logoColor=black)](https://buymeacoffee.com/shahbazcoow)


</div>

## What it does

Smash keeps your badminton records on your device. Log court time (with the score in the same form), the drills you work on, and the tournaments you enter. There's no account and no sign-in. It works offline, and iCloud sync is there if you want the same data on more than one device.

## Screenshots

<p align="center">
  <img src="Docs/screenshots/iphone-dashboard.png" width="16%" alt="Dashboard screen" />
  <img src="Docs/screenshots/iphone-sessions.png" width="16%" alt="Sessions screen" />
  <img src="Docs/screenshots/iphone-players.png" width="16%" alt="Players screen" />
  <img src="Docs/screenshots/iphone-tournaments.png" width="16%" alt="Tournaments screen" />
  <img src="Docs/screenshots/iphone-wallet.png" width="16%" alt="Wallet screen" />
  <img src="Docs/screenshots/iphone-profile.png" width="16%" alt="Profile screen" />
</p>

## Features

- Sessions. One tab for everything you log. Tap the plus button, pick Singles, Doubles, Training or Gym, and the form opens straight away. The list below keeps play sessions, scored matches, training and gym sessions together in date order.

- Players. Keep a list of the people you play with. Pick one when you log a session or match and the name and level carry over. Partners come from the same list.

- Court time and scoring. Log a date, start time and duration on court. Scoring lives inside the same form: 15-point and 21-point rules can be best-of-three or any number of games, while Continuous has no point cap and no best-of-three. Add games, intensity, your opponent's level and a partner for doubles. Smash works out your win rate and how you do with each partner.

- Training. Add as many drills as you worked on, each with its own sets and difficulty, plus focus areas and notes on what to repeat next time. Pick a drill from the inline menu or type your own — there's no separate library to browse.

- Gym. Log strength and conditioning sessions alongside court time. Add each exercise with its own sets, reps and weight, pick focus areas like push, pull or legs, and keep notes on what to load next time. Pick from the exercise menu or type your own.

- Tournaments. Round robin, knockout, league or ladder, with singles/doubles/mixed doubles, age group and tier. All-time, week, month, year and custom-range summaries. Link matches to an event, track your placement and keep notes on what worked.

- Dashboard. Sessions this week, matches, win rate and loss rate in four cards, followed by form rating, goal progress and an activity chart. The chart counts sessions — its caption reads "in number of sessions". Light and dark are a tap away at the top.

- Form rating. An Elo-style score that keeps every rated match, so your score stays with you. Everyone starts at 1400; wins lift it, losses pull it down, and beating a stronger player moves it more. The Dashboard and Profile also show how it changed over the last 30 days.

- Coach's Corner. Short reads from your recent matches — form, opponents, partnerships and game patterns — with the matches behind each one and a practical next step.

- Personalization. Appearance, 12- or 24-hour time and the currency used for money entries. Goal cadence lives in Profile. A short tour runs once after setup and you can replay it whenever you like.

- Wallet. Track what badminton earns and costs. Choose Expense or Income when you add an entry, with separate categories for each: coaching, court fees, tournaments, racquets, shuttles, shoes, strings, grips, kitbags, apparel and accessories on one side; tournaments, coaching fees, advertisement, content creation, sponsorship, league salary, federation grants, endorsements, franchise and merchandise on the other. The calculator keypad, currency setting and iCloud sync work the same way for both.

- Backup and restore. Export everything as JSON, encrypted if you want. Restore from backup offers a local file or iCloud. A file adds records without replacing anything; iCloud reconnects your records, profile and settings.

- Profile. Your avatar (a black badge with an icon you can tint), name and skill level, plus Settings, the policies, Support Smash and the version number.

- Goals. Set a weekly or monthly target, like five sessions a week. The Dashboard counts play, training and gym sessions toward it and lets you know when you hit it.

- Home Screen widgets. A medium stats widget puts your form rating across the top, with court time, matches and win rate below. The win rate card also shows the loss rate. A small goal widget shows progress toward your goal. Both follow the appearance you chose in Settings.

No accounts, no analytics, no tracking. Your records are local by default; switch on iCloud in Settings if you want them on more than one device. Switching fills an empty storage once. After that the two stores keep their own records. In iCloud mode, your profile and settings (name, skill, avatar, goal, appearance, dashboard view, time format and currency) follow you through iCloud key-value storage.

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
├── Models/       SwiftData models: PlaySession, TrainingSession, GymSession, Match, Tournament, Player, WalletEntry
├── Services/     SmashStore (container + sync), Backup, Stats (pure aggregation logic)
├── Views/        Dashboard, Sessions, Players, Wallet, Tournaments, Profile, Settings
├── Design/       Shared components: press styles, stat cards, empty states
└── Tests/        Swift Testing suites for scoring, stats, backup and coach-insights logic
```

It's Swift 6 with main-actor-by-default isolation. SwiftData handles storage. Scoring and stats are pure functions with unit tests, so they don't depend on the database. No third-party dependencies.

## Contributing

Issues and pull requests are welcome. If you're planning a big change, open an issue first so we can talk it through. All contributions land under the MIT license.

## Support Smash

Smash is free, open source and ad-free. If it's earned a coffee, you can leave one here — it goes toward keeping the app free and the lights on.

<a href="https://buymeacoffee.com/shahbazcoow"><img src="https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png" alt="Buy Me a Coffee" height="48"></a>

## License

Smash is free and open source under the [MIT license](LICENSE).

Use it, study it, change it and share it. Forks and commercial or App Store releases are welcome, closed source included. A credit and a link back here are appreciated but not required.

MIT keeps things simple for App Store distribution: there's no copyleft requirement and no tension with Apple's terms.
