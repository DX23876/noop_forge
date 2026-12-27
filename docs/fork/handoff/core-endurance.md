# Endurance in the core: best times, map, heat form, reserve

Written 2026-12-26 for whoever builds the pages on the iPhone and on Android. Logic and storage are in the shared core,
with tests. No screen, no setting, no request to a weather service was added. All texts are in
[`core-endurance-strings.md`](core-endurance-strings.md), in English and German.

| Part | Analysis migration required | Storage |
|---|---|---|
| 1. Best times and stretches | no | `v138-route-digests`, table `routeDigest`; named stretches in the race records (`stretch`) |
| 2. Map of all ways | no | none of its own; private places in the race records (`privacyPlace`) |
| 3. Heat form | no | none of its own; the wearer's answers in the race records (`heatAnswer`) |
| 4. Reserve | no | none |

**`routeDigest` is a derived table.** It has its own rebuild step, `AnalysisRecipe.RebuildStep.routeDigests`, just before
`publish`. The recipe version was **not** bumped: no existing value goes stale, and the table fills itself. So the step runs
with the next rebuild that another change causes. A later change to the cleaning or to the best times raises
`RouteDigests.version` instead, and the rows are worked out again by themselves. v136 has since been taken by the meal
plan ([`core-everyday.md`](core-everyday.md)).

The branch is `cloud/core-endurance`, cut from `cloud/core-round-b`. The machine it was built on may push only to
`claude/charming-mayer-28wsf1`, so that is its name on the server.

**The translation gate does not see these texts.** The four files with words (`RouteText`, `WayBook`, `HeatBook`, `ReserveBook`)
carry the marker `// i18n: data`, as other core files with catalogue phrases do. Without it `Tools/i18n_audit.py` fails, with
it nothing warns that the 64 texts are missing from the catalogue, and a screen would show English. The same is true of
round B (`SoberText`, `SoberSafety`, `CycleForecast`, `MedalText`). Enter the texts of both lists before the first page ships.

## How to call it

As in `core-round-b.md`: Swift functions on the iPhone, `CoreCall` operations on Android, `now` and `timeZone` with every call,
a refusal answers `{"error": "<name>"}` and sometimes `text`. A workout is named by `deviceId`, `startTs`, `sport`. A
`sessionId` or `id` of a session is `device|start|sport`. `family` is `running` or `cycling`. A line is an encoded polyline.

## 1. Best times and repeated stretches

Swift: `RouteDigests`, `RouteBook`, `RouteText` (StrandCore); `RouteTrack`, `BestTimes`, `RouteStretch` (StrandTraining).

| Operation | Arguments | Answer |
|---|---|---|
| `routes.refresh` | `files` (iPhone only), `limit` | `left` rows still to do, `due` workouts whose timed points are wanted |
| `routes.put` | workout, `points: [{lat, lon, ts, accuracyM?, segment?}]`, `ts` in seconds | `ok` |
| `routes.best` | `family` | `boards` with `title`, `places` 1 to 3 (`seconds`, `day`, `sessionId`, `startTs` inside the session), `sessions`; `methodText`, `withoutTimesText`, `emptyText` |
| `routes.session` | workout | best times of this session, `place` when it is among the best three |
| `routes.stretches` | `family` | `named` and `found`, each with `rows` (`seconds`, `day`, `place`), `secondsToPrevious` |
| `routes.nameStretch` | `stretch` as it came, `name` | the stretch; also renames |
| `routes.markStretch` | workout, `fromM`, `toM`, `name` | the stretch |
| `routes.forgetStretch` | `id` | `ok` |

**What the phones must do.** Timed points live outside the database. After the app starts and after a workout is saved, call
`routes.refresh` until `left` is 0, then read the points of each workout in `due` and hand them over with `routes.put`.

- iPhone: points from `RoutePointStore` (`tMs / 1000`, `accuracyM`, `segment`), lines from `RouteStore` as `files`, keyed
  `start|sport`.
- Android: points from `RoutePointStore.kt` (`tMs / 1000`). Lines are already in the database.
- A workout without a points file: call `routes.put` with an empty list, then it is not asked for again.

**States to draw:** no best times yet; boards; some sessions without times (`withoutTimesText`); no stretch yet; found stretches
without a name; named ones. Refusals: `noName`, `length`, `noRoute`.

## 2. Map of all ways

Swift: `WayBook`, `WayText` (StrandCore); `WayMap`, `PrivacyPlace`, `RoutePrivacy` (StrandTraining).

