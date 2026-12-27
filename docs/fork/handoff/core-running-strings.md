# Running package: texts of the core, English and German

The English text is the catalogue key (`CatalogPhrase.key`). The core falls back to it until the key is in
`Strand/Resources/Localizable.xcstrings`. `%lld`, `%.1f` and `%@` are filled in; the order stays. "in catalogue"
marks a key that already exists there with the German text shown, so nothing is to add. No text uses a dash as
punctuation. The other languages of the app are open.

The names of the distances ("5 km", "Half marathon") are those of `core-endurance-strings.md`.

## Run with walking breaks

| Id | English (key) | German | Note |
|---|---|---|---|
| `runWalk.title` | Run with walking breaks | Laufen mit Gehpausen |  |
| `runWalk.pitch` | Run a little, walk a little, up to 5 km in one go. You set the pace of the plan. | Ein Stück laufen, ein Stück gehen, bis zu 5 km am Stück. Du bestimmst, wie schnell es weitergeht. |  |
| `runWalk.question` | What can you do today without stopping? | Was schaffst du heute ohne Pause? |  |
| `runWalk.safety` | Do you have a heart problem, pain in your chest or have you been ill for long? Then ask a doctor before you start. Stop when something hurts. | Hast du ein Herzproblem, Schmerzen in der Brust oder warst du lange krank? Dann frag vor dem Start eine Ärztin oder einen Arzt. Hör auf, wenn etwas wehtut. |  |
| `runWalk.easy` | Run so slowly that you can still talk in whole sentences. | Lauf so langsam, dass du noch in ganzen Sätzen reden kannst. |  |
| `runWalk.olderPlan` | You already follow the running plan. This one goes on from the same step and takes its place. | Du folgst schon dem Laufplan. Dieser macht bei derselben Stufe weiter und ersetzt ihn. |  |
| `runWalk.now.walkThirty` | Walk for 30 minutes | 30 Minuten gehen |  |
| `runWalk.now.runOne` | Run for one or two minutes | Ein bis zwei Minuten laufen |  |
| `runWalk.now.runFive` | Run for five minutes | Fünf Minuten laufen |  |
| `runWalk.now.runTen` | Run for ten minutes | Zehn Minuten laufen |  |
| `runWalk.now.runTwenty` | Run for twenty minutes | Zwanzig Minuten laufen |  |
| `runWalk.step.fiveK` | Run 5 km in one go | 5 km am Stück laufen |  |
| `runWalk.step.continuous` | Run %lld min in one go | %lld min am Stück laufen |  |
| `runWalk.step.oneAndAHalf` | Run a minute and a half, walk %lld min, %lld times | Anderthalb Minuten laufen, %lld min gehen, %lld Mal |  |
| `runWalk.step.breaks` | Run %lld min, walk %lld min, %lld times | %lld min laufen, %lld min gehen, %lld Mal |  |
| `runWalk.cue.run` | Run easily | Locker laufen |  |
| `runWalk.cue.walk` | Walk now | Jetzt gehen |  |
| `runWalk.stage` | Stage %lld of %lld | Stufe %lld von %lld | in catalogue |
| `runWalk.reached` | You ran 5 km in one go. | Du bist 5 km am Stück gelaufen. |  |
| `runWalk.held` | The step waits while you spare your knee, hip or ankle. | Die Stufe wartet, solange du Knie, Hüfte oder Sprunggelenk schonst. |  |
| `runWalk.last` | This is the run over 5 km. Take all the time you need. | Das ist der Lauf über 5 km. Nimm dir so viel Zeit, wie du brauchst. |  |
| `runWalk.onceMore` | Once more like this, then you go one step further. | Noch einmal so, dann geht es eine Stufe weiter. |  |
| `runWalk.twice` | Two runs like this, then you go one step further. | Zwei Läufe so, dann geht es eine Stufe weiter. |  |
| `runWalk.outcome.managed` | Done. That counts toward the next step. | Geschafft. Das zählt für die nächste Stufe. |  |
| `runWalk.outcome.again` | Done. You run this step once more, that is part of the plan. | Geschafft. Du läufst diese Stufe noch einmal, das gehört zum Plan. |  |
| `runWalk.outcome.painful` | Done. The step stays until running does not hurt. If the pain comes back, have it looked at. | Geschafft. Die Stufe bleibt, bis das Laufen nicht mehr wehtut. Kommt der Schmerz wieder, lass ihn anschauen. |  |
| `runWalk.ask` | How was it? | Wie war es? |  |
| `runWalk.answer.managed` | It went well | Es lief gut |  |
| `runWalk.answer.again` | It was too much | Es war zu viel |  |
| `runWalk.answer.painful` | Something hurt | Etwas hat wehgetan |  |
| `runWalk.change.again` | Run this step again | Diese Stufe wiederholen |  |
| `runWalk.change.easier` | One step easier | Eine Stufe leichter |  |
| `runWalk.change.harder` | One step further | Eine Stufe weiter |  |
| `runWalk.breaks.title` | Walking breaks in easy and long runs | Gehpausen in lockeren und langen Läufen |  |
| `runWalk.breaks.why` | In a study with 42 recreational runners, a marathon with short walking breaks took about as long and left less muscle pain. It did not strain the heart less. | In einer Studie mit 42 Hobbyläufern dauerte ein Marathon mit kurzen Gehpausen etwa gleich lang und die Muskeln schmerzten danach weniger. Das Herz wurde nicht weniger belastet. |  |
| `runWalk.breaks.fourOne` | Run 4 min, walk 1 min | 4 min laufen, 1 min gehen |  |
| `runWalk.breaks.nineOne` | Run 9 min, walk 1 min | 9 min laufen, 1 min gehen |  |
| `runWalk.breaks.everyMile.miles` | Walk 1 min every 1.5 mi | Alle 1,5 mi 1 min gehen |  |
| `runWalk.breaks.everyMile` | Walk 1 min every 2.4 km | Alle 2,4 km 1 min gehen |  |

