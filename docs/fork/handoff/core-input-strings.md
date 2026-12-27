# New words for screens: spoken sets, one line, lab reports

Suggested texts for the pages described in [`core-input.md`](core-input.md), for `Strand/Resources/Localizable.xcstrings`.
None of them is in the code yet; the core returns codes (`missing`, `refusal`, `reason`, `doubts`) and no sentences.
Exception: the marker names in the last table, which `MarkerCatalog` already carries.

## Spoken set

| For | English (key) | German |
|---|---|---|
| Title of the proposal | Did I get that right? | Habe ich das richtig verstanden? |
| What was heard | Heard: %@ | Gehört: %@ |
| `newSet` | Add this set | Diesen Satz hinzufügen |
| `correctsLast` | Correct the last set | Letzten Satz korrigieren |
| Several proposals | Which one did you mean? | Was davon hast du gemeint? |
| `exerciseChoices` | Which exercise? | Welche Übung? |
| origin `lastSet`, `lastSetChanged` | From your last set | Aus deinem letzten Satz |
| `missing` weight | How much weight? | Wie viel Gewicht? |
| `missing` reps | How many reps? | Wie viele Wiederholungen? |
| `missing` left, right | How many reps on each side? | Wie viele Wiederholungen pro Seite? |
| `missing` seconds | How long? | Wie lange? |
| `missing` distance | How far? | Wie weit? |
| `missing` effort | How hard was it? | Wie anstrengend war es? |
| `notRecorded` | This exercise doesn't record that: %@ | Das wird bei dieser Übung nicht erfasst: %@ |
| `empty` | I didn't hear anything. | Ich habe nichts gehört. |
| `notASet`, `unknownWords` | I didn't understand that as a set. | Das habe ich nicht als Satz verstanden. |
| `unclearNumber` | Is that the weight or the reps? Say both, for example "80 kilos for 8". | Ist das das Gewicht oder sind es die Wiederholungen? Sag beides, zum Beispiel „80 Kilo mal 8“. |
| `severalSets` | One set at a time, please. | Bitte immer nur einen Satz auf einmal. |
| `unclearUnit` | Kilograms or pounds? | Kilogramm oder Pfund (lb)? |
| `noLastSet` | There is no set yet to repeat or correct. | Es gibt noch keinen Satz zum Wiederholen oder Korrigieren. |
| `outOfRange` | That number is too high for a set. | Diese Zahl ist zu hoch für einen Satz. |

## One line for anything

| For | English (key) | German |
|---|---|---|
| Field | What do you want to log? | Was möchtest du eintragen? |
| Example in the field | Coffee and 500 ml water | Kaffee und 500 ml Wasser |
| Confirm one entry | Log this | Eintragen |
| Drop one entry | Leave out | Weglassen |
| `likely` | Please check | Bitte prüfen |
| `cannotLog` | Forge cannot log this yet | Das kann Forge noch nicht eintragen |
| `missing` amount | How much? | Wie viel? |
| `missing` size | Which size? | Welche Größe? |
| `missing` minutes | How many minutes? | Wie viele Minuten? |
| `missing` name | What was it? | Was war es? |
| precision `day` or `part` | What time was that? | Um wie viel Uhr war das? |
| `foods` with several items | Which food do you mean? | Welches Lebensmittel meinst du? |
| `food` without items | This food isn't here yet. Search for it or enter it yourself. | Dieses Lebensmittel gibt es hier noch nicht. Suche danach oder trage es selbst ein. |
| `leftover` | I didn't understand this: %@ | Das habe ich nicht verstanden: %@ |
| Offer beside it, only on tap | Ask the coach | Coach fragen |

## Lab reports

