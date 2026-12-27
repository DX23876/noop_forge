# Round B in the core: sober counter, medications, cycle, medals

Written 2026-12-26 for whoever builds the pages on the iPhone and on Android. The logic and the storage of four features
are in the shared core, with tests. No screen, no notification and no setting exists yet. All texts are in
[`core-round-b-strings.md`](core-round-b-strings.md), in English and German.

Analysis migration required: no, for all four. No score, no baseline and not the body age reads any of this data.

## How to call it

- **iPhone:** call the Swift functions named below directly. A `CatalogPhrase` is a text: look up `key` in the catalogue
  and fill in `args`.
- **Android:** `NoopCoreJNI` operations through `CoreCall`, JSON in and out. The texts arrive finished in the app's
  language. No Kotlin file was changed or generated.
- Every operation takes `now` (unix seconds), `timeZone` (IANA id) and `firstWeekday` (1 Sunday to 7 Saturday). Without
  them the core uses the phone's clock and zone and Monday. Pass the zone on every call, also after a trip.
- A refusal answers `{"error": "<name>"}`. `args` means a field is missing, `write` that the database failed, `notFound`
  that the id is gone, `unknownOp` a wrong name. Other names stand below.

| Migration | Tables | Files in the readable export |
|---|---|---|
| `v134-sober-counter` | `soberHabit`, `soberStretch`, `soberEntry` | `sober_habits.csv`, `sober_stretches.csv`, `sober_entries.csv` |
| `v135-medications` | `medication`, `medicationDose` | `medications.csv`, `medication_doses.csv` |
| `v137-medals` | `medal`, `quest` | `medals.csv`, `quests.csv` |

v136 was left free at the time and is now the meal plan ([`core-everyday.md`](core-everyday.md)); no number is reserved any
more.

The confirmation for the fertile-days reminder is one `coreSetting` value. A backup carries all of it; a backup from before these tables restores with them empty (`RoundBBackupTests`).

**The export and the backup hold this data in plain words**, the names of medications and the sober counter included. A
page that offers either should say so.

## 1. Sober counter

Swift: `SoberCounter`, `SoberLookBack`, `SoberText`, `SoberSafety` (StrandCore).

| Operation | Arguments beside the common ones | Swift |
|---|---|---|
| `sober.choices` | | `SoberKind`, `SoberTrigger`, `SoberHelp`, `SoberSafety.notice(beforeStarting:)` |
| `sober.state` | | `records(store:)`, `status(...)` |
| `sober.start` | `kind`, `customName`, `goal` (`none`, `less`), `since`, `moneyPerWeek`, `currency`, `minutesPerWeek`, `usualPerWeek`, `limitPerWeek`, `noticeConfirmed` | `start` |
| `sober.detail` | `id` | `status`, `SoberLookBack.patterns`, `SoberLookBack.read`, `SoberSafety.facts(for:)` |
| `sober.relapse` | `id`, `at`, `trigger`, `note` | `relapse` |
| `sober.undoRelapse` | `id` | `undoRelapse` |
| `sober.pause`, `sober.end` | `id` | `pause`, `end` |
| `sober.resume` | `id`, `stayedWithout`, `noticeConfirmed` | `resume` |
| `sober.setSince` | `id`, `since` | `setSince` |
| `sober.edit` | `id` and any of `customName`, `moneyPerWeek`, `currency`, `minutesPerWeek`, `usualPerWeek`, `limitPerWeek`; a missing key stays, null clears | `edit` |
| `sober.urge` | `id`, `entryId` (to change one), `at`, `strength` 1 to 5, `trigger`, `helped`, `note` | `urge` |
| `sober.use` | `id`, `at`, `amount`, `note` (only for `less`) | `use` |
| `sober.removeEntry` | `id`, `entryId` | `removeEntry` |
| `sober.delete` | `id` | `deleteSoberHabit(id:)` |
| `sober.outside` | `id`, `milestone` (id, if it is about one), `privacyLock` | `SoberText.outside` |

On the iPhone a change is a value first: write it with `SoberCounter.write(_:store:)`.

**States to draw**

- No counter yet; the choice of habits, and for one of the wearer's own a field for its name.
- The notice before alcohol, and the general one before every counter with a name of the wearer's own (it can be a
  medicine). `sober.start` answers `noticeDue` until `noticeConfirmed` is true. Show title, all three
  paragraphs and the source link, then call again. The same holds for resuming when the wearer did not stay without it.
- `status.state`: `counting`, `paused`, `ended`. Under `counting` with `goal` `less`, draw `status.less` (used this week, limit,
  what is left, weeks within the limit) in place of the days.
