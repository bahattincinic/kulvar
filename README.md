<p align="center">
  <img alt="Kulvar on the Mac: this week by sport, the year so far and a two-week calendar" src="docs/images/overview-mac-en.webp" width="900">
</p>

<h1 align="center">Kulvar</h1>

<p align="center">
  <b>Your training, lane by lane.</b><br>
  Sync your Garmin activities to your own Mac and iPhone, and see what they add up to.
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
compared with a whole week.

### A training calendar

Weeks as rows, days as columns, every session in its place and the week's totals beside it. The overview shows this
week above last week; **Activities → Calendar** goes back to the beginning.

### Volume

Distance, time, climb and sessions per week, month or year, for all sports or one of them.

<p align="center">
  <img alt="Weekly training time by sport" src="docs/images/volume-en.webp" width="260">
  <img alt="Activities as a training calendar" src="docs/images/calendar-en.webp" width="260">
</p>

### This year against any other

Put any two weeks, months or years next to each other. If one is still running, both are cut to the same number
of days.

### Inside an activity

The route and its elevation share one set of gradient colours. Slide along any chart and the spot moves on the
map. Pace, heart rate, power, laps, heart rate zones and pool lengths are there when the watch recorded them.

### Sync that picks up where it stopped

The first sync reads your whole history; later ones take seconds. Edits and deletions from the last 30 days are
noticed too.

---

## Quick start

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

## Repository layout

```
Packages/KulvarCore/   everything without an interface, one module per job
App/                   SwiftUI for Mac and iPhone
UITests/               end-to-end tests and README screenshots
Config/                signing and build settings
Scripts/               icon, screenshots, website, translation check
docs/                  website (built by Scripts/build-site.py) and architecture
```

## Your data

- The key is kept in the Keychain and sent only to Garmin.
- Activities are kept in a SQLite file and a folder of FIT files on the device. Nothing goes to iCloud.
- Maps come from Apple, so Apple sees which area a map shows.
- Garmin allows a key to be used only by its owner, and only for non-commercial purposes. Do not share yours.

Kulvar is not affiliated with Garmin. Demo routes © OpenStreetMap contributors.

## License

[MIT](LICENSE)
