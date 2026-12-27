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

## 4. Pause training (`PlanPauseText`)

| Id | English (key) | German | Note |
|---|---|---|---|
| `planPause.title` | Pause training | Training pausieren | title |
| `planPause.explain` | Your plan waits for you. Days in a pause do not count as missed. | Dein Plan wartet auf dich. Tage in einer Pause zählen nicht als verpasst. |  |
| `planPause.openEnd` | Until I am back | Bis ich zurück bin | instead of a date |
| `planPause.areas` | Which area is injured? | Welche Stelle ist verletzt? | the areas have texts already (body care) |
| `planPause.askDoctor` | I have a fever or chest complaints | Ich habe Fieber oder Beschwerden in der Brust | switch, only with the reason ill |
| `planPause.back` | I am back | Ich bin zurück | button |
| `planPause.cleared` | A doctor has cleared me | Ich habe ärztlich grünes Licht | button, only after the switch |
| `planPause.undo` | Take the pause back | Pause zurücknehmen | button |
| `planPause.doctor` | Please see a doctor before you train again. | Geh bitte zuerst zu einer Ärztin oder einem Arzt, bevor du wieder trainierst. | stands alone |
| `planPause.rebuild` | You were away for a while. Look at your plan again to see whether it still fits. | Du warst eine Weile weg. Sieh dir deinen Plan noch einmal an, ob er noch passt. |  |
| `planPause.unknownExercises` | The app does not know which muscles these exercises use. Decide for yourself whether to leave them out. | Die App weiß nicht, welche Muskeln diese Übungen beanspruchen. Entscheide selbst, ob du sie weglässt. | the exercises stand beside it |
| `planPause.assumption` | A rule of thumb, not medical advice. Go by how you feel. | Eine Faustregel, kein medizinischer Rat. Richte dich danach, wie du dich fühlst. | under the way back |
| `planPause.reason.ill` | Ill | Krank |  |
| `planPause.reason.injured` | Injured | Verletzt |  |
| `planPause.reason.travelling` | Travelling | Auf Reisen |  |
| `planPause.reason.other` | Something else | Etwas anderes |  |
| `planPause.plan.waits` | Your plan goes on where you left it. | Dein Plan geht dort weiter, wo du aufgehört hast. |  |
| `planPause.plan.goesOn` | The pause is short, so your plan goes on as it stands. | Die Pause ist kurz, deshalb geht dein Plan weiter, wie er ist. |  |
| `planPause.plan.raceStays` | Your race keeps its date, so your plan cannot wait. The weeks in between go by without you. | Dein Wettkampf behält sein Datum, deshalb kann dein Plan nicht warten. Die Wochen dazwischen vergehen ohne dich. |  |
| `planPause.plan.around` | Sessions that do not load the injured area stay in your plan. | Einheiten, die die verletzte Stelle nicht belasten, bleiben im Plan. |  |
| `planPause.wayBack.none` | You go on as before. | Du machst weiter wie vorher. |  |
| `planPause.wayBack.deep` | The first %lld days are easy: first about half of your training, then about three quarters. | Die ersten %lld Tage sind leicht: erst etwa die Hälfte deines Trainings, dann etwa drei Viertel. | number of days, 14 or 21 |
| `planPause.wayBack.light` | The first %lld days are easy, with about three quarters of your training. | Die ersten %lld Tage sind leicht, mit etwa drei Vierteln deines Trainings. | number of days, 3 to 7 |
| `planPause.refusal.already` | There is already a pause on these days. | An diesen Tagen gibt es schon eine Pause. |  |
| `planPause.refusal.dates` | The day you are back has to be after your first day off. | Der Tag, an dem du zurück bist, muss nach deinem ersten freien Tag liegen. |  |
| `planPause.refusal.notFound` | This pause no longer exists. | Diese Pause gibt es nicht mehr. |  |

## 5. and 6. Missing values and gaps (`ValueStateText`)

