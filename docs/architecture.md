# Architecture

A SwiftUI app over a package with no interface code. Inside the package, dependencies point one way.

| Module          | Job                                                          | Depends on                  |
| --------------- | ------------------------------------------------------------ | --------------------------- |
| `KulvarModel`   | `Activity`, `Sport`, `Track`, what is measured by the day     | nothing                     |
| `KulvarRecording` | a recording as readings: zones, climbs, best times and power | Model                      |
| `KulvarFIT`     | reads and writes FIT files, opens Garmin's ZIPs, writes GPX  | Model                       |
| `KulvarConnect` | the door to the network, pacing and retries, Keychain        | nothing                     |
| `KulvarGarmin`  | API client and token                                         | Model, Connect, FIT         |
| `KulvarHealth`  | reads Apple Health on iPhone and iPad, builds tracks, zones, bests | Model, Stats                |
| `KulvarPolar`   | API client, sign-in, turns sessions into activities and tracks | Model, Connect, Health    |
| `KulvarStorage` | SQLite through GRDB, folder of FIT files, backup folder      | Model                       |
| `KulvarSync`    | decides what to fetch, save and delete                       | FIT, Garmin, Health, Polar, Storage |
| `KulvarStats`   | totals, comparisons, track profiles, power; pure functions   | Model                       |
| `KulvarWorkouts` | workouts and their files, exercises, drills, the player, moving figures, route planning | Model, Connect, FIT, Stats |
| `KulvarMCP`     | tools and chat views for AI assistants, Mac only             | Stats, Storage, MCP SDK     |
| `KulvarDemo`    | an invented athlete behind a stand-in Garmin, Polar and Apple Health | Model, FIT, Garmin, Health, Polar |

`App/` is laid out by what its parts do:

- `Composition/` makes every part once and ties them together (`AppContainer`). What the app touches outside itself, such as the Keychain, settings, folders, servers and Apple Health, comes in through `Dependencies`, so tests put their own in its place.
- `Stores/` hold what screens show, each one thing: the connected account (`SessionStore`), the training, and what a person made by hand.
- `Services/` do the work: syncing, widgets, reminders, iCloud, export.
- `Navigation/` is the way between screens, `Features/` has one folder per screen, with a model beside the larger ones, and `Design/` the building blocks they share.

A new account is complete in a folder of its own before the former one is given up. Work that belongs to an account ends before the next one opens, and a late result is dropped.

`Shared/` is compiled into the app, the widgets and the watch. `isWideLayout` decides between one column and two: always two on a Mac, and on an iPad unless its window is narrow. `Watch/` is an app of its own that shares `Shared/` and the widget views in `Widgets/Shared/`.

## Decisions worth knowing

**Each device syncs from Garmin.** The SQLite file is never put in iCloud: two devices writing to one synced file can corrupt it.

**iCloud carries what was made by hand, item by item.** `PersonalData` turns goals, races, notes, gear and workouts into named JSON texts. A `Ledger` holds them with the time each last changed, which it finds out by comparing, so the models know nothing of syncing. Every device writes one file with its ledger to the iCloud container and reads those of the others; no file has two writers, so there are no conflicts to solve. The later change of an item wins, and deletions are kept as changes. An item written by a newer version is passed on untouched. An export carries the same items.

**One source at a time.** `TrainingSync` has three implementations, `SyncEngine` for Garmin, `HealthSync` for Apple Health and `PolarSync` for Polar. Garmin Connect also writes its workouts to Apple Health, with less in them, so both at once would need every session matched. Each account has a database of its own, which carries the name of its source and is opened for no other.

**Single measures can come from elsewhere.** Sleep, heart rate variability, resting heart rate and steps are read through `DailySource`, and on an iPhone or iPad each can be taken from Apple Health instead (`HealthDays`). `dailyHealth` keeps both origins apart, and a measure is only ever shown from one: the same steps may be in both, and heart rate variability is not worked out the same way everywhere.

**Apple Health says less than Garmin, so Kulvar works out the rest.** After the list, the readings of each workout are read once for zones, fastest splits and best power, and stored in the same terms as those of Garmin, so records and the power curve look in one place (`activityBest`). A workout from the last day is read again at each sync, since a watch can deliver readings late. Tracks are never copied: they are read from Health when shown.

**An empty Apple Health deletes nothing.** iOS does not tell an app that permission was refused or taken back; the list is just empty. A locked iPhone cannot be read at all, which counts as "later" and not as an error.

**Health data stays out of iCloud**, as Apple requires, so the iPhone's files are marked to be left out of its backup.

**A shared picture has no map.** The route is scaled to fill its space, so it shows a shape and not an address.

**Wall-clock time is stored as UTC.** `Activity.localStart` keeps a run on the day it was run, wherever it is viewed. Read it only with `Calendar.training`, whose weeks start on Monday.

**Polar lists 90 days at once and details one day at once.** So the list comes first and each training day is then asked for once. What comes back is written as a FIT file, and maps, exports and backups need not know where a session came from. An edit shows in the session's `modified` time and has the day read again.

**Polar signs in through a page of the website.** Polar documents only web addresses to return to, so `docs/polar.html` hands its answer to the app. The code in it works once and only with the client secret, which never leaves the app. Every refresh replaces the refresh token, so only one runs at a time and the new token is saved before it is used.

