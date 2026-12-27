# A year in sport, and the trial for routes without network

Written 2026-12-26 for whoever builds the pages on the iPhone and on Android. The year is in the shared core, with tests. The
routes began as a trial. **The smaller version it recommends was built afterwards:** see "Own routes for today" and "Loops from a
region" in [`core-training-care.md`](core-training-care.md). Section 2 keeps the result of the trial as it was. No screen and no setting was added. The texts are in
[`core-year-routes-strings.md`](core-year-routes-strings.md), in English and German.

| Part | Analysis migration required | Storage |
|---|---|---|
| 1. Year in sport | no | none, read on demand |
| 2. Trial for routes | no | none |

The branch is `claude/stoic-wozniak-e9kimg`, cut from `claude/charming-mayer-28wsf1`: the machine it was built on works on its
own branch name, so there is no `cloud/core-year-routes`.

**The translation gate does not see these texts.** `YearText.swift` carries the marker `// i18n: data`, as the files of the
endurance package do. Enter the list into the catalogue before the page ships, or a German phone shows English.

## 1. Year in sport

Swift: `YearInSport`, `YearText` (StrandCore, folder `Year`). Android: `year.read` (`CoreYear`).

### How to call it

iPhone: `YearInSport.source(…)` once, then `YearInSport.read(source, year:reader:)` for each year the wearer looks at, and
`page.forSharing(includeHealth:)` for a picture. The source holds everything already read, so going from year to year is quick.

Android: `year.read` with `now`, `timeZone` and

| Argument | Meaning |
|---|---|
| `year` | the running year when it is missing |
| `forSharing` | the safe version |
| `includeHealth` | with `forSharing`: keep resting heart rate and HRV. Default no |
| `dismissedWorkouts` | as for the other training operations |

The answer holds `page` (the plain `YearInSport`), `title`, `chapters` (each with `chapter`, `title`, `line`, `nameText`, `items`
with `nameText` and `title`), `beforeText`, `bestEverText`, `emptyText`, `undecidedText`, `shareNoteText`, `shareHealthText`.
Errors: `args` for a year outside 1 to 9999, `read` when the store cannot be read. A failed read is never an empty year.

**Before the first call** run `routes.refresh` as the page of best times does. The best times come from the same table.

### The chapters

In this order. `value` is the one big number, `months` twelve values for a curve, `basis` of `basisOf` what the number rests on.

| Kind | Value | Also | Where the number comes from | Left out below |
|---|---|---|---|---|
| `time` | minutes | `months` | `YearReview.training`, the year letter | 10 sessions, then the whole year is empty |
| `distance` | kilometres | `months` | the rows the cardio page counts | 5 sessions with a distance |
| `climb` | metres | `months` | `WorkoutElevationRow.resolve`, the workout page | 5 sessions with a climb and 100 m |
| `days` | days | `months`, `dates` | `Medals.trainingDays` | 10 days |
| `weeks` | weeks | `dates` (Mondays) | `Medals.weeksOfTraining` | 4 weeks |
| `strongestMonth` | minutes | `month`, `months` | `YearReview.training` | 3 months with training, or a tie |
| `sport` | sessions | `name`, `items` all sports | fused sessions | 10 sessions |
| `exercise` | sessions | `name`, `items` first five | `TrainingHistory.trainedTemplates` | 5 sessions |
| `partOfDay` | sessions | `name`, `hours`, `items` | hours of `RhythmAge.PartOfDay` | 10 sessions, or a tie |
| `bestTimes` | how many | `items`: distance, seconds, day, `isBestEver` | `BestTimes.boards` | none in the year |
| `records` | how many | `items`: name, value, before, `times`, day | `Medals.rises` | none in the year |
| `restingHeartRate`, `hrv` | average | `months` | `YearReview.monthMeans` | 3 months with enough readings |
| `medals` | how many | `items`: kind, name, day | `Medals.reconcile` | none in the year |

The limits stand in `YearInSport.Rules`. They are assumptions.

### Decisions

- **Sessions are the ones Training shows** (`TrainingSessionResolver`): a run recorded by the strap and a watch and imported from a
  file is one. Pairs that wait for the wearer's answer count twice until then, as everywhere else. `undecided` says how many,
  `undecidedText` asks for the answer.