| Id | English (key) | German | Note |
|---|---|---|---|
| `value.learning.night` | Still learning. One more night. | Lernt dich noch kennen. Noch eine Nacht. |  |
| `value.learning.nights` | Still learning. %lld more nights. | Lernt dich noch kennen. Noch %lld Nächte. |  |
| `value.learning.day` | Still learning. One more day. | Lernt dich noch kennen. Noch ein Tag. | training load |
| `value.learning.days` | Still learning. %lld more days. | Lernt dich noch kennen. Noch %lld Tage. | training load |
| `value.wornTooLittle.hours` | Not worn long enough yet. About %lld more hours. | Noch nicht lange genug getragen. Noch etwa %lld Stunden. | from 90 minutes on. No rule needs it today |
| `value.wornTooLittle.minute` | Not worn long enough yet. About one more minute. | Noch nicht lange genug getragen. Noch etwa eine Minute. |  |
| `value.wornTooLittle.minutes` | Not worn long enough yet. About %lld more minutes. | Noch nicht lange genug getragen. Noch etwa %lld Minuten. |  |
| `value.wornTooLittle.night` | Your strap recorded too little last night. | Dein Strap hat letzte Nacht zu wenig aufgezeichnet. |  |
| `value.wornTooLittle` | Too few readings so far today. | Heute gibt es noch zu wenige Messwerte. |  |
| `value.moved` | You were moving too much to measure this. | Du hast dich zu viel bewegt, um das zu messen. |  |
| `value.notWorn.night` | You did not wear your strap last night. | Du hast deinen Strap letzte Nacht nicht getragen. |  |
| `value.notWorn` | Your strap was not on your wrist. | Dein Strap war nicht am Handgelenk. |  |
| `value.neverRecorded` | Nothing recorded yet. | Noch nichts aufgezeichnet. |  |
| `value.notSupported` | Your strap does not measure this. | Dein Strap misst das nicht. |  |
| `value.afterNight` | Comes after your next night. | Kommt nach deiner nächsten Nacht. |  |
| `value.notLoaded` | Still on your strap. | Noch auf deinem Strap. |  |
| `value.unclear` | No value today. The app cannot tell why. | Heute kein Wert. Die App kann nicht sagen, warum. |  |
| `value.estimated.neighbours` | Estimated from the readings before and after. | Geschätzt aus den Messwerten davor und danach. | curves |
| `value.estimated.watch` | Estimated. A watch measures only now and then. | Geschätzt. Eine Uhr misst nur ab und zu. |  |
| `value.estimated.partial` | Estimated. Part of the data is missing. | Geschätzt. Ein Teil der Daten fehlt. |  |
| `value.estimated.shortBaseline` | Estimated. The app is still getting to know you. | Geschätzt. Die App lernt dich noch kennen. |  |
| `value.estimated.pulseOnly` | Estimated from your pulse alone. | Nur aus deinem Puls geschätzt. |  |
| `value.estimated.beats` | Estimated from the time between your heartbeats. | Geschätzt aus der Zeit zwischen deinen Herzschlägen. |  |
| `value.estimated.unconfirmed` | Your strap's own figure. Nobody has confirmed how accurate it is. | Die eigene Angabe deines Straps. Niemand hat bestätigt, wie genau sie ist. |  |
| `value.next.nights` | Wear your strap at night. | Trage deinen Strap nachts. |  |
| `value.next.fit` | Wear your strap snug, a finger's width above the wrist bone. | Trage deinen Strap eng, einen Fingerbreit über dem Handgelenkknochen. |  |
| `value.next.keepOn` | Keep your strap on. | Behalte deinen Strap an. |  |
| `value.next.still` | It works again once you are calm. | Es geht wieder, sobald du zur Ruhe kommst. |  |
| `value.next.tonight` | Wear your strap tonight. | Trage deinen Strap heute Nacht. |  |
| `value.next.putOn` | Put your strap on. | Leg deinen Strap an. |  |
| `value.next.train` | It starts with your first workout. | Es beginnt mit deinem ersten Training. |  |
| `value.next.sync` | Keep your strap near your phone with the app open. | Halte deinen Strap in der Nähe des Telefons, mit geöffneter App. |  |

