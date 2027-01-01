<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/overview-mac-dark-en.webp">
    <img alt="Kulvar on the Mac: the week in total and by sport, its days, and the distance this year" src="docs/images/overview-mac-en.webp" width="900">
  </picture>
</p>

<h1 align="center">Kulvar</h1>

<p align="center">
  <b>Every sport, one lane.</b><br>
  A free, open source app for Mac, iPhone, iPad and Apple Watch for your runs, rides, swims and strength sessions, from Garmin, Polar or Apple Health, that shows what they add up to.
</p>

<p align="center">
  <img alt="Swift 6" src="https://img.shields.io/badge/Swift-6-f05138">
  <img alt="macOS 15, iOS and iPadOS 18, watchOS 11" src="https://img.shields.io/badge/macOS_15-iOS_18_%C2%B7_watchOS_11-10191b">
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
the app talks to Garmin or Polar with your own key, or reads Apple Health on your iPhone or iPad, and keeps everything on your device.

|              |                                                                                      |
| ------------ | ------------------------------------------------------------------------------------ |
| Sports       | Run · Ride · Swim · Strength · Multisport · Walk · Yoga · Pilates · Dance · everything else as "Other"        |
| Source       | [Garmin Connect Personal API](https://developer.garmin.com/gc-developer-program/personal/personal-api) or [Polar AccessLink v4](https://www.polar.com/polar-api-v4/) on Mac, iPhone and iPad, or Apple Health on iPhone and iPad |
| Architecture | [docs/architecture.md](docs/architecture.md)                                         |

---

## What it does

### This week, fairly compared

Every sport has its own lane. A mark shows where you were on the same day last week, so a Tuesday is never
compared with a whole week. Step back to any earlier week, choose a day to see its sessions, or a sport to open its activities.

### An overview of your own

The week, your sports, the days and the year are there from the start. **Customize overview** adds form, goals, races, a two-week
calendar, the last 12 weeks of a sport, the last 12 months, weekly volume, your newest records, how much of your training was easy or hard, how many weeks in a row you trained, workouts to play, and
your weight if it is turned on, in any order. The cards of **Plan** can be ordered
the same way. Kulvar follows the light or dark look of the
system, unless you choose one in Settings.

### A training calendar

Weeks as rows, days as columns, every session in its place and the week's totals beside it. **Activities → Calendar** goes back
to the beginning. The list and the calendar can be limited to a sport, a period, your races, and a name, a place or a word from your notes.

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
what it means today. Garmin sends a load only for newer activities, and Apple Health none; the rest is estimated from heart rate zones or time, on
the scale of your own data, and the page says how many.

### Recovery and weight

Both are off until you turn them on in **Settings**, and nothing about them is read before that. **Recovery** shows sleep, heart rate
variability, resting heart rate and steps beside your training, each against your own four weeks before. There is no score. Polar tells
no resting heart rate, and sleep needs a watch worn at night. On iPhone and iPad, each of the four can come from Apple Health instead,
while your training keeps its one source. They are never added up.

**Weight** adds a goal under **Plan → Goals**. It is read from Garmin, Polar or Apple Health, or typed in, and judged by the average of
seven days. Garmin and Polar take no weight from other apps; on iPhone and iPad, what you enter can be added to Apple Health.

### Records, goals and races

The best time over each distance, the best power for each duration, the longest and the hilliest, next to this year and last
year. Or pick a year and see how much faster, longer or stronger it was than another. Goals for the week, month or year sit under **Plan**, with a mark where an even pace would be.

Add the races you are training for, from a 5K to a full-distance triathlon, with what you want from the day, a checklist for
registration, hotel and travel, and reminders for each. The next one
counts down there too, with the next thing left to arrange. **Races** lists what is open over all of them, and what is over with its
recording. **Goals** says where each is heading and how often it was reached before.

### Gear, notes and races

Add your shoes and bikes under **Plan → Gear** with their brand and model. Make one the default for a sport and it collects the distance
of every session from that day on; a bar shows how far it is from the distance at which you want to replace it. Retired gear keeps its history.

Every activity takes a note, other gear than usual, and a mark that says it was a race. A race can be matched with one in your plan, or
added to it.

### Workouts you can play

**Plan → Workouts** keeps what you take along to a session. Press play at the gym and Kulvar leads the way: the movement as a moving
figure, the weight and repetitions of last time, a rest timer, and what comes next. There are 1,324 exercises to choose from, with
instructions in English and Turkish; more than 900 of them are drawn.

The pool gets the same. 64 drills for every stroke, for turns and for open water are drawn, explained, and ready to go into a swim set.

Bike and run workouts have warm-ups, repeats and targets by power, heart rate or pace. Kulvar suggests your FTP from your best 20 minutes.

<p align="center">
  <img alt="A squat in the player" src="docs/images/play-en.webp" width="200">
  <img alt="The rest timer" src="docs/images/rest-en.webp" width="200">
  <img alt="A swimming drill" src="docs/images/drill-en.webp" width="200">
  <img alt="Three loops on the map" src="docs/images/loops-en.webp" width="200">
</p>

### Routes

Draw on the map and the line follows roads and paths, or ask for a loop of 10 km and pick one of three. Each route shows its elevation,
its climbs and the time it takes at your usual pace, and takes notes such as "water here". GPX, FIT and ZWO files open as well.

**Send** makes the file for Garmin, Polar, TrainingPeaks or Zwift and lists the steps to upload it. From an iPhone, a workout goes straight to an
Apple Watch. To a friend, it goes as a `.kulvarworkout` file.

### Widgets

This week, form, the next race, goals and the year on the Home Screen, the Lock Screen or the Mac desktop. A tap opens the
matching screen. iOS also lets Kulvar sync in the background now and then, at moments it picks itself. The Mac app is signed
without a paid Apple account, so macOS may not offer its widgets everywhere.

### iPad and Apple Watch

The iPad has room for two columns: the map with every chart on one side, details and zones on the other, upright or on its side.

On the watch, turn the crown for this week, your last session, form, goals, the next race and how many weeks in a row you trained. The
last page lets you add, remove and order them, with more to choose from: the year, easy and hard, recovery and weight. Most can go on the
watch face and in the Smart Stack too. The iPhone sends the numbers after every sync, so the watch needs no key. It only shows and does not record workouts.

<p align="center">
  <img alt="A ride on the iPad: map, charts and zones" src="docs/images/activity-ipad-en.webp" width="430">
  <img alt="This week on the Apple Watch" src="docs/images/watch-week-en.webp" width="150">
  <img alt="Days to the next race on the Apple Watch" src="docs/images/watch-race-en.webp" width="150">
</p>

### Ask your AI assistant

The Mac app is also an [MCP](https://modelcontextprotocol.io) server. Turn it on in Settings, under AI apps, pick Claude,
Claude Code, Codex, GitHub Copilot or Cursor, and paste what Kulvar shows. Then ask: "Should I go hard today?" In apps that
support MCP Apps the charts appear inside the conversation. It only reads, and map positions are never shared.

### Inside an activity

The route and its elevation share one set of gradient colours. Slide along any chart and the spot moves on the
map. Choose a lap and it stands out on every chart and on the map, with its pace, heart rate and watts.

For a closer look at the effort: a power curve against the 90 days before, time in heart rate and power zones, and heart
rate drift on sessions over 40 minutes. Pool swims show every length, with SWOLF and strokes.

Runs recorded by a Garmin show how they were run: cadence, stride length, ground contact, left and right balance, and how far you move up
and down, each with its chart and a sentence on what it means. Training effect, breathing and temperature are there when the watch measured them.

Any activity can be exported as GPX or as the
original FIT file.

### A picture to share

On iPhone and iPad, **Export → Share picture** turns an activity into a picture sized for an Instagram story or post: on Kulvar's
track, on a map or satellite picture, or on your own photo. A map leaves out the first and last 300 metres, unless you want them.
The share button in **Analysis** does the same for a week, a month or a year, with the figures, chart, sports and records you choose.
The one in **Plan → Races** makes a countdown to one race or a list of all of them, and the one in **Goals** shows how far each goal is.

<p align="center">
  <img alt="A year as a picture for a story" src="docs/images/recap-en.webp" width="200">
  <img alt="A ride on a map as a picture" src="docs/images/share-map-en.webp" width="200">
  <img alt="Choosing Apple Health or Garmin on the first screen" src="docs/images/connect-en.webp" width="200">
</p>

What comes from each source is on [one page](https://bahattincinic.github.io/kulvar/sources.html).

### Apple Health instead of Garmin

On iPhone or iPad, choose Apple Health on the first screen and Kulvar shows the workouts of your Apple Watch and of every app that
saves there. Your training there is never changed. Zones, records, climbs and kilometre laps are worked out on the device; heart rate zones come from your
date of birth. Kulvar uses one source at a time, because Garmin Connect also writes to Apple Health and everything would be there
twice. A Mac has no Apple Health data for apps, so there the source is Garmin or Polar.
Settings switches from one source to another; goals, races and workouts stay.

### Polar

**Set up Polar** on the first screen walks through it: create a free client of your own on
[Polar's page](https://admin.polaraccesslink.com), paste its ID and secret, and allow access. Polar sends routes, heart rate, power,
laps, pool lengths and its Cardio Load. Kulvar works out records and best power itself.

### The same plan on every device

Turn on **Sync through iCloud** in Settings, and your goals, races, notes, gear and workouts are the same on iPhone, iPad and Mac. When both
devices changed something, the later change wins. Activities never go to iCloud: every device reads them from their source.
A build of your own needs a paid Apple account for this.

**Settings → Export…** puts all of it in one file, with your activities and their recordings if you like. Open the file on another
device and everything is there, without another long download. It is a ZIP inside, with readable JSON and FIT files.

### A backup that only grows

On the Mac, choose a folder in **Settings → Backup and iCloud**, in iCloud Drive if you like. Every original file is copied there as
`2026-12-26 Sella Ronda 123.fit`. Kulvar never deletes from it, even when an activity disappears from Garmin.

### Garmin sync that picks up where it stopped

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
paste it, choose Apple Health on an iPhone or iPad, or look around with demo data. Garmin's keys expire after at most a year.

### On your iPhone, iPad and Apple Watch

Copy `Config/Local.xcconfig.example` to `Config/Local.xcconfig` and fill in your team and a bundle ID of your own. A free
Apple account works, but its apps stop opening after 7 days until you run them from Xcode again. The watch app is part of the iPhone app and installs with it.

## Tests

```bash
(cd Packages/KulvarCore && swift test)      # client, files, database, sync, statistics
xcodebuild test -project Kulvar.xcodeproj -scheme AppTests -destination 'platform=macOS'   # accounts, files, screens' models
Scripts/lint.sh                             # formatting; --fix applies it
xcodebuild test -project Kulvar.xcodeproj -scheme Kulvar \
  -destination 'platform=iOS Simulator,name=iPhone 16 Pro'   # end to end, against a demo Garmin
```

End-to-end tests also run on a Mac with `-destination 'platform=macOS'`. They move the pointer, and macOS asks for
permission first.

## Releasing

Give the version's section in [CHANGELOG.md](CHANGELOG.md) its date first: it becomes the release notes and what the Mac app shows about
the update.

```bash
Scripts/release.sh 0.2.0
git tag v0.2.0 && git push origin v0.2.0
gh release create v0.2.0 --verify-tag --title "Kulvar 0.2.0" --notes-file dist/notes.md dist/Kulvar.dmg dist/appcast.xml
```

The script builds the Mac app, signs it with a Developer ID, has Apple notarize it and writes the DMG and the signed
[Sparkle](https://sparkle-project.org) feed into `dist/`. It runs on a Mac that has the certificate, not on GitHub, so that the
certificate stays in one place. `Scripts/mac-app.sh` says what it needs.

## Repository layout

```
Packages/KulvarCore/   everything without an interface, one module per job
App/                   SwiftUI for Mac, iPhone and iPad
Shared/                the look and what the app, widgets and watch have in common
Widgets/               for the Home Screen, Lock Screen and Mac desktop
Watch/                 the watch app and its complications
AppTests/              tests of the app's stores and services, without its screens
UITests/               end-to-end tests and README screenshots
Config/                signing and build settings
Scripts/               icon, screenshots, website, release, translation check
docs/                  website, sitemap and llms.txt (built by Scripts/build-site.py), and architecture
```

## Your data

- The Garmin key, or the Polar client, is kept in the Keychain and sent only to Garmin or Polar.
- Activities are kept in a SQLite file and a folder of FIT files on the device. They never go to iCloud,
  unless you put the backup folder there.
- With **Sync through iCloud** on, what you made by hand is kept in your own iCloud: goals, races, notes, gear, workouts and last used
  weights. It is off at first, and Settings can delete it from there again.
- From Apple Health, Kulvar keeps totals, zones and records. Routes and heart rate curves stay in Health and are read when a workout
  is opened. On iPhone and iPad all of Kulvar's files are left out of iCloud backups.
- Sleep, steps and weight are read only once you turn them on, and never go to iCloud. What you type in is in the export file.
- Widgets read a small file with your numbers, coming races and goals. It holds no names or places of activities. The iPhone sends a copy to your watch.
- The Mac app asks GitHub for new versions. Turn that off in Settings.
- Workouts and routes you make stay in a file on the device. When you plan a route, its points go to the public servers of
  [Valhalla](https://valhalla.openstreetmap.de) or [BRouter](https://brouter.de), and heights come from public terrain tiles on Amazon.
- Maps come from Apple, so Apple sees which area a map shows.
- Garmin allows a key to be used only by its owner, and only for non-commercial purposes. Do not share yours.

Kulvar is not affiliated with Garmin, Polar or Apple. Demo routes and planned routes © OpenStreetMap contributors. Heights:
[Terrain Tiles](https://github.com/tilezen/joerd/blob/master/docs/attribution.md). Exercise texts:
[exercises-dataset](https://github.com/hasaneyldrm/exercises-dataset), MIT. All figures are Kulvar's own.

## License

[MIT](LICENSE)
