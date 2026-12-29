# Architecture

A SwiftUI app over a package with no interface code. Inside the package, dependencies point one way.

| Module          | Job                                                          | Depends on                  |
| --------------- | ------------------------------------------------------------ | --------------------------- |
| `KulvarModel`   | `Activity`, `Sport`, `Track`                                 | nothing                     |
| `KulvarFIT`     | reads and writes FIT files, opens Garmin's ZIPs, writes GPX  | Model                       |
| `KulvarGarmin`  | API client, token, pacing, Keychain                          | Model, FIT                  |
| `KulvarStorage` | SQLite through GRDB, folder of FIT files, backup folder      | Model                       |
| `KulvarSync`    | decides what to fetch, save and delete                       | FIT, Garmin, Storage        |
| `KulvarStats`   | totals, comparisons, track profiles, power; pure functions   | Model                       |
| `KulvarDemo`    | an invented athlete behind a stand-in Garmin server          | Model, FIT, Garmin          |

In `App/`, `Model/AppModel.swift` holds the shared state, `Design/` the look, and `Features/` one folder per screen.

## Decisions worth knowing

**Each device syncs from Garmin.** The SQLite file is never put in iCloud: two devices writing to one synced file can corrupt it.

**Wall-clock time is stored as UTC.** `Activity.localStart` keeps a run on the day it was run, wherever it is viewed. Read it only with `Calendar.training`, whose weeks start on Monday.

**Garmin's original JSON is kept**, without the owner's profile fields, so a new feature can use old activities without another download. FIT files are kept for the same reason and parsed when an activity is opened.

**Nothing is deleted on a hunch.** The list can shift while its pages are read. An activity missing from it is looked up by ID and removed only when Garmin answers 404.

**One request at a time, one second apart.** Garmin does not publish its limit. On 429 or a server error the client waits, longer each time, and follows `Retry-After`. Pages hold 100 activities; a request for 1,000 was answered with an error in December 2026.

**The FIT reader is our own.** Garmin's Swift SDK has a license that does not allow passing it on in an open source repository. We read four message types, so a small reader is enough. It keeps what it can from files cut short.

**Multisport activities count once.** Garmin lists the whole race as one entry, and Kulvar counts it under Multisport rather than splitting it into swim, bike and run.

**Unfinished periods are cut.** This year to date is compared with the same number of days of last year.

**The backup folder is only ever added to.** Files are recognised by the activity number at the end of their name, so renaming the rest is safe. A stopped or failed sync still copies what arrived.

**The power curve has two sources.** An activity's own curve comes from its file. The 90 days before it come from the bests Garmin sends with the list, so no other file has to be read.

**Training load is partly estimated.** Garmin leaves it out of older activities. `TrainingLoad` fills the gaps from time in heart rate zones, or from duration, scaled by the median of the athlete's own known loads per sport. Without that, form would jump on the day the first load appears.

**Goals live in the app's preferences**, not in the database, which holds only what can be fetched again.

**Updates come through Sparkle, from GitHub releases.** The Mac app is signed ad hoc, so trust rests on Sparkle's EdDSA signature: the public key is in `project.yml`, the private one in the repository's secrets. Losing it means installed copies can no longer be updated. The build number is the number of commits, and debug builds never update themselves.

**Colours.** Sport colours were checked for contrast and colour-blind separation on the card colour, in stacking order. Gradient colours run from cool downhill through neutral to warm uphill. More training is not marked as good or bad.

## Tests

- `Packages/KulvarCore/Tests`: every module, and the whole pipeline once from key to drawn profile.
- `UITests`: connecting, reports and activities on the real app. `-demo-server` and `-demo` replace only the network, so the client, ZIP, FIT, database and sync code are the real ones. No test touches a real account or the Keychain.