- **A running year is compared with the same days of the year before.** `before` is there only when training was on record in the
  first 31 days of the earlier year and both years pass the limit of the chapter. Distance and climb also need about the same
  share of measured sessions (within 20 points). Heart values need three shared months and most months in both years.
- **An empty month is nil, a month without training is 0.** Nil means: still to come, before the first training on record, or too
  few readings. Do not draw nil as zero.
- **A week belongs to the year of the day that completed it**, as its medal does. No week is in two years.
- **Climb is that of the shown recording.** When the strap's recording has a climb and the shown copy from a watch has none, the
  year has none either, because the workout page shows none. If that is to change, change `WorkoutElevationRow.resolve`.
- **The favourite sport** has the most sessions, then the most time. `WorkoutsView` keeps the same rule as private code
  (`sportGroups`). When the page is built, let it call `YearInSport.sports` instead.
- **Reading a year awards no medal** and marks none as seen.
- **A medal shows a number only for counts.** A record goes on rising after its medal, so its number would not be that day's.
- Hours of the day follow the phone's time zone of now. A session in another time zone is shifted.
- No comparison with other people exists in the type.

### Sharing

`forSharing` leaves out: every name the wearer wrote (a typed sport becomes its kind, "Morning run Seaside" is "Running"; an own
exercise or a goal has no name, see `YearText.hidden`), the hours and the whole chapter with the time of day, ids of sessions, waiting pairs, the list of years, and the
heart values unless `includeHealth`. Dates of days, best times and records stay.

**No route is in a year at all.** For a map picture take `ways.map` with `year` and `forSharing: true`. It applies the
one rule for shared lines ([sharing, 1](core-sharing-and-voice.md)): private places, and the start and the end of every way also without any mark. Ask
`share.workout.place` with `map: true` before. Never draw a shared picture from the page's own data.

### States to draw

Empty (`chapters` is empty, show `emptyText`); running or finished year (`isRunning`); with and without a year before; waiting
pairs; own page or shared picture; heart values on or off in the shared one.

### Speed

Ten years with 3,130 workout rows (each session twice, from strap and watch), 1,043 strength logs, best times and 3,650 daily rows:
0.4 s to read, 0.1 s for each year. Measured on a Linux server with an in-memory store, not on a phone.
`testTenYearsAreFast` prints the numbers and fails above 5 s and 1 s.

## 2. Routes without network: the trial

Kept as a record. The code has moved since: the search to `StrandTraining/Loops`, the tool to `Tools/RouteRegions`. Wishes for metres of climb and for
one stretch (`SessionRoute`) are gone, and the file has a new version.

**Question.** Can the core propose loops of a wished length and climb from a start point, out of open map data, in a few seconds
and with a file people accept?

**Answer: yes for length, ground and quiet roads. Not reliably for climb in metres, and not for hill sessions.**

### Recommendation: build it smaller

1. **First, without any map data:** offer routes the wearer has already recorded whose distance fits today's session. Route, distance
   and often climb are stored with the workout. This needs no download, no licence and no region.
2. **Then loops for running and cycling from a region file**, chosen by length and ground, plus "as flat as possible" or "hilly".
   Show the climb each loop really has. Do not ask for a number of metres.
3. **Leave out for now:** hill repeats, spoken directions, street names, walking.

Reasons for smaller: the search is fast and good, but the climb of a loop is given by the land and not by the wish, and
everything around the search is open (who publishes the files, how they get to the phone, how the way is shown). The search
itself is small enough to move into a package later: about 1,000 lines, no library.

**Decide before building.** NOOP has no server, so region files need a public place, for example attached to a release. Whoever
hosts them sees which region is loaded from which address. So: large regions, loaded only after a tap and a yes, as already
decided. The files need a new edition now and then, since ways change.

### What was measured

Real map data, no invented grid, for all numbers here (the unit tests use an invented town). Two regions of the Overture Maps
release 2026-12-16, whose ways come from OpenStreetMap, with height tiles of about 30 metres:

