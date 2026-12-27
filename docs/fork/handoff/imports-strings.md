# New words for screens: imports

For `Strand/Resources/Localizable.xcstrings`. Both phones read them there: the iPhone through `String(localized:)`,
Android through the core (`ImportReportText`, `ImportProblemText`) and `StudioText.t`. Nothing goes into
`res/values*`. Until they are in the catalogue both phones show the English text, and `Tools/i18n_audit.py --ci`
reports them as missing.

Keys already in the catalogue and reused: Days, Nights, Workouts, Sets, Weigh-ins, Body measurements, Lab values,
Journal answers, Progress photos, Coach messages, Importing….

## Card on the import page (`DataSourcesView`, `DataSourcesScreen`)

| English (key) | German |
|---|---|
| Aura backup | Aura-Backup |
| Coming from Aura? Make a backup there and choose the file here. Forge adds what it doesn't have yet: strap readings, nights, workouts, food, weight, journal and more. Only nights you corrected there replace nights here that you never corrected. | Du kommst von Aura? Erstelle dort ein Backup und wähle die Datei hier aus. Forge ergänzt, was noch fehlt: Messwerte vom Strap, Nächte, Trainings, Essen, Gewicht, Tagebuch und mehr. Nur Nächte, die du dort korrigiert hast, ersetzen Nächte hier, die du nie korrigiert hast. |
| Choose Aura backup… | Aura-Backup auswählen… |

## Report after an import (`ImportReportText`)

A count follows each name after a colon ("Nights: 12").

| English (key) | German |
|---|---|
| Added from your Aura backup: | Aus deinem Aura-Backup ergänzt: |
| Nothing new. Everything Forge can use from this backup is already here. | Nichts Neues. Alles, was Forge aus diesem Backup nutzen kann, ist schon da. |
| This backup holds nothing Forge can use. | In diesem Backup ist nichts, was Forge nutzen kann. |
| Forge now works out the days with new readings. That can take a few minutes. | Forge wertet jetzt die Tage mit neuen Messwerten aus. Das kann ein paar Minuten dauern. |
| Already here and left as they were | Schon da und unverändert gelassen |
| Not taken over yet: | Noch nicht übernommen: |
| Entries Forge doesn't know and left out | Einträge, die Forge nicht kennt und ausgelassen hat |
| Entries that could not be read | Einträge, die nicht gelesen werden konnten |
| Minutes of heart rate | Minuten mit Herzfrequenz |
| Strap readings | Messwerte vom Strap |
| Nights you corrected | Von dir korrigierte Nächte |
| Nights here with the times you corrected in Aura | Nächte hier mit den Zeiten, die du in Aura korrigiert hast |
| Strength workouts | Krafttrainings |
| Workout ratings | Trainingsbewertungen |
| Food entries | Essenseinträge |
| Your own foods | Eigene Lebensmittel |
| Cycle entries | Zykluseinträge |
| Daily values | Tageswerte |
| ECG readings | EKG-Messungen |
| Live sessions | Live-Einheiten |
| Sober log | Nüchtern-Protokoll |
| Medications | Medikamente |
| Training plans | Trainingspläne |
| Meal plans | Essenspläne |
| Other cycle notes | Weitere Zyklusnotizen |
| Foods without a serving weight | Lebensmittel ohne Portionsgewicht |
| Other log entries | Weitere Protokolleinträge |
| Other records | Weitere Datensätze |

Heading of the same lines before the import (`ImportReportText.forkBackupPreview`, not on a page yet):

| English (key) | German |
|---|---|
| What this import does: | Das macht dieser Import: |

## When the file is another one (`ImportProblemText`)

| English (key) | German |
|---|---|
| This is a Forge backup. Restore it in Settings under Backup instead. | Das ist ein Forge-Backup. Stelle es stattdessen in den Einstellungen unter Backup wieder her. |
| This isn't an Aura backup. Make a backup in Aura and choose that file here. | Das ist kein Aura-Backup. Erstelle in Aura ein Backup und wähle diese Datei hier aus. |
