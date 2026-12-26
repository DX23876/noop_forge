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

## 2. A picture beside a notification

Swift: `NotificationPicture`, `NotificationPictureText` (StrandCore). Android: `CoreNotificationPicture`.

| Operation | Arguments | Answer |
|---|---|---|
| `picture.night` | `voice` (the raw value of the voice that is about to post), `privacyLock`, `weekNotifies` | `night` with `day`, `pieces`, `asleepMinutes`, `usualMinutes`; `rows`; `text` for a screen reader. Or `nothing` with the reason |
| `picture.week` | `privacyLock`, `dismissedWorkouts` | `week` with `weekStart`, `days`, `sessions`, `trainingMinutes`, `asleepMinutes`; `text`. Or `nothing` |
| `picture.shown` | | remembers that this morning had its picture |

**The picture never makes a notification.** Whether and when something is sent stays with the voices. The phone asks for a picture right before it
posts, posts with it or without it, and calls `picture.shown` only after it posted one.

**The night:** `pieces` are stretches with `phase` and `from` and `to` as shares of the time in bed, 0 to 1; `rows` says in which row each phase lies. A place
without a stretch was not recorded: leave it empty. Only the voices that speak about the night in the morning get it (`morning-report` and `morning-letter`).

**The week:** seven days with a bar for sleep and one for training (`asleepShare`, `trainingShare`, 0 to 1) and the kinds of sport. A day without sleep
data has no bar, which is not a bar of zero. A day without training is a rest day: draw it as one.

**One a morning at most.** On the first day of the week the week goes first when its review is due and goes out as a notification.

**Nothing to send** (`nothing`): `privacyLock`, `otherVoice`, `alreadyShown`, `weekToday`, `noNight`, `tooShort` (under two hours asleep), `noPhases`, `noReview`. The words
of the notification go out without a picture then.

**On the lock screen** others see it too. It holds sleep phases, minutes and kinds of sport: no pulse, no clock time, no Charge, no place, no weight, nothing
about the cycle, the sober counter, medication or an illness. With the app's privacy lock on there is no picture, and `text` is a neutral sentence. A phone that
does not pass `privacyLock` gets that answer too.

**Decisions.** The sleep phases count as not sensitive once the privacy lock is off. The week shows minutes and no effort values.

## 3. A figure that says one sentence a day at most

Swift: `Figure` (StrandCore). Android: `CoreFigure`.

| Operation | Arguments | Answer |
|---|---|---|
| `figure.read` | those of `training.guidance`, `poseOnly`? | before a yes: `askTitle`, `askText`, `askYes`, `askNo`; after a no: `answer` only; after a yes: `pose`, and `text` with `entryId` when it has something to say |
| `figure.answer` | `answer`: `yes`, `no`, `open` | `ok` |

**It exists only after a yes.** Without one there is no pose either. After a no the question does not come back by itself; put the switch in Settings.

**Silence is the normal answer.** It speaks on four days of seven at most, never twice a day, no sentence again within six weeks, and the same subject only
after some days. The rest of the day `figure.read` gives the same sentence again, so the page may ask as often as it likes.

**The pose** is a word for the drawing: `calm`, `resting`, `sleepy`, `ready`, `proud`, `waving`. It is there on silent days too.

**What it talks about, most important first:** back after a pause, a race of the plan (14, 7, 3 and 1 days before, and the day), a new medal, something special about
today's session, a short or a long night, a day to rest, a day with room for something hard.

**What it never talks about:** weight, food, the sober counter, medication, the cycle. It is not told of them, so no sentence can slip through. It never says
what somebody did not do. During an illness, an open warning sign or a pause it rests and says nothing. On a rest day it says so only when the plan has no session.

**It is one voice of the app like the others.** The dial "How much should Forge say?", a pause of the voices and the budget of the day hold it. What a card already
said today it does not say again.

**The pose alone.** Pass `poseOnly` wherever the app says a sentence of its own at that place. The figure is drawn, says nothing, and nothing is used up: its sentence
of the day can still come elsewhere.

**Decisions.** The figure is not listed on the page of the voices; its own switch is the only one. Six weeks, four days a week, 27 sentences. A few are a little
playful ("A day for the sofa. I will join you.").
