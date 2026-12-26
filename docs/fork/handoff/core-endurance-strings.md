# Endurance package: texts of the core, English and German

The English text is the catalogue key (`CatalogPhrase.key`). The core falls back to it until the key is in
`Strand/Resources/Localizable.xcstrings`. `%lld` is a whole number that is filled in; the order stays. "in catalogue"
marks a key that already exists there with the German text shown, so nothing is to add. No text uses a dash as
punctuation.

The other languages of the app are open.

## Best times and stretches

| Id | English (key) | German | Note |
|---|---|---|---|
| `routes.distance.mile` | 1 mile | 1 Meile |  |
| `routes.distance.half` | Half marathon | Halbmarathon | in catalogue |
| `routes.distance.marathon` | Marathon | Marathon | in catalogue |
| `routes.distance.km` | %lld km | %lld km |  |
| `routes.method` | Found inside your recorded routes. Pauses count, and jumps in the position are left out. | Gesucht in deinen aufgezeichneten Strecken. Pausen zählen mit, Sprünge in der Position werden weggelassen. |  |
| `routes.withoutTimes` | %lld sessions have a route without times. They are only on the map. | %lld Einheiten haben eine Strecke ohne Zeiten. Sie sind nur auf der Karte. |  |
| `routes.empty` | No best times yet. Record a session with a route. | Noch keine Bestzeiten. Zeichne eine Einheit mit Strecke auf. |  |
| `routes.stretches.empty` | No stretch yet. A way you use four times appears here, or mark one yourself on a session. | Noch kein Abschnitt. Ein Weg, den du viermal nutzt, erscheint hier. Oder markiere selbst einen in einer Einheit. |  |
| `routes.stretch.found` | A way you use often | Ein Weg, den du oft nutzt |  |
| `routes.refusal.noName` | Give the stretch a name. | Gib dem Abschnitt einen Namen. |  |
| `routes.refusal.length` | A stretch is between 300 m and 60 km long. | Ein Abschnitt ist zwischen 300 m und 60 km lang. |  |
| `routes.refusal.noRoute` | This session has no route. | Diese Einheit hat keine Strecke. |  |

## Map and private places

| Id | English (key) | German | Note |
|---|---|---|---|
| `ways.empty` | No ways yet. Record a session with a route. | Noch keine Wege. Zeichne eine Einheit mit Strecke auf. |  |
| `ways.emptyFilter` | No ways for this choice. | Keine Wege für diese Auswahl. |  |
| `ways.uses.one` | Used once | Einmal genutzt |  |
| `ways.uses` | Used %lld times | %lld-mal genutzt |  |
| `ways.privacy` | Around these places no route is shown in pictures you share. The hidden circle is moved a little, so its middle is not the place itself. | Rund um diese Orte zeigt ein geteiltes Bild keine Strecke. Der verborgene Kreis ist etwas verschoben, seine Mitte ist also nicht der Ort selbst. |  |
| `ways.privacy.limit` | If a picture also shows the distance of the whole session, others can estimate how much of the route is hidden. Files you export hold the whole route. | Zeigt ein Bild auch die Distanz der ganzen Einheit, können andere abschätzen, wie viel von der Strecke verborgen ist. Dateien, die du exportierst, enthalten die ganze Strecke. |  |
| `ways.privacy.nothing` | All of this route lies near its start, its end, a stop or a place you keep private. There is no line to share. | Diese ganze Strecke liegt nahe am Start, am Ende, an einem Stopp oder an einem privaten Ort. Es gibt keine Linie zum Teilen. |  |
| `ways.refusal.position` | This place has no usable position. | Dieser Ort hat keine brauchbare Position. |  |
| `ways.refusal.unreadable` | A private place could not be read. Remove it and mark it again before you share a route. | Ein privater Ort war nicht lesbar. Entferne ihn und markiere ihn neu, bevor du eine Strecke teilst. |  |

## Heat form

