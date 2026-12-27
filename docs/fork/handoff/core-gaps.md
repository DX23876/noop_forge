# Seven gaps between the packages, closed in the core

Written 2026-12-26 for whoever builds the pages on the iPhone and on Android. Tests are in the shared core; no page and no Bluetooth code was
touched. The texts are in [`core-gaps-strings.md`](core-gaps-strings.md).

Analysis migration required: no, for all. No migration number was used. New stored things: the answers to offers and the link from a medication to its
journal entry (race records, kinds `offerAnswer` and `medicationLink`), the yes or no for past weather (setting `weather.past`). All are in the backup.

## 1. Medications and the journal

Swift: `MedicationJournal`, `MedicationJournalText`. Android, beside the operations of `core-round-b.md`:

| Operation | Arguments | Answer |
|---|---|---|
| `medications.journal` | `lang` | `offer`, `items` with `found` (`behaviourId`, `name`, `days`, `amount`, `unit`, `amountText`, `minute`), `daysText`, `noTimeText`; the words around them |
| `medications.takeOver` | `behaviourId`, `amount`?, `unit`? as they came, and the arguments of `medications.save` | `medication` |
| `medications.state` | as before | new: `inJournal`, the journal entries the list asks for today |
| `medications.answer` | as before | writes the journal's mark, and takes it back |

**Offered once.** `offer` is true while the journal holds medicines that are not in the list and nobody answered. "No, thanks" is `offers.answer {medication.journal, no}`.
The items still come after that, for a line in the medication list. Fill the form with the name, `amountText` as the note, and `minute` as the time. The time is the one the
wearer usually logged at; without a clear one `noTimeText` asks for it. The app suggests no dose and no time of its own.

**Nothing is asked for twice.** The quick log leaves out what the list asks for that day. The journal page has to do the same with `inJournal`. A medication that has not begun
or has ended is logged in the journal again. Nothing in the journal is deleted.

**A tick writes the mark** the journal needs for "What works", with the amount logged before. Taking the tick back, or changing it to skipped, takes the mark back. A tick within an hour of
the planned time keeps its own moment, a later one the planned time, since nobody knows when it really was. A dose before four in the morning belongs to the day before, as everywhere in the journal.

**On the iPhone** answer a dose only through `MedicationJournal.answer`, also from the notification and the widget. `MedicationPlan.answer` alone does not write the mark.

A mark from the list cannot be edited on the journal page. It is taken back in the list. When a medication is deleted,
its marks stay and become ordinary entries. On the iPhone delete through `MedicationJournal.delete`.

**Never for the coach.** An entry on the list carries `onMedicationList` in the answers of the journal and is left out of everything the coach reads, whatever its own switch says.
Leave it out of the pickers for a habit goal too.

## 2. One card after a workout

Swift: `AfterWorkout.read`. Android: `afterWorkout.read` with `deviceId`, `startTs`, `sport`, `source`, `lastActionTs`? and the arguments of `training.guidance`.

`card` is `stop`, `bestTime`, `medal` or nothing, in this order. Show that one card. `also` names what else there is, for one quiet line below it.

- **The question whether the wearer forgot to stop comes alone.** Until it is answered, time and distance may be wrong, so no best time and no medal is shown. Ask again after the answer.
- **A best time** needs at least three sessions over that distance. The longest distance comes first in `bests`.
- **A medal** counts when it is new and rests on this day. A reached goal is not among them, because the wearer closes a goal.
- During an illness or an open warning sign only the question remains.

`voiceId` is the ledger's id of what the app says about this workout (`workoutMoment.<start>`). Ask `conversation.ask` with it before the card shows on Today. Then no other card speaks about the
same workout.

## 3. One extra line during a workout

Swift: `LiveLine.pick`. Android: `liveLine.pick`, once a second.

| Argument | What to pass; leave it out while the feature is not in use |
|---|---|
| `at` | seconds of a clock that only runs forward |
| `before` | the `shown` of the last answer |
| `offRouteFor` | seconds since the wearer left the route |
| `cueIn`, `cueSince` | seconds to the next change between walking and running, and since the last |
| `lapSince` | seconds since the last lap on the track |
| `reserve` | what is left for hard work, 0 to 1 |
| `beat` | true while the step beat runs |

The answer is `shown` with `kind` and `isNews`, or nothing. The order: off the route, walk or run, lap, reserve, beat. Something that has just happened or is about to comes before
something that merely goes on, so somebody who left the route ten minutes ago still sees that the walking break begins. A line stays at least four seconds, unless more important
news comes, or any news while it only shows something that goes on.

This decides about the line alone. Voice and vibration come from each feature and are never held back here.

## 4. "No, thanks" is kept

Swift: `OfferAnswers`. Android: `offers.read {offer}` gives `answer` (`yes`, `no` or nothing), `offers.answer {offer, answer}` with `yes`, `no` or `open`.

An answer lies in the store and comes along in a backup, so a new phone does not ask again. Names in use: `medication.journal`, `runWalk`, `strengthTest`.
`studio.runWalk.offer` and `studio.strengthTest.offer` say `declined` when the wearer said no. A page may use a name of its own (letters, digits, dots). A name is
stored, so never change one.

Declining ends the asking and nothing else: what was offered can still be found where it belongs. Ask by itself only while there is no answer.
Offers that keep their own answer stay as they are: the suggestions of the week, a changed threshold, a trip.

## 5. Connection help while pairing

`strap.help` takes a new value of `pairing`, `running`, and `pairingSince` (unix seconds). While it runs, the page says so and shows no steps (`reason` is `pairingNow`).
After 60 seconds without an outcome it counts as unanswered. No Bluetooth code was changed.

**What the connection code must publish:** the state of the last pairing and when it began.

| Value | When |
|---|---|
| `running` | from the first write that starts the pairing until an outcome, with its start time |
| `refused` | the strap or the system refused the pairing (`BondLoopPauseCause` for a refusal) |
| `lost` | `peerRemovedPairingInformation`, or the link drops right after pairing again and again |
| `unanswered` | the handshake got no answer within its time |
| nothing | paired, or not tried |

A 4.0 does not pair, so pass nothing for it. Publish `running` only when a pairing is really under way: a strap that is deliberately not paired is no fault.

## 6. One yes for past weather

Swift: `PastWeather`, `PastWeatherText`. Android: `weather.past.read` gives `consent` (true, false or nothing) and the words; `weather.past.set {on}` keeps it.

The heat form and "Are you getting fitter" ask the same question and read the same answer. Both `heat.read` and `studio.running.fitness` now say `askWeather`: true while weather is missing
and nobody was asked. **`needs` is empty without a yes,** and weather handed over without a yes is not used. After a no neither page asks again; put the switch in Settings. The page deletes
the hours it kept when the wearer says no.

It is not the yes for the weather of a race (`RaceWeatherKeeper.consent`): that one sends a place in the future, this one the places and days of past workouts.

On the iPhone call `PastWeather.gate(weather, store:)` first and hand `gate.weather` to `HeatBook.page` and `RunningBook.fitness`.

## 7. The pose alone

`figure.read` with `poseOnly`, see [`core-sharing-and-voice.md`](core-sharing-and-voice.md), 3.

## The name Forgecore

The energy battery is called **Forgecore**, one word, the same in every language. It stands in one key (`battery.title`, Swift `EnergyBatteryText.name`) and is never translated. A sentence that needs
it takes the name as an argument. `energyBattery.read` answers `title` with the name and `whatText` with one plain sentence below it: "What you have left for today" (German "So viel hast
du heute noch"). Types, files and operations keep their old names.
