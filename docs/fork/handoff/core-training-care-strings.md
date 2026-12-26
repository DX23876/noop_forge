# Training care: texts of the core, English and German

The English text is the catalogue key (`CatalogPhrase.key`). The core falls back to it until the key is in
`Strand/Resources/Localizable.xcstrings`. `%lld` is a whole number and `%@` a word that is filled in; the order stays. No text uses a dash
as punctuation. The other languages of the app are open.

## 1. A shortened workout (`SpanText`)

| Id | English (key) | German | Note |
|---|---|---|---|
| `span.title` | Shorten workout | Training kürzen | |
| `span.explain` | Choose where the workout really began and ended. You can bring the full one back at any time. | Wähle, wo das Training wirklich begann und endete. Du kannst das ganze jederzeit zurückholen. | |
| `span.restore` | Bring back the full workout | Ganzes Training zurückholen | button |
| `span.restored` | The full workout is back. | Das ganze Training ist wieder da. | |
| `span.shortened` | Shortened. The full workout is kept. | Gekürzt. Das ganze Training ist noch da. | beside the recorded times |
| `span.unknown.heartRate` | No heart rate for the shorter workout. | Kein Puls für das kürzere Training. | |
| `span.unknown.load` | The load of the shorter workout is not known, because too much heart rate is missing. | Die Belastung des kürzeren Trainings ist nicht bekannt, weil zu viel Puls fehlt. | |
| `span.unknown.energy` | The calories of the shorter workout are not known, because too much heart rate is missing. | Die Kalorien des kürzeren Trainings sind nicht bekannt, weil zu viel Puls fehlt. | |
| `span.unknown.distance` | Only the whole distance was saved, not how far you were at which time. So the shorter workout has none. | Gespeichert ist nur die ganze Distanz, nicht wie weit du wann warst. Das kürzere Training hat deshalb keine. | |
| `span.unknown.climb` | Only the whole climb was saved. So the shorter workout has none. | Gespeichert ist nur der ganze Anstieg. Das kürzere Training hat deshalb keinen. | |
| `span.unknown.steps` | Only the steps of the whole workout were saved. So the shorter workout has none. | Gespeichert sind nur die Schritte des ganzen Trainings. Das kürzere Training hat deshalb keine. | |
| `span.unknown.route` | The map still shows the whole way, because it was saved without times. | Die Karte zeigt weiter den ganzen Weg, weil er ohne Zeiten gespeichert ist. | |
| `span.typed.heartRate` | You entered the average heart rate yourself. It stays as it is. | Den Durchschnittspuls hast du selbst eingetragen. Er bleibt, wie er ist. | |
| `span.typed.energy` | You entered the calories yourself. They stay as they are. | Die Kalorien hast du selbst eingetragen. Sie bleiben, wie sie sind. | |
| `span.typed.distance` | You entered the distance yourself. It stays as it is. | Die Distanz hast du selbst eingetragen. Sie bleibt, wie sie ist. | |
| `span.refusal.notFound` | This workout is no longer there. | Dieses Training gibt es nicht mehr. | |
| `span.refusal.tooShort` | A workout has to last at least one minute. | Ein Training muss mindestens eine Minute dauern. | |
| `span.refusal.outside` | Choose times within the recorded workout. | Wähle Zeiten innerhalb des aufgezeichneten Trainings. | |
| `span.refusal.elsewhere` | The times of this workout cannot be changed here. | Die Zeiten dieses Trainings lassen sich hier nicht ändern. | |
| `span.refusal.unreadable` | The full workout could not be read. Nothing was changed. | Das ganze Training ließ sich nicht lesen. Es wurde nichts geändert. | |

## 2. A forgotten stop (`StopText`)

| Id | English (key) | German | Note |
|---|---|---|---|
| `stop.title` | Did you forget to stop? | Hast du vergessen zu stoppen? | |
| `stop.line` | The last %lld minutes look like rest. | Die letzten %lld Minuten sehen nach Ruhe aus. | at least 10 |
| `stop.end` | Probable end | Wahrscheinliches Ende | before a time of day |
| `stop.unsure` | This comes from your heart rate alone, because your strap stored too little movement for this time. Check the time before you shorten the workout. | Das kommt nur aus deinem Puls, weil dein Strap für diese Zeit zu wenig Bewegung gespeichert hat. Prüfe die Uhrzeit, bevor du das Training kürzt. | |
| `stop.shorten` | Shorten to this time | Auf diese Zeit kürzen | button |
| `stop.choose` | Choose another time | Andere Zeit wählen | button |
| `stop.keep` | The end is right | Das Ende stimmt | button |

## 3. Move a plan day (`PlanMoveText`)