| | Around Heidelberg, hills and plain | Around Bremen, flat |
|---|---|---|
| Area | 58 by 61 km | 67 by 61 km |
| Ways kept | 40,200 km | 25,200 km |
| File | 4.5 MB (3.3 MB zipped) | 2.5 MB (1.8 MB zipped) |
| Without dead ends | 3.6 MB | 1.8 MB |
| Opening the file, preparing the search | 0.13 s, 0.12 s | 0.08 s, less |
| Memory of the whole process | 46 to 81 MB, of it 26 MB for region and search | 41 to 52 MB |

At this density all of Germany would be about 220 to 450 MB, so files per region are the way.

24 starts within 9 km of the middle, in town and country. Middle value, then the value nine of ten starts stay under. The counts
in the first column are starts with at least one loop worth showing (within 10% of the length, at most 15% used twice, at
most 20% beside itself), and the other columns are about the best loop of those.

| Wish | Found (H, B) | Length off | Used twice | Beside itself | Main roads | Seconds for three loops, worst |
|---|---|---|---|---|---|---|
| Run 5 km | 24, 19 | 1, 3% | 0, 4% | 0, 8% | 0, 2% | 0.04, 0.16 |
| Run 10 km | 24, 23 | 1, 2% | 0, 2% | 0, 6% | 0, 1% | 0.05, 0.12 |
| Run 15 km | 24, 23 | 1, 2% | 0, 1% | 1, 2% | 0, 1% | 0.09, 0.17 |
| Run 20 km | 24, 24 | 1, 2% | 0, 1% | 0, 3% | 0, 2% | 0.12, 0.38 |
| Ride 20 km | 23, 24 | 2, 3% | 0, 1% | 1, 9% | 0, 7% | 0.15, 0.40 |
| Ride 40 km | 24, 24 | 2, 2% | 0, 1% | 1, 2% | 2, 7% | 0.32, 0.95 |
| Ride 60 km | 24, 24 | 1, 2% | 0, 1% | 1, 2% | 1, 5% | 0.54, 1.41 |
| Ride 80 km | 24, 24 | 1, 2% | 0, 1% | 0, 2% | 1, 6% | 0.83, 1.85 |

Each cell shows the worse of the two regions. (H, B: Heidelberg, Bremen.)

- **Time** is one thread of a server at 2.1 GHz. **It was not measured on a phone.** Even at four times as long the worst ride
  stays under eight seconds and a run under two. `loops(until:)` ends a search at a given moment with what it has.
- **Ground.** Rides asked for firm ground: 93 to 97% paved or stones in the middle. Runs asked for soft ground: 82% soft around
  Heidelberg and only 34% around Bremen, where there is little of it. About four ways in ten carry no surface in the data. A path or
  track without one counts as soft, a street without one as neither.
- **Climb.** Ten kilometres with a wished climb. Met means within 30 m or 20%, and the length within 5%:

  | Wished climb | Middle of Heidelberg, on the slope | Bremen |
  |---|---|---|
  | 40 m | 11 of 24 | 23 of 24 |
  | 100 m | 6 of 24 | 2 of 24 |
  | 200 m | 6 of 24 | 0 of 24 |
  | 300 m | 16 of 24 | 0 of 24 |

  On a slope there is no flat loop, on a plain no hilly one. The climb a loop is said to have is another matter: worked out anew
  from the height tiles it agreed within about 10% for hilly loops and within 34 m for flat ones. **It was not compared with a
  recorded run.**
- **Turns.** The first version turned 5 to 8 times a kilometre. With a price on turns it is about 2 at junctions when running and 1 when
  riding. Ten kilometres are still some 20 turns, so the wearer needs a line on the screen.
- **Start.** The way to the first junction is 62 to 80 m in the middle and up to 227 m for nine of ten.
- **Checked from outside:** `check_loops.py` read 18 loops against the source data with none of the trial's code. All close,
  length within 1%, not one of about 5,600 points off a way.
- **Looked at on a map:** loops are sensible, with small hooks at the turning points now and then.

**Weak points.** Short runs in open country (5 of 24 starts around Bremen get nothing for 5 km, which is said and not covered up).
Private ways that the map does not mark as private. Closed ways, ice, darkness and traffic are unknown. Nobody has run one of
these loops yet: ten of them outside come before any release.

