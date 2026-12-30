<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/overview-mac-dark-en.webp">
    <img alt="Kulvar on the Mac: the week in total and by sport, its days, and the distance this year" src="docs/images/overview-mac-en.webp" width="900">
  </picture>
</p>

<h1 align="center">Kulvar</h1>

<p align="center">
  <b>Every sport, one lane.</b><br>
  A free, open source app for Mac and iPhone that syncs your Garmin runs, rides, swims and strength sessions, and shows what they add up to.
</p>

<p align="center">
  <img alt="Swift 6" src="https://img.shields.io/badge/Swift-6-f05138">
  <img alt="macOS 15 and iOS 18" src="https://img.shields.io/badge/macOS_15-iOS_18-10191b">
  <img alt="SQLite" src="https://img.shields.io/badge/storage-SQLite-044a64">
  <img alt="English and Turkish" src="https://img.shields.io/badge/languages-EN%20%C2%B7%20TR-10191b">
  <a href="LICENSE"><img alt="MIT" src="https://img.shields.io/badge/license-MIT-e76624"></a>
</p>

<p align="center">
  <b><a href="https://bahattincinic.github.io/kulvar/">Website</a></b> · <a href="README.tr.md">Türkçe</a>
</p>

<p align="center">
  <img alt="Overview on the iPhone" src="docs/images/overview-en.webp" width="200">
  <img alt="A mountain ride on the map, coloured by gradient" src="docs/images/activity-en.webp" width="200">
  <img alt="Elevation, speed, heart rate and power" src="docs/images/charts-en.webp" width="200">
  <img alt="This year against last year" src="docs/images/compare-en.webp" width="200">
</p>

*Kulvar* is Turkish for a lane, in the pool and on the track. There is no Kulvar server and no Kulvar account:
the app talks to Garmin with your own key and keeps everything on your device.