| Id | English (key) | German | Note |
|---|---|---|---|
| `planMove.title` | Move for this week | Für diese Woche verschieben | title |
| `planMove.onlyThisWeek` | Only this week changes. The coming weeks stay as they are. | Nur diese Woche ändert sich. Die kommenden Wochen bleiben, wie sie sind. |  |
| `planMove.nothing` | Fits well into the week. | Passt gut in die Woche. | no consequence |
| `planMove.way.move` | Move to the free day | Auf den freien Tag legen | button |
| `planMove.way.swap` | Swap the two days | Die beiden Tage tauschen | button |
| `planMove.way.push` | Move the following sessions one day later | Die folgenden Einheiten einen Tag später machen | button |
| `planMove.way.join` | Do both on the same day | Beides am selben Tag machen | button |
| `planMove.warning.hardBackToBack` | Two hard days follow each other. | Zwei harte Tage folgen aufeinander. | the days stand beside it |
| `planMove.warning.twoHard` | Two hard sessions fall on one day. | Zwei harte Einheiten fallen auf einen Tag. |  |
| `planMove.warning.longBesideRace` | A long session lands close to your race. | Eine lange Einheit liegt nah an deinem Wettkampf. |  |
| `planMove.warning.legsBeforeKey` | Heavy leg training lands the day before your most important run or ride of the week. | Schweres Beintraining liegt am Tag vor deinem wichtigsten Lauf oder deiner wichtigsten Fahrt der Woche. |  |
| `planMove.warning.onRaceDay` | Another session lands on your race day. | Eine weitere Einheit liegt auf deinem Wettkampftag. |  |
| `planMove.warning.twoSessions` | The day gets more sessions than you planned for it. | Der Tag bekommt mehr Einheiten, als du für ihn vorgesehen hast. |  |
| `planMove.warning.moreTime` | The day gets longer than the time you set for it. | Der Tag wird länger als die Zeit, die du für ihn angegeben hast. |  |
| `planMove.warning.noTrainingDay` | You set this day as free of training. | Diesen Tag hast du als trainingsfrei angegeben. |  |
| `planMove.refusal.nothing` | There is no session to move. | Hier gibt es keine Einheit zum Verschieben. |  |
| `planMove.refusal.fixed` | This day is fixed: a race, an appointment or a session you have done. | Dieser Tag steht fest: ein Wettkampf, ein Termin oder eine Einheit, die du schon gemacht hast. |  |
| `planMove.refusal.past` | Choose today or a later day. | Wähle heute oder einen späteren Tag. |  |
| `planMove.refusal.otherWeek` | A session can move within its week of the plan. | Eine Einheit lässt sich nur innerhalb ihrer Planwoche verschieben. |  |

## Own routes for today (`RouteSuggestionText`)

| Id | English (key) | German | Note |
|---|---|---|---|
| `ownRoutes.title` | Your routes for today | Deine Routen für heute | title |
| `ownRoutes.method` | From routes you recorded. The time comes from your usual pace. | Aus Routen, die du aufgezeichnet hast. Die Zeit kommt aus deinem üblichen Tempo. |  |
| `ownRoutes.climbUnknown` | Climb not measured | Anstieg nicht gemessen |  |
| `ownRoutes.why.recovery.flat` | About the right length for a recovery day, and flat. | Etwa die richtige Länge für einen Erholungstag, und flach. |  |
| `ownRoutes.why.recovery` | About the right length for a recovery day. | Etwa die richtige Länge für einen Erholungstag. |  |
| `ownRoutes.why.easy.flat` | About the right length for an easy day, and flat. | Etwa die richtige Länge für einen lockeren Tag, und flach. |  |
| `ownRoutes.why.easy` | About the right length for an easy day. | Etwa die richtige Länge für einen lockeren Tag. |  |
| `ownRoutes.why.long` | About as long as your long session today. | Etwa so lang wie deine lange Einheit heute. |  |
| `ownRoutes.why.steady.flat` | About the right length, and flat enough to hold one pace. | Etwa die richtige Länge und flach genug für ein gleichmäßiges Tempo. |  |
| `ownRoutes.why.steady` | About the right length for today's steady session. | Etwa die richtige Länge für die gleichmäßige Einheit heute. |  |
| `ownRoutes.why.intervals.flat` | About the right length, and flat enough for your intervals. | Etwa die richtige Länge und flach genug für deine Intervalle. |  |
| `ownRoutes.why.intervals` | About the right length for today's intervals. | Etwa die richtige Länge für die Intervalle heute. |  |
| `ownRoutes.why.hills` | About the right length, with the climbs today asks for. | Etwa die richtige Länge, mit den Anstiegen, die heute dran sind. |  |
| `ownRoutes.missing.noSession` | Today's plan has no run or ride that needs a route. | Im Plan steht heute kein Lauf und keine Fahrt, die eine Route braucht. |  |
| `ownRoutes.missing.noPace` | Your plan gives a time today, and your pace is not known yet. Record a run or ride with its route. | Dein Plan gibt heute eine Zeit vor, und dein Tempo ist noch nicht bekannt. Zeichne einen Lauf oder eine Fahrt mit Route auf. |  |
| `ownRoutes.missing.noRoutes` | You have no recorded route for this sport yet. After your first one it can appear here. | Für diese Sportart hast du noch keine Route aufgezeichnet. Nach der ersten kann sie hier erscheinen. |  |
| `ownRoutes.missing.noneNear` | None of your routes begins near here. | Keine deiner Routen beginnt hier in der Nähe. |  |
| `ownRoutes.missing.noneThisLong` | None of your routes here is about as long as today's session. | Keine deiner Routen hier ist etwa so lang wie die Einheit heute. |  |
| `ownRoutes.missing.tooHilly` | Your routes of this length climb too much for today's session. | Deine Routen in dieser Länge haben für die Einheit heute zu viel Anstieg. |  |
| `ownRoutes.missing.noHills` | None of your routes of this length is known to have the climbs today asks for. | Von keiner deiner Routen in dieser Länge ist bekannt, dass sie die Anstiege für heute hat. |  |
| `ownRoutes.nearest` | Closest in length | In der Länge am nächsten | before a distance |

`usesText` comes from `ways.uses` in [`core-endurance-strings.md`](core-endurance-strings.md).