## 7. What matters to you (`OnboardingPackage`)

Nothing to translate: "Gain weight" and "A small surplus and plenty of protein, so the gain is mostly muscle." exist in every language.

## 8. Connection help (`StrapHelpText`)

| Id | English (key) | German | Note |
|---|---|---|---|
| `strapHelp.reason.empty` | Your strap was almost empty the last time it was connected. | Dein Strap war bei der letzten Verbindung fast leer. |  |
| `strapHelp.reason.outOfRange` | Your phone cannot find the strap right now. | Dein Telefon findet den Strap gerade nicht. |  |
| `strapHelp.reason.heldElsewhere` | Your strap refuses to pair. Another app or phone is probably using it. | Dein Strap lässt sich nicht koppeln. Wahrscheinlich nutzt ihn eine andere App oder ein anderes Telefon. |  |
| `strapHelp.reason.pairingLost` | Your strap and your phone no longer know each other. They need to be paired again. | Dein Strap und dein Telefon kennen sich nicht mehr. Sie müssen neu gekoppelt werden. |  |
| `strapHelp.reason.noAnswer` | Your strap does not answer when the app wants its stored data. | Dein Strap antwortet nicht, wenn die App seine gespeicherten Daten holen will. |  |
| `strapHelp.reason.keepsDropping` | The connection keeps breaking off before your data arrives. | Die Verbindung bricht immer wieder ab, bevor deine Daten ankommen. |  |
| `strapHelp.reason.noHistory` | Your strap is connected but sends no stored data. | Dein Strap ist verbunden, schickt aber keine gespeicherten Daten. |  |
| `strapHelp.reason.clockWrong` | The clock in your strap is wrong, so it stores nothing. | Die Uhr in deinem Strap geht falsch, deshalb speichert er nichts. |  |
| `strapHelp.reason.locked` | Your strap is locked and keeps its stored data. | Dein Strap ist gesperrt und behält seine gespeicherten Daten. |  |
| `strapHelp.comeClose` | Hold your phone next to the strap | Halte dein Telefon neben den Strap |  |
| `strapHelp.comeClose.how` | Keep both within an arm's length for a minute and leave the app open. | Lass beide eine Minute lang höchstens eine Armlänge auseinander und die App geöffnet. |  |
| `strapHelp.reconnect` | Connect again | Neu verbinden |  |
| `strapHelp.reconnect.how` | Then keep the phone close for a few minutes. Your oldest data comes first. | Bleib danach ein paar Minuten mit dem Telefon in der Nähe. Deine ältesten Daten kommen zuerst. |  |
| `strapHelp.closeOtherApps` | Close other apps that use the strap | Schließe andere Apps, die den Strap nutzen |  |
| `strapHelp.closeOtherApps.how` | The strap talks to one app at a time. Think of a second phone or tablet too, and turn off Bluetooth there. | Der Strap spricht immer nur mit einer App. Denk auch an ein zweites Telefon oder Tablet und schalte dort Bluetooth aus. |  |
| `strapHelp.charge` | Charge the strap | Lade den Strap |  |
| `strapHelp.charge.how` | Half an hour is enough to find out if this was the reason. | Eine halbe Stunde reicht, um zu sehen, ob es daran lag. |  |
| `strapHelp.chargeFull` | Charge the strap to 100% | Lade den Strap auf 100% |  |
| `strapHelp.chargeFull.how` | Only then does its clock start again. Connect it while it is full. | Erst dann läuft seine Uhr wieder an. Verbinde ihn, solange er voll ist. |  |
| `strapHelp.keepAlive` | Let the app run in the background | Lass die App im Hintergrund laufen | Android |
| `strapHelp.keepAlive.how` | Your phone ends apps it thinks you do not need. Exempt this one from battery saving. | Dein Telefon beendet Apps, die es für unnötig hält. Nimm diese vom Energiesparen aus. | Android |
| `strapHelp.toggleBluetooth` | Turn Bluetooth off and on | Schalte Bluetooth aus und wieder ein |  |
| `strapHelp.toggleBluetooth.how` | Wait ten seconds in between. Other devices connect again by themselves. | Warte dazwischen zehn Sekunden. Andere Geräte verbinden sich von selbst wieder. |  |
| `strapHelp.restartPhone` | Restart your phone | Starte dein Telefon neu |  |
| `strapHelp.restartPhone.how` | This also clears connections that got stuck. | Das löst auch Verbindungen, die hängen geblieben sind. |  |
| `strapHelp.forgetOnPhone` | Remove the old pairing | Entferne die alte Kopplung |  |
| `strapHelp.forgetOnPhone.how.iPhone` | Open Settings, Bluetooth, tap the i beside your strap and choose Forget This Device. If it is not listed, this is done. | Öffne Einstellungen, Bluetooth, tippe auf das i neben deinem Strap und wähle Dieses Gerät ignorieren. Steht er nicht in der Liste, ist das erledigt. |  |
| `strapHelp.forgetOnPhone.how.mac` | Open System Settings, Bluetooth, and forget your strap. If it is not listed, this is done. | Öffne Systemeinstellungen, Bluetooth, und entferne deinen Strap. Steht er nicht in der Liste, ist das erledigt. |  |
| `strapHelp.forgetOnPhone.how.android` | Open the Bluetooth settings, tap the gear beside your strap and choose Forget. If it is not listed, this is done. | Öffne die Bluetooth-Einstellungen, tippe auf das Zahnrad neben deinem Strap und wähle Entkoppeln. Steht er nicht in der Liste, ist das erledigt. | the word on the button differs by maker |
| `strapHelp.pairingMode` | Pair the strap again | Kopple den Strap neu |  |
| `strapHelp.pairingMode.how` | Tap the strap again and again until its lights flash blue. Then connect it here. | Tippe mehrmals auf den Strap, bis seine Lichter blau blinken. Verbinde ihn dann hier. |  |
| `strapHelp.restartStrap` | Restart the strap | Starte den Strap neu |  |
| `strapHelp.restartStrap.how` | You find this under Devices. What it has stored is kept. | Das findest du unter Geräte. Was er gespeichert hat, bleibt erhalten. |  |
| `strapHelp.unlock` | See what you can do | Sieh nach, was du tun kannst |  |
| `strapHelp.unlock.how` | Connecting again does not help with this. | Neu verbinden hilft hier nicht. |  |
| `strapHelp.nothingHelped` | None of this helped? Send a report in Settings, under Help. The strap log in it shows what went wrong. | Nichts davon hat geholfen? Schicke in den Einstellungen unter Hilfe einen Bericht. Das Strap-Protokoll darin zeigt, was schiefging. |  |