| Id | English (key) | German | Note |
|---|---|---|---|
| `heat.phase.none` | Not used to heat | Nicht an Hitze gewöhnt |  |
| `heat.phase.building` | Getting used to heat | Gewöhnt sich an Hitze |  |
| `heat.phase.used` | Used to heat | An Hitze gewöhnt |  |
| `heat.phase.fading` | Used to heat, fading | An Hitze gewöhnt, lässt nach |  |
| `heat.toGo.one` | About one more day with an hour in the heat. | Noch etwa ein Tag mit einer Stunde in der Hitze. |  |
| `heat.toGo` | About %lld more days with an hour in the heat, one after the other. | Noch etwa %lld Tage hintereinander mit einer Stunde in der Hitze. |  |
| `heat.line.used` | You have trained in the heat often enough lately. | Du hast zuletzt oft genug in der Hitze trainiert. |  |
| `heat.line.fading` | Your last day in the heat was %lld days ago. Without heat it fades within a few weeks. | Dein letzter Tag in der Hitze ist %lld Tage her. Ohne Hitze lässt die Gewöhnung in wenigen Wochen nach. |  |
| `heat.days.one` | 1 heat day in the last 14 days | 1 Hitzetag in den letzten 14 Tagen |  |
| `heat.days` | %lld heat days in the last 14 days | %lld Hitzetage in den letzten 14 Tagen |  |
| `heat.method` | Counted from your sessions and the weather, not measured in your body. A heat day has about an hour in the heat. | Gezählt aus deinen Einheiten und dem Wetter, nicht im Körper gemessen. Ein Hitzetag hat etwa eine Stunde in der Hitze. |  |
| `heat.sunEstimated` | The sun is estimated for a clear sky. | Die Sonne ist für klaren Himmel geschätzt. |  |
| `heat.ask` | Was it hot during this session? | War es bei dieser Einheit heiß? |  |
| `heat.missing` | The weather of %lld hours is missing. These sessions do not count yet. | Das Wetter von %lld Stunden fehlt. Diese Einheiten zählen noch nicht. |  |
| `heat.suggestion` | Suggested from your sessions. You can change it. | Vorschlag aus deinen Einheiten. Du kannst ihn ändern. |  |
| `heat.advice.care` | Warm enough to slow you down. Go easier or shorter, drink, and stay in the shade where you can. | Warm genug, um dich zu bremsen. Mach es lockerer oder kürzer, trink etwas und bleib im Schatten, wo es geht. |  |
| `heat.advice.against` | Extreme heat. Do not train outside now, even if you are used to heat. Heat stroke can kill. | Extreme Hitze. Trainiere jetzt nicht draußen, auch wenn du an Hitze gewöhnt bist. Ein Hitzschlag kann tödlich sein. |  |
| `heat.pulse.lower.ride` | At the same power and warmth your heart beats %lld times a minute less than before. | Bei gleicher Leistung und Wärme schlägt dein Herz %lld-mal pro Minute weniger als vorher. |  |
| `heat.pulse.lower.run` | At the same pace and warmth your heart beats %lld times a minute less than before. | Bei gleichem Tempo und gleicher Wärme schlägt dein Herz %lld-mal pro Minute weniger als vorher. |  |
| `heat.pulse.higher.ride` | At the same power and warmth your heart beats %lld times a minute more than before. | Bei gleicher Leistung und Wärme schlägt dein Herz %lld-mal pro Minute mehr als vorher. |  |
| `heat.pulse.higher.run` | At the same pace and warmth your heart beats %lld times a minute more than before. | Bei gleichem Tempo und gleicher Wärme schlägt dein Herz %lld-mal pro Minute mehr als vorher. |  |
| `heat.pulse.same.ride` | At the same power and warmth your heart rate is as before. | Bei gleicher Leistung und Wärme ist dein Puls wie vorher. |  |
| `heat.pulse.same.run` | At the same pace and warmth your heart rate is as before. | Bei gleichem Tempo und gleicher Wärme ist dein Puls wie vorher. |  |
| `heat.pulse.reason.lower` | That can come from getting used to heat, and just as well from better fitness. | Das kann an der Gewöhnung an Hitze liegen, genauso gut aber an besserer Fitness. |  |
| `heat.pulse.reason.higher` | That can come from tiredness, little sleep or too little to drink. | Das kann an Müdigkeit, wenig Schlaf oder zu wenig Trinken liegen. |  |

## Reserve in hard intervals

| Id | English (key) | German | Note |
|---|---|---|---|
| `reserve.title` | Reserve for hard efforts | Reserve für harte Belastungen |  |
| `reserve.explain` | What is left for riding harder than you can hold for long. It empties above that power and fills up again below it. | Was dir bleibt, um härter zu fahren, als du es lange durchhältst. Über dieser Leistung leert es sich, darunter füllt es sich wieder. |  |
| `reserve.about` | An estimate from your own hard rides. On some days you have more or less. | Eine Schätzung aus deinen eigenen harten Fahrten. An manchen Tagen hast du mehr oder weniger. |  |
| `reserve.empty` | Reserve used up | Reserve aufgebraucht |  |
| `reserve.left` | About %lld percent left | Noch etwa %lld Prozent |  |
| `reserve.lasts.seconds` | At this power about %lld seconds more | Bei dieser Leistung noch etwa %lld Sekunden |  |
| `reserve.lasts.minute` | At this power about one minute more | Bei dieser Leistung noch etwa eine Minute |  |
| `reserve.lasts.minutes` | At this power about %lld minutes more | Bei dieser Leistung noch etwa %lld Minuten |  |
| `reserve.effort` | Used about %lld percent, %lld percent left at the end | Etwa %lld Prozent verbraucht, am Ende noch %lld Prozent |  |
| `reserve.tooLow` | You went on after the reserve read empty. You can do more than your stored hard rides show. | Du bist weitergefahren, als die Reserve leer angezeigt wurde. Du kannst mehr, als deine gespeicherten harten Fahrten zeigen. |  |
| `reserve.silent` | No power reading. It counts as a rest. | Keine Leistungsmessung. Das zählt als Pause. |  |
| `reserve.notEnough` | Not enough hard rides yet | Noch nicht genug harte Fahrten |  |
| `reserve.missing.power` | This ride has no measured power. | Bei dieser Fahrt wurde keine Leistung gemessen. |  |
| `reserve.missing.rides` | It takes rides with a power meter from the last eight weeks. | Dafür braucht es Fahrten mit Leistungsmesser aus den letzten acht Wochen. |  |
| `reserve.missing.heartRate` | It takes heart rate during your rides, to see which efforts were really hard. | Dafür braucht es den Puls während deiner Fahrten, um zu sehen, was wirklich hart war. |  |
| `reserve.missing.efforts` | It takes three all-out efforts of different length, between 3 and 15 minutes, within eight weeks. | Dafür braucht es drei verschieden lange Belastungen mit voller Kraft, zwischen 3 und 15 Minuten, innerhalb von acht Wochen. |  |
| `reserve.missing.lengths` | Your hard efforts are too alike in length. One short and one long all-out effort would help. | Deine harten Belastungen sind fast gleich lang. Eine kurze und eine lange mit voller Kraft würden helfen. |  |
| `reserve.missing.fit` | Your hard efforts do not fit together yet. More all-out efforts would help. | Deine harten Belastungen passen noch nicht zusammen. Mehr Belastungen mit voller Kraft würden helfen. |  |