### The session of the day

`SessionRoute.wish(for:easyMetersPerSecond:)` reads a `StudioSession`. The length is the sum of its steps at the wearer's own easy speed,
faster steps faster. All shares are assumptions.

| Session | Climb, metres per km | Ground, run | Ground, ride | Needs |
|---|---|---|---|---|
| Recovery | 3 | soft | firm | |
| Easy | 6 | soft | any | |
| Long | 10 | any | any | |
| Even and brisk | 4 | firm | firm | a flat stretch as long as one block, at least 1.5 km (run) or 5 km (ride) |
| Intervals | 4 | firm | firm | a flat stretch as long as one repeat, at least 800 m or 2 km |
| Hills | open | any | any | a steady rise of 4 to 12% long enough for one repeat, at least 100 m. The repeats do not count for the length |

No wish for another sport, a treadmill or a race.

Starts whose best loop fits in everything (length within 5%, not much hillier than wished, the stretch is there), of 24:

| Session | Plain by Heidelberg | Middle of Heidelberg, on the slope | Bremen |
|---|---|---|---|
| Recovery run 30 min | 19 | 11 | 18 |
| Easy run 45 min | 23 | 11 | 21 |
| Long run 100 min | 24 | 12 | 23 |
| 2 x 12 min even, run | 23 | 11 | 23 |
| 5 x 3 min fast, run | 23 | 12 | 23 |
| 10 x 1 min uphill, run | 13 | 21 | 10 |
| Easy ride 90 min | 24 | 12 | 24 |
| Long ride 180 min | 23 | 23 | 24 |
| 3 x 12 min even, ride | 24 | 11 | 24 |

So the mapping works where the land allows it. On a slope the page has to say "hillier than the plan wants" and let the wearer
choose. For hill sessions a hill search of its own ("the best hill near you") would do better than a loop.

### How the search works

One search from the start finds the good way to every junction. For eight headings two turning points make an even triangle with the start. The
second and third side are searched with every way near the ones already taken made dear. Spurs are cut off, and the triangle
grows or shrinks until the length fits. If the climb is off, it looks again with hills made dear or cheap. There is no
chance in it: the same wish gives the same loops.

### Libraries and formats looked at

| | Licence | Why not taken |
|---|---|---|
| BRouter | MIT | Works offline with heights, but in Java: no use to the Swift core |
| GraphHopper | Apache 2.0 | Has round trips, Java, large files |
| Valhalla | MIT | C++, tiles for offline use, large to build into both apps, no round trips by climb |
| OSRM | BSD 2 | C++, made for servers, large memory |
| RoutingKit | BSD 2 | C++, only the shortest way, not loops |
| Own format and search | ours | 4.5 MB for a region, about 1,000 lines, no library |

The licences were read in the projects' repositories. No code was copied from any of them.

**Map data** is under the Open Database License. The app has to show "© OpenStreetMap contributors" where a route is offered, and the
region files fall under the same licence, so they must be offered to everyone. The height tiles are put together from several public
sources that each ask to be named. Collect that list before the first release.

The usual servers for map extracts were blocked from this machine, which is why the same ways were read from Overture Maps.

## What was tested, and what was not

- `swift test` on Linux: StrandAnalytics 4,048 tests and NoopCoreJNI 1,089 tests without failure. StrandCore 2,185 tests with one
  that fails here for a reason of this machine: `BackupArchiveTests.testARestoreThatCannotLandLeavesTheStoreAndCanBeRetried` takes the
  write permission from a folder, and the machine runs as root, who may write anyway. The file is untouched by this work. One more
  (`CollectorStandardHRContactTests.testContactOnlyBatchAutoFlushesAtThreshold`) failed once under load and passed when run again.
- The trial: 11 tests without failure at that time. No workflow runs them.
- SQLite was version 3.54.1 with snapshots, not the pinned 3.53.4, whose server was blocked. The signature of the Swift toolchain
  could not be checked for the same reason.
- **Not done:** a build with Xcode or for Android, and anything on a phone.