**Garmin's original JSON is kept**, without the owner's profile fields, so a new feature can use old activities without another download. FIT files are kept for the same reason and parsed when an activity is opened.

**Nothing is deleted on a hunch.** The list can shift while its pages are read. An activity missing from it is looked up by ID and removed only when Garmin answers 404.

**One request at a time, one second apart.** Garmin does not publish its limit. On 429 or a server error the client waits, longer each time, and follows `Retry-After`. Pages hold 100 activities; a request for 1,000 was answered with an error in December 2026.

**The FIT reader is our own.** Garmin's Swift SDK has a license that does not allow passing it on in an open source repository. We read four message types, so a small reader is enough. It keeps what it can from files cut short.

**Multisport activities count once.** Garmin lists the whole race as one entry, and Kulvar counts it under Multisport rather than splitting it into swim, bike and run.

**Unfinished periods are cut.** This year to date is compared with the same number of days of last year.

**The backup folder is only ever added to.** Files are recognised by the activity number at the end of their name, so renaming the rest is safe. A stopped or failed sync still copies what arrived.

**The power curve has two sources.** An activity's own curve comes from its file. The 90 days before it come from the bests Garmin sends with the list, so no other file has to be read.

**Training load is partly estimated.** Garmin leaves it out of older activities. `TrainingLoad` fills the gaps from time in heart rate zones, or from duration, scaled by the median of the athlete's own known loads per sport. Without that, form would jump on the day the first load appears.

**Widgets read a digest, never the database.** After each sync the app writes `TrainingDigest`, one small JSON file. The week, form and countdowns are worked out from it when a widget is drawn, so they stay right on days without a sync. On the iPhone the file is in an app group. On the Mac an app group needs a paid Apple account, so it is in `~/Library/Application Support/Kulvar Widgets`, which both sandboxes are allowed to use.

**The watch shows the same digest.** The iPhone hands it over with `updateApplicationContext`, which keeps only the newest and delivers it when the watch is in reach. It is compressed, because the system takes about 260 kB. The watch keeps it in its own app group, where its complications read it, and never talks to Garmin or Apple Health.

**Goals and races live in the app's preferences**, not in the database, which holds only what can be fetched again.

**Workouts are apart from activities.** They live in one JSON file, `Workouts.json`, with the last weight per exercise. Changing the source deletes activities, never these. A file that cannot be read is renamed, not overwritten.

**Notes, gear and race marks are in a journal.** `Journal.json` lies beside `Workouts.json` and follows the same rules. Its entries belong to an activity's number, and that changes with the source, so an entry also keeps the start time: after a switch it moves to the activity that began within 90 seconds. A default is stored as a sport and a day, not written into each activity, so changing it takes one line.

**Running dynamics come from the FIT file.** Averages are read from Garmin's JSON, which is kept, so older activities show them without another download. The charts come from the recording. Kulvar gets none from Polar or Apple Health, so the card stays away there.

**Figures are worked out, not filmed.** A movement is a function from time to a pose, and one skeleton draws them all, in light and dark and at any speed. Exercises are matched to 56 patterns by name; one that fits none is shown without a figure rather than with a wrong one. The pictures of the exercise dataset have another license and are not used.

**Route servers are run by volunteers.** So requests go one at a time, a second apart, and Valhalla and BRouter stand in for each other. Answers stay in the drawing's history, so undoing asks nothing. The demo and the tests use `DemoRoads`, which answers on the device.

**Kulvar uploads nothing.** Garmin's personal key only reads, and TrainingPeaks and Zwift open their doors to companies. So the app makes the file and shows the steps. An Apple Watch takes workouts directly, through WorkoutKit.

**AI assistants get two doors and one key.** An assistant on the same Mac starts the app's own program with `--mcp` and talks over standard input and output: no window, and it works while the app is closed. It opens the database read only. Anything else can use `http://127.0.0.1:47831/mcp` while the app is open. Access is checked on every request, so turning it off or renewing the key works at once. The key is in the app's preferences rather than the Keychain: assistants store it in plain files anyway, and a background process must never bring up a Keychain question.

**A tool gives two things.** Facts are for the model: English names, fixed units, and nothing where nothing is known. The view is for the person, in their language, and travels in `_meta` so that it does not fill the model's memory. `view.html` draws whatever a view describes and loads nothing from the internet. Positions leave neither way; a route is scaled into a square first.

**Updates come through Sparkle, from GitHub releases.** The Mac app is signed with a Developer ID and notarized, and each update carries Sparkle's EdDSA signature as well: the public key is in `project.yml`, the private one in a Keychain. Versions up to 0.9.1 were signed ad hoc and trust that signature alone, so losing the key means they can no longer be updated. The build number is the number of commits, and debug builds never update themselves.

**Colours.** Sport colours were checked for contrast and colour-blind separation on the card colour, in stacking order. Gradient colours run from cool downhill through neutral to warm uphill. More training is not marked as good or bad.

## Tests

- `Packages/KulvarCore/Tests`: every module, and the whole pipeline once from key to drawn profile.
- `UITests`: connecting, reports and activities on the real app. `-demo-server` and `-demo` replace only the network and Apple Health, so the client, ZIP, FIT, database and sync code are the real ones. No test touches a real account or the Keychain.
- `AppTests`: changing accounts, broken files, late results, and the models of the larger screens, in the app on a Mac but without its windows.