## Loops from a region (`LoopText`, `RouteRegionText`, `RouteCredits`)

| Id | English (key) | German | Note |
|---|---|---|---|
| `loops.title` | New loops from here | Neue Runden ab hier | title |
| `loops.method` | Worked out on your phone from open map data. Where you are stays on the phone. | Auf deinem Telefon aus freien Kartendaten berechnet. Wo du bist, bleibt auf dem Telefon. |  |
| `loops.care` | Map data can be wrong or out of date. Look out for yourself, and keep to signs and closures. | Kartendaten können falsch oder veraltet sein. Achte selbst auf den Weg, auf Schilder und auf Sperrungen. | with every loop |
| `loops.climb.about` | About %lld m of climb | Etwa %lld m Anstieg | with every loop |
| `loops.climb.none` | Hardly any climb | Kaum Anstieg | in its place when it rounds to zero |
| `loops.climb.method` | The climb is worked out from map data and is only approximate. | Der Anstieg ist aus Kartendaten berechnet und nur ungefähr. | once under the loops |
| `loops.terrain.flat` | Flat | Flach | beside the climb |
| `loops.terrain.rolling` | Rolling | Wellig | beside the climb |
| `loops.terrain.hilly` | Hilly | Hügelig | beside the climb |
| `loops.unfinished` | The search was not finished. There may be better loops. | Die Suche wurde nicht fertig. Vielleicht gibt es bessere Runden. | under loops |
| `loops.offer.longer` | Keep looking | Weiter suchen | button |
| `loops.offer.looser` | Show loops that fit less well | Auch Runden zeigen, die weniger gut passen | button |
| `loops.brokenRegion` | The map data of %@ cannot be read. Load that region again. | Die Kartendaten von %@ lassen sich nicht lesen. Lade diese Region neu. | beside the answer, offer the regions |
| `loops.credit` | © OpenStreetMap contributors | © OpenStreetMap-Mitwirkende | with every loop, map and shared picture |
| `loops.license` | The region files are made from this data and are available under the same licence, the Open Database License (ODbL) 1.0. | Die Dateien der Regionen sind aus diesen Daten gemacht und stehen unter derselben Lizenz, der Open Database License (ODbL) 1.0. | page with licences |
| `loops.ground.firm` | Mostly paved | Meist befestigt |  |
| `loops.ground.soft` | Mostly paths and gravel | Meist Pfade und Schotter |  |
| `loops.ground.mixed` | Paved and unpaved | Befestigt und unbefestigt |  |
| `loops.ground.unknown` | Ground partly unknown | Untergrund zum Teil unbekannt |  |
| `loops.note.notFlatter` | It does not get much flatter here. | Viel flacher geht es hier nicht. |  |
| `loops.note.notHillier` | It does not get much hillier here. | Viel hügeliger geht es hier nicht. |  |
| `loops.note.mainRoad` | Partly along a main road. | Zum Teil an einer Hauptstraße. |  |
| `loops.note.steps` | There are steps on the way. | Auf dem Weg gibt es eine Treppe. | cycling |
| `loops.note.closedAtTimes` | Part of the way is closed at certain times. Look at the signs. | Ein Teil des Weges ist zu bestimmten Zeiten gesperrt. Achte auf die Schilder. |  |
| `loops.note.fitsLess` | Fits your wish less well. | Passt weniger gut zu deinem Wunsch. | only after the second button |
| `loops.note.repeats` | Part of the way comes twice, or runs right beside itself. | Ein Teil des Weges kommt doppelt vor oder verläuft direkt daneben. | only after the second button |
| `loops.note.startAway` | Starts at the nearest way, a little away from you. | Beginnt am nächsten Weg, ein Stück von dir entfernt. |  |
| `loops.missing.noPace` | Your pace is not known yet. Choose a distance instead of a time. | Dein Tempo ist noch nicht bekannt. Wähle eine Strecke statt einer Zeit. |  |
| `loops.missing.length` | Loops can be %lld to %lld km long for this sport. | Runden können in dieser Sportart %lld bis %lld km lang sein. |  |
| `loops.missing.noRegion` | There is no map data for this place on your phone yet. | Für diesen Ort sind noch keine Kartendaten auf deinem Telefon. | offer the regions |
| `loops.missing.broken` | The map data for this place cannot be read. Load the region again. | Die Kartendaten für diesen Ort lassen sich nicht lesen. Lade die Region neu. | offer the regions |
| `loops.missing.noWays` | The map data has no way for this sport close to you. | In den Kartendaten ist in deiner Nähe kein Weg für diese Sportart. |  |
| `loops.missing.notFinished` | The search was not finished in time. There may still be a good loop here. | Die Suche wurde nicht rechtzeitig fertig. Vielleicht gibt es hier trotzdem eine gute Runde. | with the buttons |
| `loops.missing.notFinishedLonger` | The search was not finished this time either. Try a shorter loop. | Die Suche wurde auch diesmal nicht fertig. Versuche eine kürzere Runde. | after the first button |
| `loops.missing.noLoop` | No good loop of this length was found here. Try another distance or another start. | Hier wurde keine gute Runde in dieser Länge gefunden. Versuche eine andere Strecke oder einen anderen Start. |  |
| `loops.missing.regionEnds` | The map data ends close by. Load the region next to it, or start somewhere else. | Die Kartendaten enden hier in der Nähe. Lade die Region daneben oder starte woanders. | offer the regions |
| `loops.choice.anyGround` | Any ground | Jeder Untergrund | choice |
| `loops.choice.firm` | Paved | Befestigt | choice |
| `loops.choice.soft` | Paths and gravel | Pfade und Schotter | choice |
| `loops.choice.anyHills` | Flat or hilly | Flach oder hügelig | choice |
| `loops.choice.flat` | As flat as possible | So flach wie möglich | choice |
| `loops.choice.hilly` | Hilly | Hügelig | choice |
| `regions.title` | Map data on this phone | Kartendaten auf diesem Telefon | title |
| `regions.intro` | Load a region once. After that, loops are found without network. | Lade eine Region einmal. Danach werden Runden ohne Netz gefunden. |  |
| `regions.ask` | Load %@ (%lld MB)? The server sees your internet address and which region you load. It is not told where you are. | %@ laden (%lld MB)? Der Server sieht deine Internetadresse und welche Region du lädst. Wo du bist, erfährt er nicht. | before a download, with yes and no |
| `regions.state.notLoaded` | Not loaded | Nicht geladen |  |
| `regions.state.loaded` | Loaded | Geladen |  |
| `regions.state.update` | Newer map data available | Neuere Kartendaten verfügbar |  |
| `regions.state.needsNewerApp` | Needs a newer version of the app | Braucht eine neuere Version der App |  |
| `regions.state.broken` | Cannot be read. Load it again. | Nicht lesbar. Lade sie neu. |  |
| `regions.notYet` | Forge has no map data to load yet. Until there is some, no new routes can be worked out here. | Forge hat noch keine Kartendaten zum Laden. Bis es welche gibt, lassen sich hier keine neuen Routen finden. | page "New routes" while nothing is published |
| `regions.notYet.next` | Your own routes need none. Those that fit stand in every planned run and ride. | Deine eigenen Routen brauchen keine. Die passenden stehen bei jedem geplanten Lauf und jeder geplanten Fahrt. | under it |
| `regions.servedBy` | It comes from %@. | Sie kommt von %@. | under the question before the list and before a file; the name of the server |
| `regions.look` | Loading the list tells the server your internet address. It is not told where you are. | Beim Laden der Liste sieht der Server deine Internetadresse. Wo du bist, erfährt er nicht. | above the button that loads the list |
| `regions.old` | This map data is more than a year old. Ways may have changed since. | Diese Kartendaten sind mehr als ein Jahr alt. Wege können sich seitdem geändert haben. | above the loops |
| `regions.noNetwork` | That did not load. Check your internet connection and try again. | Das wurde nicht geladen. Prüfe deine Internetverbindung und versuche es noch einmal. |  |
| `regions.refusal.notAList` | The list of regions could not be read. Try again later. | Die Liste der Regionen ließ sich nicht lesen. Versuche es später noch einmal. |  |
| `regions.refusal.listTooNew` | The list of regions needs a newer version of the app. | Die Liste der Regionen braucht eine neuere Version der App. |  |
| `regions.refusal.damaged` | The file did not arrive complete. Load it again. | Die Datei ist nicht vollständig angekommen. Lade sie noch einmal. |  |
| `regions.refusal.notARegion` | This is not a file with map data. | Das ist keine Datei mit Kartendaten. |  |
| `regions.refusal.tooNew` | This map data needs a newer version of the app. | Diese Kartendaten brauchen eine neuere Version der App. |  |
| `regions.refusal.tooOld` | This map data is too old for the app. Load it again. | Diese Kartendaten sind zu alt für die App. Lade sie neu. |  |
| `regions.refusal.space` | There is not enough free space for this region. | Für diese Region ist nicht genug Platz frei. |  |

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