- `status.saved` is nil when nothing was entered, and for `less` also without a usual week. `isLongestNow` marks the longest stretch so far.
- After a relapse: `text` from the answer, for alcohol also `notice`, and an undo while `canUndoRelapse` is true.
- Resuming asks one question: did you stay without it during the pause? The answer is `stayedWithout`.
- The look back: patterns (`missing` above 0: show `missingText`) and three comparisons, each `higher`, `lower`, `same` or
  `tooFew`, with the note under them. Do not colour higher and lower as good or bad.
- Other refusals: `alreadyThere`, `goalNotOffered`, `nameMissing`, `time` (in the future or overlapping), `state`.

**Outside the app** only `SoberText.outside` (`sober.outside`) decides the words, for notification, widget, lock screen and
watch. A missing `privacyLock` counts as on.

## 2. Medications

Since 2026-12-26 a dose is answered and a medication deleted through `MedicationJournal`, which keeps the journal beside the list: see [`core-gaps.md`](core-gaps.md), 1.

Swift: `MedicationPlan`, `MedicationText`, `WallClock` (StrandCore).

| Operation | Arguments beside the common ones | Swift |
|---|---|---|
| `medications.state` | | `doses(on:...)`, `next` |
| `medications.days` | `to` (yyyy-MM-dd), `count` | `doses(on:...)` |
| `medications.save` | `id` (to change one), `name`, `note`, `times` (minutes after midnight), `weekdays`, `startDay`, `endDay`, `remind`; with `id` a missing key stays, null clears | `save(_:id:store:now:timeZone:)` |
| `medications.delete` | `id` | `deleteMedication(id:)` |
| `medications.answer` | `doses` (each `medicationId`, `day`, `minute`), `answer` (`taken`, `skipped`, `open`) | `answer`, then `saveMedicationDoses`; `open` is `reopen` |
| `medications.reminders` | `days`, 14 at most | `reminders` |

**States to draw:** empty list; a day with doses `open`, `taken`, `skipped`, where `isDue` marks an open one whose time has
come; the next reminder or none; the sentence `scopeText` on the page. Refusals: `nameMissing`, `timesMissing`,
`weekdaysMissing`, `dates`, `notPlanned`.

**Scheduling:** set local notifications from the list `reminders` returns, one per entry (doses at the same time share one),
with the `title` and `body` beside it. Compute and set them again when the list or an answer changes, when the time zone or
the clock changes, and when the app opens, because the list reaches 14 days ahead. iOS keeps at most 64 pending
notifications for the whole app, so with many times a day pass fewer days. Do not add the name anywhere, also not in the
notification's hidden data that a watch or a car could read out.

## 3. Cycle

Swift: `CyclePhaseEngine.forecast(loggedPeriodStarts:today:)` and `FertileReminderRule` (StrandAnalytics),
`CycleForecastText` and `FertileReminderConsent` (StrandCore).

| Operation | Arguments beside the common ones |
|---|---|
| `cycle.forecast` | `sex`, `bodyFormulaSex`, `trackingOn`, `context` as for `cycle.phase`; `today` |
| `cycle.fertileReminder` | the same and `enabled` (the switch) |
| `cycle.confirmFertileReminder` | the same and `confirmed` |

`cycle.read` also carries `forecast` now.

**States to draw** (`state`): `learning`, `expected` (window from `earliestDay` to `latestDay`), `late` with `lateDays` (and
`maybeNotLogged` when the last entry is more than 45 days old), `paused` with `spreadDays`. `text` is the line for each. The
answer is `null` when the profile switches cycle readings off.

**What changes on existing pages without touching them:** `Result.nextPeriodWindow` is now 2 to 4 days wide; it was always 5.
It is still nil once the window has passed, so today's pages show nothing then: the late line needs `forecast`. It is also
nil while the prediction pauses.

**The fertile-days reminder still schedules without the question today** (`Strand/System/FertileReminder.swift` and its Android
twin, which this round must not touch). Until they ask `FertileReminderRule.verdict` (`cycle.fertileReminder`) before every scheduling and
schedule only on `allowed`, the new rule is not in force. For a wearer who had it on, the verdict is `needsConfirmation`: show the
question (`confirmTitle`, `confirmBody`, `confirmButton`) once and store the answer.

## 4. Medals and suggestions

Swift: `Medals`, `Quests`, `MedalText`, `TrainingFacts` (StrandCore).

