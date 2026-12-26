# Training care: shared logic of the core

Written from 2026-12-26 for whoever builds the pages on the iPhone and on Android. Everything here is in the shared core with
tests; no screen and no setting was added. The texts are in
[`core-training-care-strings.md`](core-training-care-strings.md), in English and German. The files with texts carry the marker
`// i18n: data`, so the translation gate does not see them: enter the list into the catalogue before a page ships.

| Part | Analysis migration required | Storage |
|---|---|---|
| 1. Bring back a shortened workout | no | `raceRecord`, kind `workoutSpan`, no migration |

## 1. Bring back a shortened workout

Swift: `SessionSpan`, `SpanText` (StrandCore, folder `Span`), `WorkoutCopy` and `writeWorkoutSpan` (WhoopStore). Android: `span.read`,
`span.preview`, `span.set`, `span.restore` (`CoreSpan`).

### How to call it

All four take the row the page shows: `startTs`, `sport`, `source`, and `dismissedWorkouts` as the other training operations do.
Preview and set also take `from` and `to` (unix seconds) and the wearer's profile (`energyProfile`, `sex` on Android).

| Operation | Swift | Answer |
|---|---|---|
| `span.read` | `SessionSpan.state` | `state` (`startTs`, `endTs`, `originalStartTs`, `originalEndTs`, `isShortened`, `refusal`), `refusalText` |
| `span.preview` | `SessionSpan.preview` | `values` for that span, `unknownTexts`, `typedTexts`. Writes nothing |
| `span.set` | `SessionSpan.set` | the change, see below |
| `span.restore` | `SessionSpan.restore` | the change |

Errors: `args`, `read`, `write`, and `refused` with `refusal` and `refusalText`. After an error nothing was changed: every change is one
transaction.

**After `set` and `restore`** the phone does three things:

1. It shows the row `startTs`, `sport`, `source` of the answer. The start may have moved, and an imported workout becomes the wearer's
   own row (`manual`) while it is shortened.
2. If it keeps files filed under the start of a workout (route points, photos), it files them from `filesFromStartTs` to `startTs`. It never
   cuts them. When it hands the points to `RouteDigests.put` again, the core takes only the part in force.
3. It runs the analysis with `analyse` as edited workouts, as after any edit.

### What the page shows

- Show the way back whenever `isShortened` is true, for as long as the workout exists. There is no time limit.
- The slider goes from `originalStartTs` to `originalEndTs`. A cut can be changed or widened: the core always starts from the original.
- Before saving, show `preview`: what is not known for the shorter workout and what stays because the wearer typed it.
- With `refusal` `elsewhere` (a log or export of another app, a workout the strap found by itself) offer no cut.
- The existing edit sheet may go on changing sport and note; both stay after a restore. **Changes of start or end inside the original go
  through `span.set`**, otherwise the original is lost with the old row.

### What follows the shorter span

| Value | From | When it cannot be worked out |
|---|---|---|
| Heart rate, load, calories | the readings of the strap, else of the recording, else the minutes a health store keeps, through `ManualWorkoutRescore` as any workout entered by hand | empty when less than half of the minutes has heart rate |
| Zones | not stored; the pages work them out from the curve | |
| Distance | its share of the way: timed route, else speed, else pool lengths | empty; stays when the wearer typed it |
| Climb | unchanged when under 100 m of way was cut, else its share of the measured height | empty |
| Best times, stretches, records | the shorter route in `routeDigest`, the shorter distance | |
| Laps, curves, splits | cut with it. When the start moves there are no kilometre splits, since none of them was run like that | |
| Steps | | empty |
| Map | the cut line | the whole line when it was saved without times (`route` in `unknown`) |

### Decisions

- The strap's readings are never touched. The rows of the workout as they were are kept in one document and written back unchanged.
- A session made of several copies becomes one row while it is short. Imported copies are kept away through `removedImport`, as when
  a wearer deletes one, or the next sync would bring the long one back; a restore lets them in again.
- A strength workout logged in the app changes only its times. All sets stay, also one that would lie after the end.
- Rating, name and merge decisions hang on the session's id, so its shorter row is linked to the same id.
- The document goes when its workout is deleted (`pruneWorkoutSpans`, run by `routes.refresh`). It is part of a backup.
- Assumptions: half of the minutes as the least heart rate, 100 m as "standing still".
- Not decided here: whether a shorter workout is sent again to a health store the phone exports to. The phones own that export.