| For | English (key) | German |
|---|---|---|
| Heading | Values found | Gefundene Werte |
| Above the list | Compare each value with your report before you save it. | Vergleiche jeden Wert mit deinem Befund, bevor du ihn speicherst. |
| `line` | On the report: %@ | Auf dem Befund: %@ |
| `converted` | Converted from %@ | Umgerechnet aus %@ |
| `referenceText` | Range on your report: %@ | Bereich auf deinem Befund: %@ |
| `bound` below | Below %@ | Unter %@ |
| `bound` above | Above %@ | Über %@ |
| `flag` high, low, marked | Marked high by the lab / Marked low by the lab / Marked by the lab | Vom Labor als hoch markiert / Vom Labor als niedrig markiert / Vom Labor markiert |
| doubt `fasting` | Were you fasting? | Warst du nüchtern? |
| doubt `name` | Is this the right value? | Ist das der richtige Wert? |
| doubt `columns` | The columns were torn apart. Please check this value. | Die Spalten waren auseinandergerissen. Bitte prüfe diesen Wert. |
| doubt `recognition` | Read from a picture. Please compare this value with the sheet. | Von einem Bild gelesen. Bitte vergleiche diesen Wert mit dem Blatt. |
| Above the values of a photo | We ask when a value isn't certain. Values outside the printed range often need a second look. | Wir fragen nach, wenn ein Wert nicht sicher ist. Werte außerhalb des gedruckten Bereichs brauchen oft einen zweiten Blick. |
| Nothing found on a photo | No lab values found. Try again with more light and the sheet flat, or type them in. | Keine Laborwerte gefunden. Versuche es mit mehr Licht und flachem Blatt noch einmal oder tippe sie ein. |
| Choice of the language of the sheet | Language of the sheet | Sprache des Blatts |
| doubt `flag` | The lab's mark and range don't match. Please check this value. | Markierung und Bereich des Labors passen nicht zusammen. Bitte prüfe diesen Wert. |
| doubt `range` | Several ranges were printed. None was taken over. | Es standen mehrere Bereiche da. Keiner wurde übernommen. |
| Heading of `unassigned` | Not taken over | Nicht übernommen |
| `unknown` | Forge doesn't know this value | Diesen Wert kennt Forge nicht |
| `unit` | The unit is missing or doesn't fit | Die Einheit fehlt oder passt nicht |
| `several` | Several numbers on one line | Mehrere Zahlen in einer Zeile |
| `specimen` | Not a blood value | Kein Blutwert |
| `kind` | A related value that Forge doesn't store | Ein verwandter Wert, den Forge nicht speichert |
| `value` | The number can't be read | Die Zahl ist nicht lesbar |
| `columns` | Name and number couldn't be matched | Name und Zahl ließen sich nicht zuordnen |
| `twice` | Printed twice with different numbers | Steht zweimal mit verschiedenen Zahlen da |
| No `suggestedDay` | When was the blood taken? | Wann wurde das Blut abgenommen? |
| `alternatives` | Which day is meant? | Welcher Tag ist gemeint? |
| `severalPeople` | This text has two dates of birth. Only save your own values. | In diesem Text stehen zwei Geburtsdaten. Speichere nur deine eigenen Werte. |
| Printed range not understood | Forge could not read this range, so the value is not rated. | Forge konnte diesen Bereich nicht lesen, deshalb wird der Wert nicht eingeordnet. |
| `textTooLarge` | This text is too long to read. | Dieser Text ist zu lang zum Einlesen. |

## Marker names (`MarkerCatalog.displayName`)

Not in the catalogue today. The last eight were missing before this package.

| English (key) | German |
|---|---|
| Leukocytes | Leukozyten |
| Erythrocytes | Erythrozyten |
| Haematocrit | Hämatokrit |
| MCV | MCV |
| MCH | MCH |
| MCHC | MCHC |
| RDW | RDW |
| Platelets | Thrombozyten |
| MPV | MPV |
| Neutrophils | Neutrophile |
| Neutrophils % | Neutrophile % |
| Lymphocytes | Lymphozyten |
| Lymphocytes % | Lymphozyten % |
| Monocytes | Monozyten |
| Monocytes % | Monozyten % |
| Eosinophils | Eosinophile |
| Eosinophils % | Eosinophile % |
| Basophils | Basophile |
| Basophils % | Basophile % |
| ESR | Blutsenkung (BSG) |
| Urea | Harnstoff |
| Uric acid | Harnsäure |
| Total protein | Gesamteiweiß |
| Albumin | Albumin |
| Total bilirubin | Bilirubin gesamt |
| Direct bilirubin | Bilirubin direkt |
| Alkaline phosphatase | Alkalische Phosphatase |
| LDH | LDH |
| Lipase | Lipase |
| Amylase | Amylase |
| Creatine kinase | Kreatinkinase (CK) |
| Phosphate | Phosphat |
| Chloride | Chlorid |
| Transferrin | Transferrin |
| Non-HDL cholesterol | Non-HDL-Cholesterin |
| Lipoprotein(a) | Lipoprotein(a) |
| Apolipoprotein B | Apolipoprotein B |
| Homocysteine | Homocystein |
| INR | INR |
| Fibrinogen | Fibrinogen |
| Free T3 | Freies T3 |
| PSA | PSA |
| Insulin | Insulin |
| Cortisol | Cortisol |
| Testosterone | Testosteron |
| HbA1c | HbA1c |
| Ferritin | Ferritin |
| TSH | TSH |
| Free T4 | Freies T4 |
| eGFR | eGFR |
| ALT | ALT (GPT) |
| AST | AST (GOT) |
| GGT | GGT |