| Operation | Arguments beside the common ones |
|---|---|
| `medals.read` | those of `training.guidance`, with `dismissedWorkouts` |
| `medals.seen` | `ids` |
| `quests.read` | those of `training.guidance`, with `dismissedWorkouts` |
| `quests.choose` | the same, `kind`, `choice` (`accepted`, `dismissed`, `open`) |

On the iPhone: `Medals.sync(reader:goals:dismissedDetectedSpans:now:timeZone:quiet:)` with the goals whose closure is
`achieved`, and `quiet` from `safety.noCelebrations` of the guidance snapshot; `Quests.read(...)` with `Quests.Advice` from the same
snapshot (`stance`; `noProgression` or `stop`; `comeback.away` or `lightWeek`). Do not decide any of these anew on a page.

| Medal id | Group | Earned by | Numbers |
|---|---|---|---|
| `record.weight.<exercise>` | `records` | a heavier working set than ever before | `value` kg, `reps`, `before`, `times`, `latestDay` |
| `record.distance.<sport>` | `records` | a longer distance than ever before | `value` km, `before`, `times`, `latestDay` |
| `records.5` to `records.250` | `records` | that many records together | `value` |
| `goal.<goal id>` | `goals` | a goal closed as reached | `subject`, `value`, `unit` |
| `weeks.training.1` to `.520` | `weeks` | weeks with two or more days of training, in total | `value` |
| `weeks.strength.1` to `.520` | `weeks` | the same with strength training | `value` |

**States to draw:** three groups, each may be empty; `isNew` until `medals.seen` is called; `ahead` with `have` of `need` for the
weeks, without a deadline. A medal that was taken back is simply gone: say nothing. For suggestions: `offered` (take or
leave), `accepted` with `have` of `target`, `done`; `rest` with `restText` when nothing new is suggested. A week that ends without
reaching one ends without a word, so there is no state for it.

`medals.read` goes through the whole training history. Call it when the page opens and after a workout is saved or deleted,
not on every redraw.

## Decisions the owner might want to change

**Sober counter**

1. A pause stops the count. On resuming, "stayed without it" lets the stretch run on with the pause inside; otherwise a new
   stretch starts.
2. After a relapse a new stretch starts at once. The longest stretch, all days together and reached milestones stay.
3. The alcohol notice is shown to everyone who starts with alcohol, not only after a question about how much they drink.
   A counter with a name of one's own always has the general notice, whatever the name: no list of words is complete.
   It stands in the answer to a relapse too, without blocking anything.
4. "Less instead of none" only for caffeine and sugar. A counter cannot switch between the two; start a second one.
5. For "less", whole weeks count, in total and not in a row. A week without an entry counts as within the limit.
6. Milestones: 1, 3, 7, 14, 30, 60, 90, 180 days, then 1, 2, 3, 5 and 10 years; for "less" 1, 4, 12, 26, 52 and 104 weeks.
7. Nights are compared over 28 nights before and after the start, with at least 14 on each side. The night after a relapse
   and nights in a pause are left out. A difference is named only when it passes the same test the app uses for habits.
8. A pattern needs five entries, three of them alike.
9. The WHO, NHS and study pages could not be opened from the machine this was built on. Their statements were checked against
   search results only. **Open each link once before release**, the withdrawal notice first. All are in `SoberSafety.swift`.

**Medications**

10. A dose is known by its day and its time on the clock, so 08:00 stays 08:00 on a trip.
11. A time that does not exist on the day the clock goes forward (02:30) comes an hour later. One that comes twice means the
    first.
12. A changed plan holds from now on. Days before it show only what was answered. On the day of the change, doses that were
    due and open stay on the list, and a new time within three hours of an answered one that left the plan counts as that
    dose moved (assumption). Anything further away is asked for.
13. A dose that was missed is not reminded of again; it stays open and can be answered later.
14. The words outside the app do not say that it is about medication at all, with any privacy setting.

**Cycle**

15. The window: 2 days when the last six cycles lay within 2 days of each other, 3 days up to a spread of 5, 4 days up to 8,
    a pause from 9 on. With one or two cycles it is 4 days wide. The length comes from the same six cycles.
16. For the spread, gaps of 15 to 45 days count, wider than the 21 to 40 days of the logged cycle length, which is unchanged.
    So one cycle of 44 days pauses the prediction until it is no longer among the last six.
17. "Late" counts from the last day of the window. It has no end; after 45 days it asks whether an entry is missing.
18. The confirmation is asked once, is stored with its date and can be taken back.

**Medals and suggestions**

19. A record needs three earlier sessions with the exercise or sport, since the first ones only find the level. A distance has
    to be 1 percent longer.