## A session without a plan

| Id | English (key) | German | Note |
|---|---|---|---|
| `daySession.title` | Your session for today | Deine Einheit für heute |  |
| `daySession.instead` | Or this instead | Oder stattdessen |  |
| `daySession.restToo` | Resting today is fine too. | Heute auszuruhen ist auch in Ordnung. |  |
| `daySession.start` | Start | Start | in catalogue |
| `daySession.stop` | No session today. Have the warning sign looked at first. | Heute keine Einheit. Lass zuerst das Warnzeichen abklären. |  |
| `daySession.paused` | Your training is paused. Nothing is asked of you until you are back. | Dein Training ist pausiert. Bis du zurück bist, wird nichts von dir verlangt. |  |
| `daySession.waiting` | Your session comes once your night is read. | Deine Einheit kommt, sobald deine Nacht ausgewertet ist. |  |
| `daySession.planned` | You follow a plan. It has your sessions. | Du folgst einem Plan. Dort stehen deine Einheiten. |  |
| `daySession.done` | You trained today. That is enough. | Du hast heute trainiert. Das reicht. |  |
| `daySession.rest` | Rest is today's session. Your body uses it to get stronger. | Heute ist Ruhe deine Einheit. Dein Körper wird in dieser Zeit stärker. |  |
| `daySession.what.runHard` | A run with fast parts | Ein Lauf mit schnellen Abschnitten |  |
| `daySession.what.run` | An easy run | Ein lockerer Lauf |  |
| `daySession.what.rideHard` | A ride with hard parts | Eine Radfahrt mit harten Abschnitten |  |
| `daySession.what.ride` | An easy ride | Eine lockere Radfahrt |  |
| `daySession.what.swimHard` | A swim with fast parts | Schwimmen mit schnellen Abschnitten |  |
| `daySession.what.swim` | An easy swim | Lockeres Schwimmen |  |
| `daySession.what.rowHard` | Rowing with hard parts | Rudern mit harten Abschnitten |  |
| `daySession.what.row` | Easy rowing | Lockeres Rudern |  |
| `daySession.what.hike` | A hike | Eine Wanderung |  |
| `daySession.what.strength` | Strength training | Krafttraining |  |
| `daySession.what.mobility` | Mobility exercises | Übungen für die Beweglichkeit |  |
| `daySession.what.briskWalk` | A brisk walk | Zügiges Gehen |  |
| `daySession.what.walk` | A relaxed walk | Ein entspannter Spaziergang |  |
| `daySession.long` | About %lld minutes. | Etwa %lld Minuten. |  |
| `daySession.hard.strength` | End each set when you could still do two or three more. | Beende jeden Satz, wenn du noch zwei oder drei schaffen würdest. |  |
| `daySession.hard.mobility` | Gently, and never into pain. | Sanft und nie in den Schmerz hinein. |  |
| `daySession.hard.hard` | In the hard parts you only get a few words out, in between it is easy. | In den harten Abschnitten bekommst du nur ein paar Worte heraus, dazwischen ist es locker. |  |
| `daySession.hard.recovery` | Very easy, it should feel like almost nothing. | Sehr locker, es soll sich nach fast nichts anfühlen. |  |
| `daySession.hard.easy` | Easy enough to talk in whole sentences. | So locker, dass du in ganzen Sätzen reden kannst. |  |
| `daySession.hard.steady` | Brisk enough to breathe deeper, and you can still talk. | So zügig, dass du tiefer atmest und trotzdem noch reden kannst. |  |
| `daySession.why.easyDay` | Today is a day to take it easy. | Heute ist ein Tag, um es ruhig angehen zu lassen. |  |
| `daySession.why.otherLane` | You did a lot of the other kind lately, so today it is this one's turn. | Vom anderen Training hattest du zuletzt viel, darum ist heute dieses dran. |  |
| `daySession.why.readyForHard` | You are rested and your last hard session was some days ago. | Du bist erholt und deine letzte harte Einheit ist einige Tage her. |  |
| `daySession.why.strengthWaited` | Your muscles have had time to recover since your last strength training. | Deine Muskeln hatten seit dem letzten Krafttraining Zeit, sich zu erholen. |  |
| `daySession.why.strengthFirst` | You have not done any strength training for a while. | Du hast seit einiger Zeit kein Krafttraining gemacht. |  |
| `daySession.why.cardioWaited` | You have not done this for some days. | Das hast du seit einigen Tagen nicht gemacht. |  |
| `daySession.why.usualSport` | This is what you usually do, at a length you know. | Das machst du sonst auch, in einer Länge, die du kennst. |  |
| `daySession.why.firstSteps` | A good way to begin while the app gets to know you. | Ein guter Anfang, während die App dich kennenlernt. |  |
| `daySession.why.smallRoom` | Shorter than usual, because you did a lot this week. | Kürzer als sonst, weil du diese Woche viel gemacht hast. |  |

