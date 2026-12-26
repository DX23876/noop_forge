# Sharing a picture, a picture beside a notification, a figure that speaks

Written 2026-12-26 for whoever builds the pages on the iPhone and on Android. Logic, storage and the Android bridge are in the shared core, with
tests. Nothing is drawn here and no page was touched. The texts are in
[`core-sharing-and-voice-strings.md`](core-sharing-and-voice-strings.md).

Analysis migration required: no, for all three. No migration number was used. New stored things: "this is no private place" (race records, kind
`noPrivatePlace`), the day a picture was last shown (cursor), the yes or no to the figure (conversation preferences).

## 1. Sharing a workout picture

Swift: `SharedRoute`, `UsualSpot` (StrandTraining), `ShareBook`, `ShareText` (StrandCore). Android: `CoreShare`.

| Operation | Arguments | Answer |
|---|---|---|
| `share.workout.place` | `deviceId`, `startTs`, `sport` | `ask`; when true `lat`, `lon`, `radiusM`, `sessions`, `text`, `whatText`, `yesText`, `noText` |
| `share.workout.notPrivate` | `lat`, `lon` as they came | `ok` |
| `share.workout.picture` | the workout, `fields`?, `distance`? `drawn` or `whole`, `showEnds`?, `toleranceM`? | `polylines`, `family`, the values asked for, `isCut`, `allHidden`, `leftOut`, `noteText`, `fields` with their words |

**The flow.** Before the first picture, and before every later one, ask `share.workout.place`. It asks only when the start or the end of this
workout lies where many others begin or end: on five different days at least and in a third of all sessions with a way of the last 180 days, within 150 m.
Yes is `ways.savePlace` with the place it gave. No is `share.workout.notPrivate`, and that spot is never asked about again.

**What the picture may show:** sport, date, distance, time, pace, climb, and the pulse only after the wearer switched it on. Nothing else is in the
answer: no clock time, no name of a place, no title or note, no weight. Draw only what it gives.

**The start and the end are hidden without any question,** 200 m around each, also when no private place is marked. The middle of the hidden circle is
moved by chance and then kept, so a second picture from the same door hides the same ground. `showEnds` shows them for this one picture (a race, a
trip); marked places stay hidden all the same.

**Distance beside a cut line** is that of the drawn part, and so are time and pace. `distance: whole` gives the whole one; it tells others how much is
hidden, so `noteText` says so. The climb is left out beside a cut line, because nobody knows the climb of the part. `leftOut` names every field that was
asked for and is missing. `allHidden` means that the whole way lies near a hidden place: the picture then has values and no line.

**Limits.** Someone who sees many pictures of different ways from the same home still sees roughly where they all stop. A race or a trip is
hidden like any other start until the wearer shows the ends. The pictures of the year in sport and of all ways keep their own operations and use the same places.

**Decisions the owner may want to change.** 200 m, 150 m, five days, a third, 180 days; the pulse off; the drawn length as the default.