|              |                                                                                      |
| ------------ | ------------------------------------------------------------------------------------ |
| Sports       | Run · Ride · Swim · Strength · Multisport · Walk · everything else as "Other"        |
| Source       | [Garmin Connect Personal API](https://developer.garmin.com/gc-developer-program/personal/personal-api) |
| Architecture | [docs/architecture.md](docs/architecture.md)                                         |

---

## What it does

### This week, fairly compared

Every sport has its own lane. A mark shows where you were on the same day last week, so a Tuesday is never
compared with a whole week. Step back to any earlier week, choose a day to see its sessions, or a sport to open its activities.

### An overview of your own

The week, your sports, the days and the year are there from the start. **Customize overview** adds form, goals, races, a two-week
calendar, the last 12 months, weekly volume and your newest records, in any order. Kulvar follows the light or dark look of the
system, unless you choose one in Settings.

### A training calendar

Weeks as rows, days as columns, every session in its place and the week's totals beside it. **Activities → Calendar** goes back
to the beginning. The list and the calendar can be limited to a sport, a period and a name or place.

### Volume

Distance, time, climb and sessions per week, month or year, for all sports or one of them.

<p align="center">
  <img alt="Weekly training time by sport" src="docs/images/volume-en.webp" width="200">
  <img alt="Activities as a training calendar" src="docs/images/calendar-en.webp" width="200">
  <img alt="Fitness, fatigue and form" src="docs/images/form-en.webp" width="200">
  <img alt="Personal records" src="docs/images/records-en.webp" width="200">
</p>

### This year against any other

Put any two weeks, months or years next to each other. If one is still running, both are cut to the same number
of days.

### Form

Fitness is your training load averaged over six weeks, fatigue over one. Form is the gap between them, with a sentence on
what it means today. Garmin sends a load only for newer activities; the rest is estimated from heart rate zones or time, on
the scale of your own data, and the page says how many.

### Records, goals and races

The best time over each distance, the best power for each duration, the longest and the hilliest, next to this year and last
year. Goals for the week, month or year sit under **Plan**, with a mark where an even pace would be.

Add the races you are training for, from a 5K to a full-distance triathlon, with what you want from the day. The next one
counts down there too, and once it is over it links to its recording.

### Widgets

This week, form, the next race, goals and the year on the Home Screen, the Lock Screen or the Mac desktop. A tap opens the
matching screen. iOS also lets Kulvar sync in the background now and then, at moments it picks itself. The Mac app is signed
without a paid Apple account, so macOS may not offer its widgets everywhere.

### Ask your AI assistant

The Mac app is also an [MCP](https://modelcontextprotocol.io) server. Turn it on in Settings, under AI apps, pick Claude,
Claude Code, Codex, GitHub Copilot or Cursor, and paste what Kulvar shows. Then ask: "Should I go hard today?" In apps that
support MCP Apps the charts appear inside the conversation. It only reads, and map positions are never shared.

### Inside an activity

The route and its elevation share one set of gradient colours. Slide along any chart and the spot moves on the
map. Choose a lap and it stands out on every chart and on the map, with its pace, heart rate and watts.

For a closer look at the effort: a power curve against the 90 days before, time in heart rate and power zones, and heart
rate drift on sessions over 40 minutes. Pool swims show every length. Any activity can be exported as GPX or as the
original FIT file.

### A backup that only grows

On the Mac, choose a folder in **Settings → Backup**, in iCloud Drive if you like. Every original file is copied there as
`2026-12-26 Sella Ronda 123.fit`. Kulvar never deletes from it, even when an activity disappears from Garmin.

### Sync that picks up where it stopped

The first sync reads your whole history; later ones take seconds. Edits and deletions from the last 30 days are
noticed too. While Kulvar is open it also syncs every hour. If the connection drops, it goes on by itself a minute later, from the file
it had reached.

---

## Install on a Mac

[Download the DMG](https://github.com/bahattincinic/kulvar/releases/latest/download/Kulvar.dmg) and drag Kulvar to
Applications. macOS 15 or later.

Kulvar is not notarized, because that takes a paid Apple account. macOS therefore blocks it the first time: open **System
Settings → Privacy & Security** and choose **Open Anyway**. New versions are found by the app itself, checked against
Kulvar's own signing key, and installed after you agree. After an update macOS may ask once more for access to the key in
your Keychain.

## Build it yourself

You need a recent Xcode (Kulvar is developed with 27.3) and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen
xcodegen generate
open Kulvar.xcodeproj      # choose My Mac or a simulator, then Run
```

On first launch, create a key on [Garmin's key page](https://connect.garmin.com/app/settings/personalApiToken) and
paste it, or look around with demo data. Garmin's keys expire after at most a year.

### On your iPhone

Copy `Config/Local.xcconfig.example` to `Config/Local.xcconfig` and fill in your team and a bundle ID of your own. A free
Apple account works, but its apps stop opening after 7 days until you run them from Xcode again.

## Tests

```bash
(cd Packages/KulvarCore && swift test)      # client, files, database, sync, statistics
xcodebuild test -project Kulvar.xcodeproj -scheme Kulvar \
  -destination 'platform=iOS Simulator,name=iPhone 16 Pro'   # end to end, against a demo Garmin
```

End-to-end tests also run on a Mac with `-destination 'platform=macOS'`. They move the pointer, and macOS asks for
permission first.

## Releasing

```bash
git tag v0.2.0 && git push origin v0.2.0
```

GitHub Actions builds the DMG, signs it for [Sparkle](https://sparkle-project.org) with the `SPARKLE_PRIVATE_KEY` secret and
publishes it with the update feed. `Scripts/release.sh 0.2.0` does the same build locally, into `dist/`.

## Repository layout

```
Packages/KulvarCore/   everything without an interface, one module per job
App/                   SwiftUI for Mac and iPhone
UITests/               end-to-end tests and README screenshots
Config/                signing and build settings
Scripts/               icon, screenshots, website, release, translation check
docs/                  website, sitemap and llms.txt (built by Scripts/build-site.py), and architecture
```

## Your data

- The key is kept in the Keychain and sent only to Garmin.
- Activities are kept in a SQLite file and a folder of FIT files on the device. Nothing goes to iCloud,
  unless you put the backup folder there.
- Widgets read a small file with your numbers, coming races and goals. It holds no names or places of activities.
- The Mac app asks GitHub for new versions. Turn that off in Settings.
- Maps come from Apple, so Apple sees which area a map shows.
- Garmin allows a key to be used only by its owner, and only for non-commercial purposes. Do not share yours.

Kulvar is not affiliated with Garmin. Demo routes © OpenStreetMap contributors.

## License

[MIT](LICENSE)