## What you could run, fitness, route, beat, track

| Id | English (key) | German | Note |
|---|---|---|---|
| `outlook.title` | What you could run | Was du laufen könntest |  |
| `outlook.conditions` | On a flat course, in cool weather and without breaks. | Auf flacher Strecke, bei kühlem Wetter und ohne Pausen. |  |
| `outlook.race` | The distance of your race. Its page adds the course and the weather. | Die Distanz deines Rennens. Dort zählen auch die Strecke und das Wetter. |  |
| `outlook.time` | %@ to %@ | %@ bis %@ | in catalogue |
| `outlook.basis.stated` | This rests on the result you entered: %.1f km in %@. | Das beruht auf dem Ergebnis, das du eingetragen hast: %.1f km in %@. |  |
| `outlook.basis.stated.miles` | This rests on the result you entered: %.1f mi in %@. | Das beruht auf dem Ergebnis, das du eingetragen hast: %.1f mi in %@. |  |
| `outlook.basis.efforts` | This rests on %lld hard stretches in your runs of the last %lld weeks. | Das beruht auf %lld harten Abschnitten in deinen Läufen der letzten %lld Wochen. |  |
| `outlook.basis.pace` | This rests on the threshold pace you entered. | Das beruht auf dem Schwellentempo, das du eingetragen hast. |  |
| `outlook.basis.hard` | This rests on your run of %@: %.1f km in %@. | Das beruht auf deinem Lauf vom %@: %.1f km in %@. |  |
| `outlook.basis.hard.miles` | This rests on your run of %@: %.1f mi in %@. | Das beruht auf deinem Lauf vom %@: %.1f mi in %@. |  |
| `outlook.basis.easy` | This rests on your run of %@: %.1f km in %@. You may not have given your all, so you could well be faster. | Das beruht auf deinem Lauf vom %@: %.1f km in %@. Du bist ihn vielleicht nicht voll gelaufen, also könntest du schneller sein. |  |
| `outlook.basis.easy.miles` | This rests on your run of %@: %.1f mi in %@. You may not have given your all, so you could well be faster. | Das beruht auf deinem Lauf vom %@: %.1f mi in %@. Du bist ihn vielleicht nicht voll gelaufen, also könntest du schneller sein. |  |
| `outlook.tooFar` | Too far to say. Your longest run was %.1f km, from about %.1f km on there is a time here. | Zu weit für eine Aussage. Dein längster Lauf war %.1f km, ab etwa %.1f km steht hier eine Zeit. |  |
| `outlook.tooFar.miles` | Too far to say. Your longest run was %.1f mi, from about %.1f mi on there is a time here. | Zu weit für eine Aussage. Dein längster Lauf war %.1f mi, ab etwa %.1f mi steht hier eine Zeit. |  |
| `outlook.nothing` | No run yet to read this from. Record a run of at least 1.5 km. | Noch kein Lauf, aus dem sich das ablesen lässt. Nimm einen Lauf von mindestens 1,5 km auf. |  |
| `outlook.stopped` | No times for now. Have the warning sign looked at first. | Im Moment keine Zeiten. Lass zuerst das Warnzeichen abklären. |  |
| `runFitness.title` | Are you getting fitter? | Wirst du fitter? |  |
| `runFitness.what` | How fast you run at a pulse of %lld, month by month. Only steady kilometres count. Hills and heat are taken out. | Wie schnell du bei einem Puls von %lld läufst, Monat für Monat. Nur gleichmäßige Kilometer zählen. Hügel und Hitze sind herausgerechnet. |  |
| `runFitness.up` | Yes. At the same pulse you are about %lld percent faster than in the first of these months. | Ja. Bei gleichem Puls bist du etwa %lld Prozent schneller als im ersten dieser Monate. |  |
| `runFitness.down` | Not at the moment. At the same pulse you are about %lld percent slower than in the first of these months. | Im Moment nicht. Bei gleichem Puls bist du etwa %lld Prozent langsamer als im ersten dieser Monate. |  |
| `runFitness.steady` | You hold your level. At the same pulse you are about as fast as before. | Du hältst dein Niveau. Bei gleichem Puls bist du etwa so schnell wie vorher. |  |
| `runFitness.unclear` | Hard to say. Your runs differ more from each other than the months do. | Schwer zu sagen. Deine Läufe unterscheiden sich stärker voneinander als die Monate. |  |
| `runFitness.early` | Too early to say. It takes three months with at least three runs each, you have %lld. | Noch zu früh. Es braucht drei Monate mit je mindestens drei Läufen, du hast %lld. |  |
| `runFitness.caveat` | Medicines that change your pulse, an illness, little sleep or a new strap position can shift this without your fitness changing. | Medikamente, die den Puls verändern, eine Krankheit, wenig Schlaf oder ein anderer Sitz des Straps können das verschieben, ohne dass sich deine Fitness ändert. |  |
| `runFitness.medication` | You take a medicine that changes your pulse. This cannot say whether you are getting fitter. | Du nimmst ein Medikament, das deinen Puls verändert. Deshalb lässt sich hier nicht sagen, ob du fitter wirst. |  |
| `runFitness.missing.pulse` | Your resting and your highest pulse are not known yet. They come with some nights and a hard session, or enter them in your profile. | Dein Ruhepuls und dein höchster Puls sind noch nicht bekannt. Sie kommen mit ein paar Nächten und einer harten Einheit, oder du trägst sie in deinem Profil ein. |  |
| `runFitness.missing.recorded` | Your runs have no pulse for each kilometre. Record them here in the app with your strap connected. | Deinen Läufen fehlt der Puls für jeden Kilometer. Nimm sie hier in der App auf, mit verbundenem Strap. |  |
| `runFitness.missing.heights` | Your runs have no climb, so hills cannot be taken out. Record them outside with this phone. | Deinen Läufen fehlen die Höhenmeter, darum lassen sich Hügel nicht herausrechnen. Nimm sie draußen mit diesem Handy auf. |  |
| `runFitness.missing.hilly` | Your runs were too hilly to compare. A flatter easy run now and then is enough. | Deine Läufe waren zu hügelig für einen Vergleich. Ab und zu ein flacherer, lockerer Lauf reicht. |  |
| `runFitness.missing.hot` | It was too hot on your runs to compare them. Cooler days count. | Bei deinen Läufen war es für einen Vergleich zu heiß. Kühlere Tage zählen. |  |
| `runFitness.nothing` | No steady run yet with pulse and height. Record easy runs of 20 minutes or more. | Noch kein gleichmäßiger Lauf mit Puls und Höhe. Nimm lockere Läufe von mindestens 20 Minuten auf. |  |
| `runFitness.thin` | %lld months had fewer than three such runs and have no point. | %lld Monate hatten weniger als drei solche Läufe und haben keinen Punkt. |  |
| `runFitness.weather` | For %lld runs the weather is missing, so heat could play a part. | Für %lld Läufe fehlt das Wetter, Hitze könnte also mitspielen. |  |
| `follow.toStart` | Go to the route | Geh zur Route |  |
| `follow.on` | On the route | Auf der Route |  |
| `follow.off` | Off the route | Neben der Route |  |
| `follow.wrongWay` | You are running the route backwards | Du läufst die Route rückwärts |  |
| `follow.finished` | You reached the end of the route | Du bist am Ende der Route |  |
| `follow.noSignal` | No position right now | Gerade keine Position |  |
| `follow.say.started` | You are on the route. | Du bist auf der Route. |  |
| `follow.say.left.miles` | You left the route. It is about %lld yards away. | Du hast die Route verlassen. Sie ist etwa %lld Yards entfernt. |  |
| `follow.say.left` | You left the route. It is about %lld metres away. | Du hast die Route verlassen. Sie ist etwa %lld Meter entfernt. |  |
| `follow.say.back` | Back on the route. | Wieder auf der Route. |  |
| `follow.say.wrongWay` | You are running the route backwards. | Du läufst die Route rückwärts. |  |
| `follow.say.rightWay` | The direction is right again. | Die Richtung stimmt wieder. |  |
| `follow.say.finished` | You reached the end of the route. | Du bist am Ende der Route. |  |
| `follow.say.signalLost` | The position is lost for the moment. | Die Position fehlt im Moment. |  |
| `follow.say.signalBack` | The position is back. | Die Position ist wieder da. |  |
| `follow.safety` | Watch the road first. The route can be out of date or blocked. | Achte zuerst auf den Weg. Die Route kann veraltet oder gesperrt sein. |  |
| `stepBeat.title` | Beat for your steps | Takt für deine Schritte |  |
| `stepBeat.usual` | You usually take %lld steps a minute, read from %lld runs. | Du machst sonst %lld Schritte pro Minute, gelesen aus %lld Läufen. |  |
| `stepBeat.counted` | You counted %lld steps a minute. | Du hast %lld Schritte pro Minute gezählt. |  |
| `stepBeat.target` | The beat is %lld a minute, a little quicker than usual. Take shorter steps, do not run faster. | Der Takt ist %lld pro Minute, etwas schneller als sonst. Mach kürzere Schritte, lauf nicht schneller. |  |
| `stepBeat.hold` | The beat is %lld a minute, as you run anyway. It helps you hold it when you get tired. | Der Takt ist %lld pro Minute, wie du ohnehin läufst. Er hilft dir, ihn zu halten, wenn du müde wirst. |  |
| `stepBeat.count` | No runs with a step count yet. Count your steps for 30 seconds on an easy run and enter the number. | Noch keine Läufe mit gezählten Schritten. Zähl bei einem lockeren Lauf 30 Sekunden lang deine Schritte und trag die Zahl ein. |  |
| `stepBeat.method` | One minute of beats, three minutes of quiet. It stays quiet while you walk, warm up or cool down, and when you hold the rhythm by yourself. | Eine Minute Takt, drei Minuten Ruhe. Beim Gehen, Aufwärmen und Auslaufen bleibt es still, und auch, wenn du den Rhythmus von selbst hältst. |  |
| `stepBeat.promise` | In a study with 5 percent more steps a minute the knee had less to absorb. That this prevents injuries is not shown. Stop when something hurts. | In einer Studie mit 5 Prozent mehr Schritten pro Minute musste das Knie weniger abfedern. Dass das Verletzungen verhindert, ist nicht belegt. Hör auf, wenn etwas wehtut. |  |
| `track.title` | Running track | Laufbahn |  |
| `track.lane` | Lane %lld: one lap is %.1f m. | Bahn %lld: eine Runde ist %.1f m. |  |
| `track.how` | Start at a line you will pass again. Laps are counted there, and the pace comes from the length of your lane. | Starte an einer Linie, an der du wieder vorbeikommst. Dort werden die Runden gezählt, und das Tempo kommt aus der Länge deiner Bahn. |  |
| `track.tapOnly` | Your way does not come back to the start. Tap once for each lap. | Dein Weg kommt nicht zum Start zurück. Tippe einmal für jede Runde. |  |
| `track.halved` | One lap was missed. Both laps have the same time here. | Eine Runde wurde verpasst. Beide Runden haben hier dieselbe Zeit. |  |
| `track.lap` | Lap %lld: %@ | Runde %lld: %@ |  |