20. One medal per exercise and sport, dated to the first time an earlier best was beaten. Later rises change its numbers, not
    its date, and count towards `records.5` and up.
21. Fastest times are not in: comparable ones exist only for sessions recorded in the app with splits.
22. A week of training means two days with at least ten minutes. Weeks run Monday to Sunday for medals, whatever the
    setting, so changing it takes nothing back.
23. A medal dated more than seven days back is not announced, so a first look at years of history or an import stays quiet.
24. Deleting a reached goal takes its medal back too, as with a workout.
25. While the safety layer holds celebrations back, medals are written down but never announced, also not later.
26. A suggestion lies at most 10 percent above the middle of the last four weeks, usually about 5. Where a whole step would
    be more than that, there is none.
27. New suggestions only on the first three days of a week, and none after a week well below the usual, on a day whose advice
    is rest or easy, after a break, or while the safety layer holds increases back. One already taken stays visible.
28. A suggestion that was reached gives no medal.

## Review of 2026-12-26: what was fixed and what was not

The review lies on `review/round-b`. Its numbers, for all three packages (round B, endurance, everyday). Every must-fix has a
test that failed on the code before.

| No. | State | What holds now |
|---|---|---|
| 1 | fixed | The middle of a private circle is drawn once in metres, 35 to 75 m from the place, and never moves with the radius. Deleting and marking again, or a second place at the same door, takes the same middle: the phone keeps the middles of deleted places without a name. Pictures with any sizes together say no more than one |
| 2 | fixed | A general notice before every counter with a name of one's own, at start and when resuming without having stayed without it |
| 3, 7 | fixed | See decision 12. What a change means for the day is written down with the change instead of being guessed later |
| 4 | fixed | A food is called free of something only when it is one plain food of the table. Mixed, coated, filled or canned dishes are "not known" and stay out. Both names of the table count, in every app language. New contents soy, sesame and shellfish; the usual words for allergies stand for the whole group; a typed word that matches nothing is named (`unmatched`). A test walks the whole table |
| 5 | fixed | Planned favourites are always found |
| 6 | fixed | The length comes from the last six cycles. `loggedCycleLength` is unchanged |
| 8 | fixed | A planned meal carries `conflict` and `conflictText` when it does not pass any more, and its food is on no shopping list. It is not replaced on its own: that stays the wearer's tap |
| 9 | fixed | A failed read is an error everywhere: no plan, no list, no empty page to save |
| 10 | fixed | Losing fat is a step or a goal only with weight and height, and ends at a BMI of 18.5 |
| 11 | fixed | `alreadyThere` when a newer counter for the habit runs |
| 12 | fixed | When the points are gone, the stored way is cut by the new sport's speeds and the times are read again |
| 13 | fixed | A weight has to be 0.05 percent more, which covers rounding between pounds and kilograms |
| 14 | fixed | `ways.places` answers with the readable ones and `unreadableIds`; sharing is still refused |
| 15 | fixed | A correction under 25 m is saved; the hidden middle stays |
| 16 | fixed | A later start after a relapse leaves the relapse where it was. An earlier one moves it, as far as the start of the stretch before |
| 17, 18 | fixed | No figure saved without a usual week; ounces are rounded before pounds are split off |
| 19 | fixed | The heat answer is found by device and start |
| 20 | fixed | Missing keys stay, null clears |
| 21 | **not changed** | Days are read in the phone's current time zone, as everywhere in the app. After a trip a week can count differently and change back. Another rule would have to store a zone with every session |
| 22, 23, 24 | fixed | A double tap logs once and a failed write takes the log entry back; state `mealsEaten`; `unknownOp` |
| 25 | **not changed** | `CoreRead.json` is older than this branch and used by the whole bridge. In `cycle.forecast` no number can be infinite. `routes.refresh` hands over 50 keys at a time: call it again until `due` is empty |
| 26 | fixed | The fact is gone |

One limit stays for number 1: a single picture says that the place lies within 75 m of the middle of the hidden part. If the whole
distance stands beside a cut line, others can also estimate how much is hidden (`shownMeters` in `ways.shareLine` gives the
length that is drawn). Whether such a picture shows the whole distance is the owner's decision.

The word "dangerous" in the general notice rests on the NHS page on alcohol; its page on diazepam names withdrawal symptoms
and a gradual reduction by the doctor, not seizures. Neither page could be opened from this machine.

## Not done here

- No screen, setting, notification or widget, no translation in the catalogue, no other language than English and German.
- Not built with Xcode: checked with Swift on Linux only.