| Operation | Arguments | Answer |
|---|---|---|
| `ways.map` | `families`, `year`, `detailM` (coarser when zoomed out), `forSharing` | `page.map.lines` (`polyline`, `uses`, `level` for the colour), `bounds`, `sessions`, `maxUses`; `page.years` and `families` (with words) for the filters; `usualBounds`, where most of it lies and the map opens; `emptyText` |
| `ways.places` | | `places`, the smallest, largest and usual radius, `text`, `limitText`; `unreadableIds` with `unreadableText` |
| `ways.savePlace` | `id` (to change one), `name`, `lat`, `lon`, `radiusM` | the place |
| `ways.deletePlace` | `id` | `ok` |
| `ways.shareLine` | `polyline`, `toleranceM`, `showEnds`? | `polylines`, none to several, or `emptyText`; `shownMeters` |

**The rule for every shared picture** is one for the whole app (`SharedGround`, described in
[sharing, 1](core-sharing-and-voice.md)): `ways.map` with `forSharing` and `ways.shareLine` also hide the start and the end of every way when no
place is marked. Ask `share.workout.place` with `map: true` or the `polyline` first. The existing share picture on the iPhone has to use it too and does not yet. It can return several pieces: never join them with a line. If a
stored place cannot be read, sharing is refused (`unreadable`) and nothing is drawn.

**States to draw:** no ways, no ways for this choice, the map; private places empty or listed; nothing left to share.

## 3. Heat form

Swift: `HeatBook`, `HeatText`, `RaceSources.suggestHeat` (StrandCore); `HeatLoad`, `HeatForm`, `RaceSetup.suggestHeat`,
`RaceSetup.forgetHeatAnswer` (StrandTraining).

| Operation | Arguments | Answer |
|---|---|---|
| `heat.read` | `weather: [{lat, lon, ts, conditions}]`, every hour the phone has | `page.state`, `page.sessions`, `page.needs`, `page.questions`, `title`, `line`, `daysText`, `methodText`, `sunText`, `missingText`, `askText`, `suggestionText`, `pulse` |
| `heat.answer` | workout, `hot` true or false, or left out to take it back | `ok` |
| `heat.advice` | `conditions`, `lat`, `lon`, `usedToHeat` | `load`, `heatClass`, `advice`, `text` |

`conditions` are the fields of `RaceConditions`; new and optional are `radiationWm2` (sunlight on level ground) and `cloud`
(0 to 1).

**Weather.** The core fetches nothing. Since 2026-12-26 it keeps one yes or no for the weather of past workouts, shared with the fitness reading: `askWeather` says
when to ask, and `needs` stays empty before a yes ([`core-gaps.md`](core-gaps.md), 6). `needs` lists places rounded to about 10 km and full
hours. Once the wearer has agreed to a request, the page fetches exactly those, stores them on the phone and passes them
with the next `heat.read`. Ask for sunlight or cloud too: today's request does not, and without them the sun counts as a
clear sky, which `sunText` says.

**The race form.** `RaceSources.suggestHeat(state)` or `RaceSetup.suggestHeat(used)` fills `usedToHeat` and never overrules an
answer. Nobody calls it yet, because that belongs into `Strand/Screens/RaceFormModel.swift`, a screen file both phones share:
call it where the form opens, and show `suggestionText` while `heatFrom` is `sessions`. Setting the switch is already the
wearer's answer. `forgetHeatAnswer` goes back to the suggestion.

**States to draw:** `none`, `building` (`daysToGo`), `used`, `fading` (`daysSinceHeat`); `course` holds one value per day for a
curve; weather missing; a question for a session without a place; the pulse `lower`, `same` or `higher`, always with
`reasonText`; `advice` `none`, `care` or `against`. `against` stands on its own and may not be softened by the heat form.

## 4. Reserve in hard intervals

Swift: `ReserveBook`, `ReserveText` (StrandCore); `EffortReserve` (StrandTraining). New: `SensorRecording.power()`.

| Operation | Arguments | Answer |
|---|---|---|
| `reserve.read` | `maxHR` | `reserve` (`lastingW`, `capacityJ`, `efforts`), `title`, `explainText`, `aboutText`; or `refusal`, `title`, `text` |
| `reserve.live` | `reserve` from above, `at` | `percent`, `left`, `watts`, `secondsLeft`, `recent` (ten minutes, a value a second), `text`, `lastsText`, `silentText`, `tooLowText`; `null` without power |
| `reserve.ride` | workout, `maxHR` | `course.left` (a value a second from `course.firstTs`), `course.lowest`, `course.lowestTs`, `efforts` with `text`, `lowestText`, `tooLowText`; or `refusal` |