## Test week for strength

| Id | English (key) | German | Note |
|---|---|---|---|
| `strengthTest.title` | Find your weights | Finde deine Gewichte |  |
| `strengthTest.pitch` | A week that finds the weights you can start with. You begin light and go up a little each set. Nobody has to give everything. | Eine Woche, die deine Startgewichte findet. Du beginnst leicht und legst bei jedem Satz etwas drauf. Niemand muss alles geben. |  |
| `strengthTest.safety` | Do you have pain, a heart problem or high blood pressure, or are you pregnant? Then ask a doctor before you start. Stop an exercise as soon as it hurts. | Hast du Schmerzen, ein Herzproblem oder hohen Blutdruck oder bist du schwanger? Dann frag vor dem Start eine Ärztin oder einen Arzt. Hör mit einer Übung auf, sobald sie wehtut. |  |
| `strengthTest.beginner` | New to this? Learn each movement with little weight first and have somebody show it to you. | Neu dabei? Lerne jede Bewegung zuerst mit wenig Gewicht und lass sie dir zeigen. |  |
| `strengthTest.breathe` | Breathe out as you lift, do not hold your breath. | Atme beim Heben aus, halte nicht die Luft an. |  |
| `strengthTest.question` | How many more could you have done? | Wie viele hättest du noch geschafft? |  |
| `strengthTest.hurts` | It hurts | Es tut weh |  |
| `strengthTest.first` | Start with this or anything else that feels light. | Beginne damit oder mit etwas anderem, das sich leicht anfühlt. |  |
| `strengthTest.done` | That is enough for this exercise. | Das reicht für diese Übung. |  |
| `strengthTest.pain` | Stopped because it hurt. There is no weight for this exercise. If the pain stays, have it looked at. | Beendet, weil es wehgetan hat. Für diese Übung gibt es kein Gewicht. Bleibt der Schmerz, lass ihn anschauen. |  |
| `strengthTest.confirm` | Use these weights | Diese Gewichte nehmen |  |
| `strengthTest.estimate` | These are starting weights on the careful side, no maximum. Change any of them. | Das sind eher vorsichtige Startgewichte, kein Maximum. Du kannst jedes ändern. |  |
| `strengthTest.left.none` | None | Keine | in catalogue |
| `strengthTest.left.one` | One | Eine |  |
| `strengthTest.left.twoOrThree` | Two or three | Zwei oder drei |  |
| `strengthTest.left.fourOrFive` | Four or five | Vier oder fünf |  |
| `strengthTest.left.more` | Many more | Viele mehr |  |
| `strengthTest.set` | Set %lld: %lld times with %@ | Satz %lld: %lld Mal mit %@ |  |
| `strengthTest.suggestion.tooHeavy` | %@ is still too much for %lld times. Do fewer or take an easier exercise. | %@ ist für %lld Mal noch zu viel. Mach weniger oder nimm eine leichtere Übung. |  |
| `strengthTest.suggestion.atLeast` | %@ for %lld times. It was still very easy, so go up soon. | %@ für %lld Mal. Es war noch sehr leicht, also steigere dich bald. |  |
| `strengthTest.suggestion` | %@ for %lld times | %@ für %lld Mal |  |
| `strengthTest.next` | That is all for today. It goes on on %@. | Das war es für heute. Weiter geht es am %@. |  |
| `strengthTest.waits.limits` | Not now. Your test week waits until heavier weights are all right again. | Jetzt nicht. Deine Testwoche wartet, bis schwerere Gewichte wieder in Ordnung sind. |  |
| `strengthTest.waits.paused` | Your training is paused, and your test week with it. The open day stays open. | Dein Training ist pausiert und deine Testwoche auch. Der offene Tag bleibt offen. |  |
| `strengthTest.waits.rest` | Today is for resting. The open day stays open. | Heute ist zum Ausruhen da. Der offene Tag bleibt offen. |  |
| `strengthTest.finished` | You are through. Look at your weights and take them over. | Du bist durch. Schau dir deine Gewichte an und übernimm sie. |  |
