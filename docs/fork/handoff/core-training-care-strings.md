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
| `span.shortened` | Shortened. Recorded from %1$@ to %2$@. | Gekürzt. Aufgezeichnet von %1$@ bis %2$@. | two times of day |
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