`reserve.read` goes through eight weeks of rides. Call it once when a ride begins and keep the answer for that ride.
`reserve.live` is meant for once a second and reads the running recording, so nothing is lost when the app is closed and comes
back.

**States to draw:** a share with "about"; used up; the time left at this power; no reading; the wearer went on past empty;
"Not enough hard rides yet" with what is missing. Refusals: `noPower` and those of `ThresholdRefusal`.

## Decisions the owner might want to change

**Best times**

1. Pauses count. The time is from the first to the last metre, as in a race.
2. Distances: running 1 km, 1 mile, 5 km, 10 km, half marathon, marathon; cycling 5, 10, 20, 40 and 100 km.
3. A route up to 1.5 percent short of a distance still counts and its time is scaled up, since a recorded race is often a
   little short.
4. Positions with a stated accuracy worse than 50 m, jumps, and stretches ridden in a vehicle are left out. A pace no human
   runs gives no best time.
5. A stretch is found after four uses, 0.5 to 5 km for running and 1 to 15 km for cycling, at most twelve, in the newest 300
   sessions. Marked by hand it may be 300 m to 60 km long.
6. A route without times is on the map only and can make no best time.

**Map**

7. A private circle has 200 m to 2 km, usually 500 m. Its middle is drawn once, 35 to 75 m from the place, and stays there
   whatever the size. The same door gets the same middle again after deleting it: the phone keeps the middle of a deleted
   place, without its name. So pictures with different sizes say no more together than one alone, which is that the place lies
   within 75 m of the middle. The review of 2026-12-26 found that the first rule, a share of the radius, gave the place away.
8. Distance and time on a shared picture still count the whole session, so they hint at how much is hidden. Exported files
   hold the whole route. The text says both.
9. Private places apply to every sport and are not hidden on the wearer's own map.
   Deleting the data of one strap takes its routes and best times along, but not named stretches, private places and answers
   about heat: those belong to the wearer, like the race plans beside them.

**Heat form**

10. A heat day has 55 minutes or more above a heat load of 23. Shorter sessions on one day add up.
11. The form gains 18 percent of what is missing per heat day and loses 2.5 percent on a day without. "Used to heat" starts at
    0.7 (about seven days in a row) and ends below 0.5. The loss is from Daanen 2018, the other numbers are ours.
12. Extreme heat is a load above 28 and always reads as advice against training.
13. Questions are asked only for sessions of the last 14 days with at least 55 minutes, the form looks back 56 days.
14. The pulse is compared only within the same sport, at a load within 2 and a pace or power within 5 percent, the last 14
    days against the 42 before.

**Reserve**

15. The lasting power and the reserve come from one fit of the wearer's own efforts, even if the wearer accepted another
    threshold for training: the two numbers only make sense as a pair.
16. The share is shown in steps of five percent, because the estimate is rough.
17. A silent power meter keeps its last value for five seconds and then counts as a rest. `silentSeconds` says how much.
18. Going on for more than a tenth of the reserve past empty is told as "you can do more than your stored rides show".
19. A stored ride is judged by the eight weeks up to its own day, so an old ride does not change with today's form.
20. The core used to say that this number is never shown. `ThresholdLearning` and `science.md` topic 30 now say: never planned
    with, shown only as a rough share.

## Where the numbers come from

`science.md` topics 45 and 46 list every number with its mark. To check before release:

- **No paper was opened.** The pages of the journals and of PubMed Central were refused by the network of this machine.
  Daanen 2018, the consensus of 2015 and Skiba 2015 were checked against search results and abstracts only. The "about 60
  minutes" of a heat day could not be confirmed there.
- The formula for the natural wet bulb (Bernard and Pourmoghani 1999) and the one for clouds (Kasten and Czeplak 1980) were
  written from memory. The first was checked by numbers: against the physical method of Liljegren over 6000 made-up hours the
  heat load is 0.5 degrees off on average and at most 2.3.
- Wet bulb and globe are ported from pythermalcomfort 4.9.1 (MIT, in `ATTRIBUTION.md`) and agree with its output.

The review of 2026-12-26 and what was changed after it stand in [`core-round-b.md`](core-round-b.md).

## Not done here

- No screen, no request for past weather, no catalogue entry, no other language than English and German.
- The existing share picture does not use the private places yet.
- Not built with Xcode and not built for Android. No Kotlin was changed or generated.
- Nothing was tried with a real power meter or a real recording. The tests use made-up rides and routes.
