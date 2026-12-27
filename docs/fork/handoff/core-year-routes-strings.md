# Year in sport and routes: texts of the core, English and German

The English text is the catalogue key (`CatalogPhrase.key`). The core falls back to it until the key is in
`Strand/Resources/Localizable.xcstrings`. `%lld` is a whole number and `%@` a word or a year that is filled in; the order stays.
"in catalogue" marks a key that already exists there with the German text shown, so nothing is to add. No text uses a dash as
punctuation.

The other languages of the app are open.

## The year (`YearText`)

| Id | English (key) | German | Note |
|---|---|---|---|
| `year.title` | Your sport in %@ | Dein Sport %@ | the year |
| `year.title.running` | Your sport in %@ so far | Dein Sport %@ bis heute | the year |
| `year.chapter.time` | Training time | Trainingszeit | in catalogue |
| `year.chapter.distance` | Distance | Distanz | in catalogue |
| `year.chapter.climb` | Climb | Anstieg | in catalogue |
| `year.chapter.days` | Days with training | Tage mit Training |  |
| `year.chapter.weeks` | Weeks of training | Trainingswochen |  |
| `year.chapter.strongestMonth` | Your strongest month | Dein stärkster Monat |  |
| `year.chapter.sport` | Your favourite sport | Deine liebste Sportart |  |
| `year.chapter.exercise` | Your favourite exercise | Deine liebste Übung |  |
| `year.chapter.partOfDay` | Your time of day | Deine Tageszeit |  |
| `year.chapter.bestTimes` | Best times | Bestzeiten |  |
| `year.chapter.records` | Records | Rekorde |  |
| `year.chapter.restingHeartRate` | Resting heart rate | Ruhepuls | in catalogue |
| `year.chapter.hrv` | HRV | HRV | in catalogue |
| `year.chapter.medals` | Medals | Medaillen |  |
| `year.line.time` | In %lld sessions. | In %lld Einheiten. |  |
| `year.line.distance` | Measured in %lld of %lld sessions of endurance and other cardio. | Gemessen in %lld von %lld Einheiten mit Ausdauer und anderem Cardio. |  |
| `year.line.distance.all` | Measured in all %lld sessions of endurance and other cardio. | Gemessen in allen %lld Einheiten mit Ausdauer und anderem Cardio. |  |
| `year.line.climb` | Uphill, measured in %lld of %lld sessions of endurance and other cardio. | Bergauf, gemessen in %lld von %lld Einheiten mit Ausdauer und anderem Cardio. |  |
| `year.line.climb.all` | Uphill, measured in all %lld sessions of endurance and other cardio. | Bergauf, gemessen in allen %lld Einheiten mit Ausdauer und anderem Cardio. |  |
| `year.line.days` | Days with at least ten minutes of training. The others were for recovery. | Tage mit mindestens zehn Minuten Training. Die anderen waren zum Erholen da. |  |
| `year.line.weeks` | Weeks with training on at least two days, in total. Breaks cost nothing. | Wochen mit Training an mindestens zwei Tagen, alle zusammen. Pausen kosten nichts. |  |
| `year.line.strongestMonth` | The month with the most training time. | Der Monat mit der meisten Trainingszeit. |  |
| `year.line.sport` | %lld of %lld sessions. | %lld von %lld Einheiten. |  |
| `year.line.exercise` | In %lld sessions, more than any other. | In %lld Einheiten, öfter als jede andere. |  |
| `year.line.partOfDay` | %lld of %lld sessions began then. | %lld von %lld Einheiten begannen in dieser Zeit. |  |
| `year.line.bestTimes` | The fastest of the year, found inside your recorded routes. | Die schnellsten des Jahres, gesucht in deinen aufgezeichneten Strecken. |  |
| `year.line.records` | Heavier or farther than ever before. | Schwerer oder weiter als je zuvor. |  |
| `year.line.restingHeartRate` | The average of %lld nights. | Der Durchschnitt aus %lld Nächten. |  |
| `year.line.hrv` | How much your heart rate varies between beats, the average of %lld nights. | Wie stark dein Puls von Schlag zu Schlag schwankt, im Durchschnitt aus %lld Nächten. |  |
| `year.line.medals` | Earned in this year. | In diesem Jahr verdient. |  |
| `year.before` | The year before (%@) | Das Jahr davor (%@) | the year |
| `year.before.running` | The year before up to the same day (%@) | Das Jahr davor bis zum selben Tag (%@) | the year |
| `year.part.morning` | Morning | Morgen | in catalogue |
| `year.part.afternoon` | Afternoon | Nachmittag |  |
| `year.part.evening` | Evening | Abend | in catalogue |
| `year.part.night` | Night | Nacht | in catalogue |
| `year.hidden.sport` | Another sport | Andere Sportart | in catalogue |
| `year.hidden.exercise` | Another exercise | Eine andere Übung |  |
| `year.hidden.goal` | A goal of your own | Ein eigenes Ziel |  |
| `year.bestEver` | Still your best | Bis heute deine beste |  |
| `year.empty` | Not enough training in %@ yet. This page begins with %lld sessions. | Noch zu wenig Training in %@. Diese Seite beginnt ab %lld Einheiten. | the year, 10 |
| `year.undecided.one` | One session may be stored twice. Answer the question in Training and it counts once. | Eine Einheit ist vielleicht doppelt gespeichert. Beantworte die Frage im Training, dann zählt sie einmal. |  |
| `year.undecided` | %lld sessions may be stored twice. Answer the questions in Training and they count once. | %lld Einheiten sind vielleicht doppelt gespeichert. Beantworte die Fragen im Training, dann zählen sie einmal. |  |
| `year.share.note` | A shared picture leaves out names you wrote yourself, the hours you train at, where your ways begin and end, and every way near your private places. | Ein geteiltes Bild zeigt keine selbst geschriebenen Namen und keine Uhrzeiten deiner Einheiten. Es zeigt auch nicht, wo deine Wege beginnen und enden, und keinen Weg nahe deinen privaten Orten. |  |
| `year.share.health` | Show heart values on shared pictures | Herzwerte auf geteilten Bildern zeigen |  |

Numbers with a unit are not in the texts. The page writes them in the wearer's units. The names of distances and medals come from
`RouteText` and `MedalText`, whose lists are in `core-endurance-strings.md` and `core-round-b-strings.md`.

## Routes, only if they are built

The trial has no texts in code. These are proposals for the page.

| English | German | Note |
|---|---|---|
| Find a loop for today | Eine Runde für heute finden |  |
| Load the ways of this region? About %lld MB. After that no network is needed. | Die Wege dieser Region laden? Etwa %lld MB. Danach geht es ohne Netz. | before any download |
| As flat as possible | Möglichst flach |  |
| Hilly | Hügelig |  |
| Hillier than your plan wants today. There is nothing flatter here. | Hügeliger, als dein Plan es heute will. Flacher geht es hier nicht. |  |
| No good loop of this length starts here. Try another length or start. | Hier beginnt keine gute Runde in dieser Länge. Versuche eine andere Länge oder einen anderen Start. |  |
| Look at the way before you go. The map does not know closures, traffic or ice. | Sieh dir den Weg vorher an. Die Karte kennt keine Sperrungen, keinen Verkehr und kein Eis. |  |
| © OpenStreetMap contributors | © OpenStreetMap-Mitwirkende | must be shown wherever a route is offered |
