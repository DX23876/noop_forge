import Foundation

/// The words `CoachFigureCheck` knows, per app language: measures, units, days, and the small words that tell a statement
/// about the wearer's data from a proposal or general knowledge. One line per meaning, phrases divided by `|`; a trailing
/// `*` takes any ending (`Schlaf*`). A phrase may stand under several meanings. Chinese phrases match anywhere in the line,
/// everything else at the start of a word; the longest phrase wins.
enum CoachFigureWords {
    /// What a phrase means. The raw names are the keys of the tables below.
    enum Tag: String, CaseIterable {
        // Measures
        case charge, effort, sleep, deep, rem, light, eff, hrv, rhr, hr, hrmax, spo2, resp, skin, steps, water, weight
        case protein, carbs, fat, fibre, food, burn, foodNote, debt, need, bed, wake, breaks, zone, e1rm, volume, load
        case training, vo2, stress, sleepScore, caffeine, basal, lift
        // Sports
        case run, ride, swim, walk, hike, row, yoga, strength
        // Units
        case uMin, uH, uSec, uKm, uMi, uM, uKg, uG, uLb, uMs, uBpm, uKcal, uKj, uL, uMl, uPct, uPt, uC, uStep, uBr
        case uDay, uWeek, uMonth, uNight, uYear, uTimes, uConc, uOclock, am, pm, uRep, uSet, uPerKg
        // Days
        case today, yesterday, beforeYesterday, lastNight, nightBefore, tomorrow, christmasEve, christmas
        case d1, d2, d3, d4, d5, d6, d7
        case m1, m2, m3, m4, m5, m6, m7, m8, m9, m10, m11, m12
        case thisWeek, lastWeek, thisMonth, since, last, ago, night, weekday
        // Small words
        case avg, sum, up, down, than, approx, under, over, propose, general, past, poss, goal, to, and, from, perDay, half, but
        case scale, forecast, latest, clock, best, gentle
    }

    static let shared: [String] = ["""
    hrv = hrv|rmssd
    rem = rem
    spo2 = spo2|spo₂
    vo2 = vo2max|vo₂max|vo2 max|vo₂ max|vo2|vo₂
    charge = charge
    effort = effort|trimp|strain
    uKm = km
    uKg = kg
    uG = g|gr
    uLb = lb|lbs
    uMs = ms
    uBpm = bpm
    uKcal = kcal
    uKj = kj
    uMin = min|min.|mins
    uH = h|hr|hrs
    uL = l
    uMl = ml
    uPct = %|％
    uC = °c|° c|℃
    uM = m
    uConc = mmol/l|µmol/l|μmol/l|umol/l|µg/l|μg/l|ug/l|ng/ml|mg/dl|mmol/mol|g/dl|g/l|nmol/l|pmol/l|miu/l|mu/l|iu/l|u/l|pg/ml|µg/dl
    uPerKg = g/kg|kcal/kg
    zone = zone 1|zone 2|zone 3|zone 4|zone 5|z1|z2|z3|z4|z5
    """]

    static let tables: [String: String] = [
    "en": """
    effort = effort*|exertion|day strain
    charge = recovery score|recovery|your score|score
    sleep = sleep|slept|asleep|night's sleep
    sleepScore = sleep score|sleep quality|rest score|rest
    deep = deep sleep|deep
    light = light sleep|light
    rem = rem sleep
    eff = efficiency|sleep efficiency
    hrv = heart rate variability|variability
    rhr = resting heart rate|resting hr|resting pulse|resting rate|resting
    hr = heart rate|average hr|avg hr|pulse|hr
    hrmax = max heart rate|maximum heart rate|max hr|hrmax
    spo2 = blood oxygen|oxygen saturation|oxygen
    resp = respiratory rate|breathing rate|respiration|breaths|breathing
    skin = skin temperature|skin temp|temperature
    steps = steps|step count
    water = water|fluids|fluid|hydration|drank|drunk|drink
    weight = weight|weigh-in|weigh|weighed|scale|bodyweight|body weight
    protein = protein
    carbs = carbs|carbohydrates|carbohydrate|carb
    fat = fat
    fibre = fibre|fiber
    food = calories|intake|ate|eaten|eating|food|meals|meal|breakfast|lunch|dinner|snack|logged
    burn = burned|burnt|burn|burning|expenditure
    basal = basal|bmr|resting burn
    foodNote = food note|food score|nutrition score|nutrition note|diet score
    debt = sleep debt|deficit|debt
    need = sleep need|need
    bed = went to bed|bedtime|fell asleep|dropped off|got to bed|in bed|bed at|turned in|lights out|bed
    wake = woke up|woke|wake-up|wake up|wake|got up|up at|waking
    breaks = awakenings|disturbances|disturbance|interruptions|wake-ups|disruptions
    zone = zone
    e1rm = e1rm|one-rep max|one rep max|1rm|estimated max|estimated one-rep max|estimated 1rm
    volume = volume|tonnage
    load = training load|load
    training = workout*|session*|training|trained|exercise*|moving|activity
    stress = stress
    caffeine = caffeine|coffee
    lift = bench press|bench|squat*|deadlift*|pulldown*|press|overhead press|lifted|sets
    run = run|runs|running|ran|jog|jogged|jogging
    ride = ride|rides|riding|rode|cycling|cycled|cycle|bike|biking|biked
    swim = swim|swims|swimming|swam
    walk = walk|walks|walking|walked
    hike = hike|hikes|hiking|hiked
    row = row|rows|rowing|rowed
    yoga = yoga
    strength = strength|lifting|upper and lower
    uMin = minutes|minute
    uH = hours|hour
    uSec = seconds|second|sec
    uKm = kilometres|kilometers|kilometre|kilometer|k
    uMi = miles|mile|mi
    uM = metres|meters
    uKg = kilos|kilo|kilograms
    uG = grams|gram
    uLb = pounds|pound
    uMs = milliseconds
    uBpm = beats per minute|beats a minute|beats/min|beats
    uKcal = calories|cals|kcals|cal
    uL = litres|liters|litre|liter
    uPct = percent|per cent
    uPt = points|point|pts
    uC = degrees
    uStep = steps
    uBr = br/min|breaths per minute|breaths a minute|breaths/min|/min
    uDay = days|day
    uNight = nights|night
    uWeek = weeks|week
    uMonth = months|month
    uYear = years|year
    uTimes = times|sessions|workouts|runs|rides|swims|walks|hikes|rows|meals|entries|awakenings|disturbances|interruptions|mornings|evenings|zones|readings|weigh-ins|classes
    uOclock = o'clock
    am = am|a.m.|in the morning
    pm = pm|p.m.|in the evening|at night
    uRep = reps|rep
    uSet = sets|set
    today = today|today's|this morning|this morning's|so far today|right now|currently|so far
    yesterday = yesterday|yesterday's|yesterday evening|yesterday morning
    beforeYesterday = the day before yesterday|day before yesterday
    lastNight = last night|last night's|overnight|tonight's
    tomorrow = tomorrow|tomorrow's|tonight|next week|this evening|the next morning
    d1 = monday|monday's|mondays|mon
    d2 = tuesday|tuesday's|tue|tues
    d3 = wednesday|wednesday's|wed
    d4 = thursday|thursday's|thu|thurs
    d5 = friday|friday's|fri
    d6 = saturday|saturday's|sat
    d7 = sunday|sunday's|sun
    m1 = january|jan
    m2 = february|feb
    m3 = march|mar
    m4 = april|apr
    m5 = may
    m6 = june|jun
    m7 = july|jul
    m8 = august|aug
    m9 = september|sept|sep
    m10 = october|oct
    m11 = november|nov
    m12 = december|dec
    thisWeek = this week|this week's|the week|your week|past week|last seven days|weekly
    lastWeek = last week|last week's|previous week|week before|the week before
    thisMonth = this month|month so far|over the month|the past month|your month
    since = since
    last = last|past|previous|recent|over the last|these
    ago = ago|earlier
    night = night|nights
    avg = average*|avg|mean|usual|usually|typical|typically|normal|normally|baseline|averaging|per night|a night|on balance
    perDay = a day|per day|daily|each day
    sum = total|totalled|totaled|altogether|combined|in all|together|adds up|add up|adding up|sum|over the week|across
    up = more|higher|above|up|rose|risen|climbed|jumped|gained|increase*|over|longer|better|faster|heavier|improved|improvement|ahead|extra|plus|added|step up|jump|gain|rise
    down = less|lower|below|down|fell|fallen|dropped|drop|lost|decrease*|under|shorter|short|behind|fewer|slower|lighter|missing|left|to go|away|remaining|off|shy|declined|dip|dipped|trails|minus|loss|difference|gap|apart|swing
    than = than|versus|vs|vs.|compared|against|instead
    approx = about|around|roughly|approximately|circa|some|close to|~|≈|or so|ish|approx|approx.
    under = almost|nearly|just under|just shy of|under|not quite|barely|less than|below|up to|just short of
    over = over|more than|just over|a good|well over|above|a little over|slightly over|at least|a bit over
    propose = should|try|aim|let's|suggest*|recommend*|would|could|plan|planned|go for|keep|how about|stick|cap|limit|i'd|want to|consider|start with|shoot for|maybe|perhaps|if you|for tomorrow|option|options|next|schedule|do|take|add|make|get|be in|proposal|will|you'll|can|might|ideal|enough|hold|build|warm-up|warm up|cool-down|max|until|before|by|swap|leave|then|have|starting|start|repeat|would do you|try to
    general = adults|most people|people|generally|recommended|recommendation*|guideline*|who|rule of thumb|in general|as a rule|research|studies|typical adult|healthy range|commonly|advised|advise|experts|classic rule|considered normal|counts as normal
    past = was|were|had|did|slept|ran|rode|swam|walked|came|hit|reached|woke|went|burned|ate|logged|averaged|dropped|rose|fell|got|took|covered|spent|managed|recorded|drank|lifted|moved|weighed|been|lasted|landed|stood|sat|finished|trained|made|gave|showed|stayed|climbed|completed|clocked|turned|held|brought|you've|ended|racked
    poss = your|you're|you are|you have|you've|you
    goal = goal|goals|target|aim
    to = to|and|through|→|–|-|—
    and = and|&|plus
    from = from|between
    half = half|half an hour
    but = but|while|whereas|although|though|versus|against|compared
    scale = out of|/
    forecast = projects|project|projected|expect*|forecast|predict*|likely|at this rate|at this pace|estimate*
    latest = latest|last|most recent|newest
    clock = at
    best = best|highest|longest|lowest|shortest|worst|hardest|peak|top|heaviest|record|most|least|maximum|minimum
    nightBefore = the night before|previous night|night before
    christmasEve = christmas eve
    christmas = christmas day|christmas
    gentle = easy|gentle|light
    """,
    "de": """
    effort = effort*|belastung*|tagesbelastung*|anstrengung*
    charge = erholung*|charge*|score
    sleep = schlaf|schlafs|schläfst|schlief*|geschlafen|schlafdauer*|gesamtschlaf*|schlafzeit*|schlafen|nachtschlaf*|nachtruhe
    sleepScore = schlafqualität|schlafwert*|schlafscore|rest
    deep = tiefschlaf*|tief|tiefer schlaf|tiefen schlaf
    light = leichtschlaf*|leichter schlaf|leicht
    rem = rem-schlaf*|rem-phase*|rem*
    eff = effizienz|schlafeffizienz
    hrv = herzfrequenzvariabilität|hrv*|herzratenvariabilität
    rhr = ruhepuls*|ruheherzfrequenz*|ruhefrequenz|puls in ruhe
    hr = herzfrequenz*|puls*|durchschnittspuls*|schnittpuls|trainingspuls|herzschlag|herzschläge
    hrmax = maximalpuls*|maxpuls|hfmax|maximale herzfrequenz
    spo2 = sauerstoffsättigung|blutsauerstoff|sauerstoff
    resp = atemfrequenz|atemzüge*|atmung
    skin = hauttemperatur*
    steps = schritte*
    water = wasser*|getrunken|trinkst|trinken|trinkmenge|flüssigkeit|trinkziel
    weight = gewicht*|waage|wiegst|gewogen|wogst|körpergewicht|wiegen
    protein = eiweiß*|protein*
    carbs = kohlenhydrat*|carbs
    fat = fett
    fibre = ballaststoff*
    food = gegessen|kalorien*|energiezufuhr|aufgenommen|isst|aßt|essen|mahlzeit*|frühstück|mittagessen|abendessen|snack|protokolliert|zufuhr|ernährung*
    burn = verbrannt|verbrauch*|kalorienverbrauch|umsatz|verbrennst
    basal = grundumsatz
    foodNote = ernährungsnote|essensnote|note
    debt = schlafschuld*|schlafdefizit*|defizit|schlafmangel|rückstand
    need = schlafbedarf*|bedarf*
    bed = ins bett|im bett|eingeschlafen|schlafen gegangen|hingelegt|bettzeit|zu bett|bett
    wake = aufgewacht|aufgestanden|wach|aufwachen|aufwachzeit|aufgewacht
    breaks = unterbrechung*|störung*|wachphase*|aufwachphase*
    zone = zone*
    e1rm = e1rm|geschätztes maximum|einwiederholungsmaximum|1rm|maximalkraft
    volume = volumen|gesamtvolumen|trainingsvolumen|tonnage
    load = trainingslast|trainingsbelastung|last
    training = training*|einheit*|trainiert|workout*|sporteinheit*|session*|bewegung
    stress = stress
    caffeine = koffein|kaffee
    lift = bankdrücken|kniebeuge*|kreuzheben|latzug|schulterdrücken|überkopfdrücken|gehoben|bench press|back squat|lat pulldown|deadlift|overhead press|romanian deadlift|goblet squat
    run = lauf|laufen|läufe|läufen|gelaufen|liefst|joggen|gejoggt|lauf*
    ride = rad|radfahren|radtour*|radeln|geradelt|rad gefahren|radeinheit*|fahrrad*|radfahrt*|ausfahrt*
    swim = schwimm*|geschwommen|schwamm*
    walk = spaziergang*|spazieren*|gehen|gegangen|spaziergänge*
    hike = wander*|gewandert
    row = ruder*|gerudert
    yoga = yoga*
    strength = krafttraining*|kraft|krafteinheit*|upper and lower
    uMin = minuten|minute|min
    uH = stunden|stunde|std|std.
    uSec = sekunden|sekunde|sek
    uKm = kilometer|kilometern
    uMi = meilen|meile
    uM = meter|metern
    uKg = kilo|kilogramm|kilos
    uG = gramm
    uLb = pfund
    uMs = millisekunden
    uBpm = schläge pro minute|schläge/min|schlägen pro minute|schläge|schlägen|schlag
    uKcal = kalorien|kilokalorien
    uL = liter|litern
    uMl = milliliter
    uPct = prozent
    uPt = punkte|punkten|punkt|zähler|prozentpunkte
    uC = grad
    uStep = schritte|schritten
    uBr = atemzüge pro minute|atemzüge|atemzügen|/min|atemzügen pro minute
    uDay = tage|tagen|tag|tages
    uNight = nächte|nächten|nacht
    uWeek = wochen|woche
    uMonth = monate|monaten|monat|monats
    uYear = jahre|jahren|jahr
    uTimes = mal|einheiten|läufe|läufen|workouts|mahlzeiten|einträge|unterbrechungen|störungen|abende|abenden|morgen|sessions|trainings|zonen|messungen|wiegungen|fahrten|spaziergänge|wanderungen
    uOclock = uhr
    am = uhr morgens|uhr früh
    pm = uhr abends
    uRep = wiederholungen|wdh|wdh.
    uSet = sätze|sätzen|satz
    today = heute|heutige*|heute früh|heute morgen|aktuell*|bisher|gerade|bis jetzt|bislang
    yesterday = gestern|gestrige*|gestern abend
    beforeYesterday = vorgestern
    lastNight = letzte nacht|letzter nacht|heute nacht|vergangene nacht|vergangener nacht|diese nacht|nacht auf heute|der nacht|in der nacht
    tomorrow = morgen|heute abend|nächste woche|übermorgen|morgige*
    d1 = montag*|mo|mo.
    d2 = dienstag*|di|di.
    d3 = mittwoch*|mi|mi.
    d4 = donnerstag*|do|do.
    d5 = freitag*|fr|fr.
    d6 = samstag*|sa|sa.|sonnabend
    d7 = sonntag*|so.
    m1 = januar|jan.|jänner
    m2 = februar|feb.
    m3 = märz
    m4 = april|apr.
    m5 = mai
    m6 = juni
    m7 = juli
    m8 = august|aug.
    m9 = september|sept.
    m10 = oktober|okt.
    m11 = november|nov.
    m12 = dezember|dez.
    thisWeek = diese woche|dieser woche|die woche|deine woche|der woche|letzten sieben tage|letzten sieben tagen
    lastWeek = letzte woche|letzter woche|vorwoche|vergangene woche|vergangener woche|letzten woche|in der woche davor|woche davor|woche zuvor
    thisMonth = diesen monat|diesem monat|im letzten monat|in einem monat|dein monat
    since = seit
    last = letzte*|vergangene*|jüngste*
    ago = vor
    night = nacht|nächte|nächten
    avg = schnitt|durchschnitt*|mittel|mittelwert*|üblich*|normal*|sonst|gewöhnlich*|gewohnt*|basis|basiswert|baseline|gemittelt|-schnitt|ausgangswert|grundwert|tagesschnitt|wochenschnitt|monatsschnitt|normalwert|pro nacht|im mittel|typisch*
    perDay = am tag|pro tag|täglich|tägliche*
    sum = insgesamt|zusammen|gesamt*|summe|alles in allem|in summe|addiert|macht|kommst du auf|total
    up = mehr|höher|über|gestiegen|steigerung|plus|länger|besser|oberhalb|zugelegt|gewachsen|anstieg|zugenommen|schwerer|drüber|darüber|stieg|schneller|hoch|gestiegene*|zuwachs|sprung|nach oben|erhöht
    down = weniger|niedriger|unter|gesunken|gefallen|minus|kürzer|unterhalb|abgenommen|verloren|rückgang|fehlen|fehlt|fehlten|drunter|darunter|sank|fiel|leichter|entfernt|übrig|offen|langsamer|tiefer|nach unten|runter|abstand|differenz|unterschied|noch|bis zum ziel|geringer|schlechter|zu wenig|hinter
    than = als|gegenüber|im vergleich|verglichen|statt|zu
    approx = rund|etwa|ungefähr|circa|ca.|ca|um die|zirka|~|≈|gegen|ungefähre|grob
    under = knapp|fast|beinahe|nicht ganz|kaum|weniger als|unter|bis zu
    over = gut|über|mehr als|etwas über|etwas mehr als|mindestens|reichlich|gute|guten
    propose = sollte*|solltest|versuch*|vorschlag*|vorschlagen|schlage|empfehl*|würde*|könnte*|plan|plane|geplant|nimm|halte|ziele|peil*|lass|am besten|vielleicht|wenn du|mach|geh|leg|starte|bleib*|reicht|reichen|genug|genügen|lieber|kannst|kann|wäre*|wären|darf*|soll|will|wirst|wird|optional|maximal|bis|vor|einlaufen|auslaufen|aufwärmen|danach|dann|einplanen|plan|tipp|probier*|gönn*|trink|iss|spätestens|höchstens|spricht|fang|wiederhol*|täte|tut dir gut|guttun|abende mit
    general = erwachsene*|die meisten|allgemein*|in der regel|faustregel|empfohlen*|richtwert*|leitlinie*|who|meist|studien|gesunde*|normalerweise brauchen|menschen|empfiehlt|empfehlen|klassische regel|gilt als normal|gelten als normal
    past = war*|hattest|hatte|hast|gab|lag*|kam*|bist|gelaufen|geschlafen|erreicht*|verbrannt|gegessen|gewesen|wurde*|ging*|schaffte*|geschafft|gemacht|getrunken|protokolliert|gelandet|hattet|dauerte|brachte|gebracht|warst|standen|stand|zeigte|gemessen|absolviert|erreichtest|sind es
    poss = dein|deine|deiner|deinem|deinen|deines|du|dir|dich
    goal = ziel|ziels|zielgewicht|zielwert|tagesziel|trinkziel|wunschgewicht
    to = bis|und|auf|→|–|-|—
    and = und|sowie|&
    from = von|zwischen
    half = halbe|halben|halb|halbe stunde
    but = aber|während|dagegen|allerdings|jedoch|obwohl|gegenüber|statt
    scale = von|/
    forecast = voraussichtlich|prognose*|erwart*|bei diesem tempo|hochgerechnet|wahrscheinlich|schätz*|geschätzt*|projektion
    latest = letzte*|jüngste*|neueste*|aktuell*
    clock = um|gegen|ab
    best = am höchsten|höchste*|längste*|kürzeste*|niedrigste*|beste*|schlechteste*|härteste*|spitze|spitzenwert|rekord|am meisten|am wenigsten|maximum|minimum|schwerste*|tiefste*|höchstwert|bestwert
    nightBefore = nacht davor|nacht zuvor|vornacht|vorherigen nacht|vorherige nacht|in der nacht davor|in der nacht zuvor|die nacht davor
    christmasEve = heiligabend*|heiligen abend
    christmas = weihnachten|erster weihnachtstag|ersten weihnachtstag|1. weihnachtstag
    gentle = locker*|ruhig*|leicht*
    """,
    "es": """
    effort = esfuerzo|carga del día
    charge = recuperación|puntuación
    sleep = sueño|dormiste|dormido|duermes|dormir|horas de sueño|durmiendo
    sleepScore = calidad del sueño|calidad de sueño|puntuación de sueño|rest
    deep = sueño profundo|profundo|profunda
    light = sueño ligero|ligero
    rem = sueño rem|fase rem
    eff = eficiencia|eficiencia del sueño
    hrv = vfc|variabilidad|variabilidad de la frecuencia cardiaca|variabilidad de la frecuencia cardíaca|variabilidad cardiaca|variabilidad cardíaca
    rhr = frecuencia cardiaca en reposo|frecuencia cardíaca en reposo|pulso en reposo|fc en reposo|en reposo|reposo|pulsaciones en reposo|frecuencia en reposo
    hr = frecuencia cardiaca|frecuencia cardíaca|frecuencia media|pulso|pulsaciones|fc media|fc|pulso medio
    hrmax = frecuencia máxima|fc máxima|frecuencia cardíaca máxima|frecuencia cardiaca máxima
    spo2 = oxígeno|saturación
    resp = frecuencia respiratoria|respiración|respiraciones
    skin = temperatura de la piel|temperatura cutánea|temperatura
    steps = pasos
    water = agua|bebiste|bebido|bebes|hidratación|líquido*|beber
    weight = peso|báscula|pesas|pesaste|pesabas|pesaje*
    protein = proteína*
    carbs = hidratos*|carbohidratos*
    fat = grasa*
    fibre = fibra
    food = calorías|comiste|comido|comes|comida*|ingesta|registraste|desayuno|almuerzo|cena|cenaste|alimentación|comer
    burn = quemaste|quemado|gasto|gastaste|quemas|consumo|quemadas|quemando
    basal = basal|metabolismo basal
    foodNote = nota de alimentación|nota de comida|nota
    debt = deuda de sueño|déficit*|deuda
    need = necesidad de sueño|necesidad|necesitas
    bed = te acostaste|acostaste|acostarte|a la cama|en la cama|te dormiste|cama|acostándote
    wake = te despertaste|despertaste|te levantaste|levantaste|despertar|despertarte
    breaks = interrupciones|interrupción|despertares|desvelos
    zone = zona*
    e1rm = e1rm|1rm|máximo estimado|repetición máxima
    volume = volumen|tonelaje
    load = carga de entrenamiento|carga
    training = entreno*|entrenamiento*|entrenaste|sesión|sesiones|entrenado|ejercicio|actividad
    stress = estrés
    caffeine = cafeína|café
    lift = press de banca|sentadilla*|peso muerto|jalón*|press militar|levantaste|bench press|back squat|lat pulldown|deadlift|overhead press|romanian deadlift|goblet squat
    run = carrera*|corriste|correr|corrido|corres|trote|trotar|corriendo
    ride = bici|bicicleta|ciclismo|pedaleaste|pedalear|salida en bici|pedaleando
    swim = nadaste|natación|nadar|nado|nadado|nadando
    walk = caminata*|caminaste|caminar|paseo*|caminando
    hike = senderismo|ruta*|excursión|excursiones
    row = remo|remaste|remar|remando
    yoga = yoga
    strength = fuerza|pesas
    uMin = minutos|minuto
    uH = horas|hora
    uSec = segundos|segundo|s
    uKm = kilómetros|kilómetro
    uMi = millas|milla
    uM = metros
    uKg = kilos|kilo|kilogramos
    uG = gramos|gramo
    uLb = libras
    uMs = milisegundos
    uBpm = ppm|lpm|latidos por minuto|pulsaciones por minuto|pulsaciones|latidos
    uKcal = calorías|kilocalorías
    uL = litros|litro
    uMl = mililitros
    uPct = por ciento
    uPt = puntos|punto
    uC = grados
    uStep = pasos
    uBr = respiraciones por minuto|respiraciones|rpm|/min
    uDay = días|día
    uNight = noches|noche
    uWeek = semanas|semana
    uMonth = meses|mes
    uYear = años|año
    uTimes = veces|vez|sesiones|entrenamientos|entrenos|carreras|salidas|comidas|registros|interrupciones|despertares|mañanas|zonas|mediciones|pesajes|caminatas|rutas|tardes
    uOclock = en punto
    am = de la mañana|a. m.|a.m.|de la madrugada
    pm = de la noche|de la tarde|p. m.|p.m.
    uRep = repeticiones|reps
    uSet = series|serie
    today = hoy|esta mañana|ahora mismo|actual*|hasta ahora
    yesterday = ayer
    beforeYesterday = anteayer|antes de ayer
    lastNight = anoche|esta noche|la noche pasada|última noche|la pasada noche
    tomorrow = mañana|próxima semana|semana que viene|pasado mañana
    d1 = lunes|lun
    d2 = martes|mar
    d3 = miércoles|mié
    d4 = jueves|jue
    d5 = viernes|vie
    d6 = sábado*|sáb
    d7 = domingo*|dom
    m1 = enero
    m2 = febrero
    m3 = marzo
    m4 = abril
    m5 = mayo
    m6 = junio
    m7 = julio
    m8 = agosto
    m9 = septiembre
    m10 = octubre
    m11 = noviembre
    m12 = diciembre
    thisWeek = esta semana|la semana|tu semana|últimos siete días
    lastWeek = semana pasada|la semana pasada|semana anterior|la semana anterior
    thisMonth = este mes|en un mes|último mes
    since = desde
    last = último*|última*|pasado|pasados
    ago = hace
    night = noche|noches
    avg = media*|promedio*|habitual*|normal*|suele*|sueles|de costumbre|referencia|línea base|por noche|línea de base|de siempre|medio|base
    perDay = al día|por día|diario*|diaria*|cada día
    sum = en total|total*|suman|sumaste|juntos|juntas|suma|sumas|sumando|acumula*|acumulaste
    up = más|por encima|subió|subido|aumento*|aumentó|mayor|superior|subida|mejor|ganado|mejora|sube|arriba|subiste|sumado
    down = menos|por debajo|bajó|bajado|descenso|menor|inferior|bajada|perdido|perdiste|faltan|falta|te quedan|quedan|queda|caída|cayó|diferencia|restan|baja|bajo|abajo|corto|bajaste|descendido
    than = que|frente a|comparado|respecto|contra|en comparación
    approx = unos|unas|aproximadamente|alrededor de|cerca de|más o menos|en torno a|aprox.|aprox|~|≈|sobre|aproximada*|hacia
    under = casi|algo menos de|poco menos de|apenas|menos de|hasta
    over = más de|algo más de|poco más de|al menos|largos|largas|por encima de
    propose = deberías|intenta*|propongo|propuesta|sugiero|recomiendo|haría|podrías|plan|planea|prueba|apunta|vamos|quizá*|tal vez|si quieres|mejor|haz|procura|mantén*|objetivo de hoy|te vendría|puedes|podemos|suficiente|basta*|acuéstate|toma|añade|empieza|sería|serían|será|conviene|ideal|máximo|opción|luego|después|antes de|bebe|come|deja|sal|calentamiento|hasta|reserva|sin pasar|limita|repite|ve|date|empezar|repite*|repítela|repítelo|vendría|vendrían|trata de|intentar
    general = adultos|la mayoría|en general|recomienda*|recomendado*|recomendación|regla general|oms|estudios|suelen|personas|la gente|aconseja*|se aconseja|regla clásica|se considera normal|se considera
    past = fue|fueron|estuvo|estuviste|tuviste|hiciste|dormiste|corriste|llegaste|llegó|registraste|quedaste|quedó|era|eran|estaba|estabas|marcó|completaste|marcaste|quemaste|has|ha|bebiste|comiste|nadaste|duró|cubriste|promediaste|subiste|sumaste|alcanzaste|alcanzó|hubo|tenías|recorriste|cayó|subió|bajó|llevas|empezó|acabaste|terminaste|diste|hizo|pesaste|remaste|caminaste|levantaste|moviste
    poss = tu|tus|te|tienes|estás|llevas|has|vas|contigo
    goal = objetivo|objetivos|meta
    to = a|y|hasta|→|–|-|—
    and = y|e|&
    from = de|entre|desde
    half = media hora|medio|media
    but = pero|mientras|aunque|frente a|en cambio
    scale = sobre|de|/
    forecast = previsión|pronóstico|se proyecta|proyección|previsto|estimad*|estima*|a este ritmo|probablemente|apunta a
    latest = último|última|más reciente
    clock = a las|a la|sobre las|hacia las
    best = más alto|más alta|más larga|más largo|más duro|mejor|peor|máximo|mínimo|más baja|más bajo|más corta|récord|pico|más exigente|más
    nightBefore = noche anterior|noche previa|la noche anterior
    christmasEve = nochebuena
    christmas = navidad|día de navidad
    gentle = suave*|tranquilo*
    """,
    "fr": """
    effort = effort*|charge du jour
    charge = récupération|charge|score
    sleep = sommeil|dormi|dors|dormir|nuit de sommeil
    sleepScore = qualité du sommeil|qualité de sommeil|score de sommeil|rest
    deep = sommeil profond|profond
    light = sommeil léger|léger
    rem = sommeil paradoxal|paradoxal|sommeil rem
    eff = efficacité|efficacité du sommeil
    hrv = vfc|variabilité|variabilité cardiaque|variabilité de la fréquence cardiaque
    rhr = fréquence cardiaque au repos|pouls au repos|fc au repos|au repos|fc de repos|pouls de repos|fréquence au repos|cœur au repos
    hr = fréquence cardiaque|fréquence moyenne|pouls|fc moyenne|fc|fréquence cardiaque moyenne|cardio moyen
    hrmax = fréquence cardiaque maximale|fc max|fréquence maximale
    spo2 = oxygène|saturation
    resp = fréquence respiratoire|respiration|respirations
    skin = température cutanée|température de la peau|température
    steps = pas
    water = eau|d'eau|bu|bois|hydratation|boire|buvais
    weight = poids|balance|pèses|pesais|pesé*|pesée*
    protein = protéine*|de protéines
    carbs = glucides
    fat = lipides|graisses
    fibre = fibres
    food = calories|mangé|manges|apport*|repas|petit-déjeuner|déjeuner|dîner|noté|enregistré|alimentation|manger
    burn = brûlé*|dépensé*|dépense*|brûles
    basal = métabolisme de base|basal
    foodNote = note alimentaire|note nutrition*|note
    debt = dette de sommeil|dette|déficit
    need = besoin de sommeil|besoin
    bed = couché*|coucher|au lit|endormi*|te coucher|lit
    wake = réveillé*|réveil|levé*|lever|debout
    breaks = interruptions|interruption|réveils nocturnes|réveils|perturbations|éveils
    zone = zone*
    e1rm = e1rm|1rm|maximum estimé|max estimé
    volume = volume|tonnage
    load = charge d'entraînement
    training = entraînement*|entraîné*|séance*|activité*|sport
    stress = stress
    caffeine = caféine|café
    lift = développé couché|squat*|soulevé de terre*|tirage*|développé militaire|soulevé|bench press|back squat|lat pulldown|deadlift|overhead press|romanian deadlift|goblet squat
    run = course*|couru|courir|cours|footing*|courant|jogging
    ride = vélo|cyclisme|roulé|pédalé|sortie vélo|rouler
    swim = nagé|natation|nager|nage
    walk = marche*|marché|marcher|promenade*|balade*
    hike = randonnée*|rando*
    row = aviron|ramé|rameur|ramer
    yoga = yoga
    strength = musculation|muscu|renforcement|force
    uMin = minutes|minute|mn
    uH = heures|heure
    uSec = secondes|seconde|s
    uKm = kilomètres|kilomètre
    uMi = miles|mile|mi
    uM = mètres
    uKg = kilos|kilo|kilogrammes
    uG = grammes|gramme
    uLb = livres
    uMs = millisecondes
    uBpm = battements par minute|battements/min|battements|battement|pulsations
    uKcal = calories|kilocalories
    uL = litres|litre
    uMl = millilitres
    uPct = pour cent|pourcent
    uPt = points|point|pts
    uC = degrés
    uStep = pas
    uBr = respirations par minute|respirations|/min|cycles par minute
    uDay = jours|jour
    uNight = nuits|nuit
    uWeek = semaines|semaine
    uMonth = mois
    uYear = ans|an|années|année
    uTimes = fois|séances|sorties|courses|repas|entrées|interruptions|réveils|matins|soirs|zones|mesures|pesées|entraînements|randonnées|marches|activités
    uOclock = heures pile
    am = du matin
    pm = du soir|de l'après-midi
    uRep = répétitions|reps|répétition
    uSet = séries|série
    today = aujourd'hui|ce matin|en ce moment|actuel*|jusqu'ici|pour l'instant
    yesterday = hier|d'hier|hier soir
    beforeYesterday = avant-hier
    lastNight = cette nuit|la nuit dernière|nuit dernière|dernière nuit|nuit passée
    tomorrow = demain|ce soir|semaine prochaine|après-demain
    d1 = lundi*|lun.|lun
    d2 = mardi*|mar.|mar
    d3 = mercredi*|mer.|mer
    d4 = jeudi*|jeu.|jeu
    d5 = vendredi*|ven.|ven
    d6 = samedi*|sam.|sam
    d7 = dimanche*|dim.|dim
    m1 = janvier
    m2 = février
    m3 = mars
    m4 = avril
    m5 = mai
    m6 = juin
    m7 = juillet
    m8 = août
    m9 = septembre
    m10 = octobre
    m11 = novembre
    m12 = décembre
    thisWeek = cette semaine|la semaine|ta semaine|sept derniers jours
    lastWeek = semaine dernière|la semaine dernière|semaine passée|semaine précédente|la semaine précédente|semaine d'avant|la semaine d'avant
    thisMonth = ce mois|ce mois-ci|en un mois|dernier mois
    since = depuis
    last = dernier*|dernière*|derniers|dernières|passé*
    ago = il y a
    night = nuit|nuits
    avg = moyenne*|moyen|moyens|habituel*|habitude|d'habitude|d'ordinaire|normal*|référence|en général|par nuit|base|médiane|habituellement
    perDay = par jour|quotidien*|au quotidien|chaque jour
    sum = au total|en tout|total*|ensemble|cumul*|somme|cela fait|ça fait|additionn*
    up = plus|au-dessus|de plus|augmenté|hausse|supérieur*|monté*|gagné*|mieux|progressé|progression|au dessus|élevé*|grimpé|monte|bond|davantage|gain
    down = moins|en dessous|de moins|baissé|baisse|inférieur*|descendu*|perdu*|manque*|reste*|chute|chuté|écart|différence|court*|sous|recul|tombé*|diminué|il te reste|trop peu
    than = que|par rapport|contre|comparé|face à|au lieu
    approx = environ|à peu près|autour de|vers|près de|~|≈|une petite|quelque|grosso modo|approximativement
    under = presque|un peu moins de|à peine|moins de|près de|jusqu'à|pas tout à fait
    over = plus de|un peu plus de|au moins|un bon|une bonne|bien|un peu au-dessus de|passé
    propose = devrais|essaie*|propose*|suggère|recommande|pourrais|prévois|plan|vise*|garde*|allons|peut-être|si tu|mieux vaut|fais|tiens|objectif du jour|ferais|peux|suffit|suffisent|suffisant*|couche-toi|prends|ajoute|commence|serait|sera|idéal*|maximum|option|puis|ensuite|avant|bois|mange|pars|échauffement|jusqu'à|limite|reste|évite|conseille|conseil|va|vas-y|opte|mets|refais|répète|te ferait du bien|essayer|programme|partirais
    general = adultes|la plupart|en général|recommandé*|recommandation*|règle générale|oms|études|gens|personnes|conseille*|conseillé*|règle classique|considéré comme normal
    past = était|étaient|étais|avais|avait|as|a|es|est|dormi|couru|atteint|fait|enregistré|été|allé|brûlé|noté|duré|monté|descendu|tombé|parcouru|nagé|passé|terminé|affiché|roulé|bu|mangé|pesais|accompli|marché|ramé|soulevé|fallu|bouclé|tenu
    poss = ta|ton|tes|tu|t'|toi
    goal = objectif|objectifs|but|cible
    to = à|et|→|–|-|—
    and = et|&
    from = de|entre
    half = demi-heure|demie|demi
    but = mais|tandis|alors que|contre|malgré|en revanche|face à
    scale = sur|/
    forecast = prévision|projet*|prévu*|estim*|à ce rythme|probablement|attendu
    latest = dernier|dernière|plus récent*
    clock = à|vers|dès
    best = plus haut|plus haute|plus longue|plus long|plus élevé*|record|meilleur*|pire|maximum|minimum|plus bas|plus basse|plus courte|plus dur*|pic|le plus|plus intense|plus
    nightBefore = nuit précédente|nuit d'avant|veille|la nuit précédente|la nuit d'avant|la veille
    christmasEve = réveillon|veille de noël|réveillon de noël
    christmas = noël|jour de noël
    gentle = tranquille*|facile*|doux|douce
    """,
    "it": """
    effort = sforzo|carico del giorno|carico giornaliero
    charge = recupero|punteggio
    sleep = sonno|dormito|dormi|dormire|dormivi
    sleepScore = qualità del sonno|punteggio del sonno|rest
    deep = sonno profondo|profondo|profonda
    light = sonno leggero|leggero
    rem = sonno rem|fase rem
    eff = efficienza|efficienza del sonno
    hrv = variabilità|variabilità cardiaca|variabilità della frequenza cardiaca|vfc
    rhr = frequenza cardiaca a riposo|frequenza a riposo|battito a riposo|fc a riposo|battiti a riposo|a riposo|polso a riposo|cuore a riposo
    hr = frequenza cardiaca|frequenza media|battito medio|fc media|fc|battito|frequenza|polso|cardio medio
    hrmax = frequenza massima|fc massima|frequenza cardiaca massima
    spo2 = ossigeno|saturazione
    resp = frequenza respiratoria|respiro|respirazione|respiri
    skin = temperatura cutanea|temperatura della pelle|temperatura
    steps = passi
    water = acqua|bevuto|bevi|idratazione|bere|liquidi|d'acqua
    weight = peso|bilancia|pesi|pesavi|pesata|pesate|pesato
    protein = proteine|proteina|proteico
    carbs = carboidrati
    fat = grassi
    fibre = fibre|fibra
    food = calorie|mangiato|mangi|apporto|pasti|pasto|colazione|pranzo|cena|registrato|alimentazione|mangiare|introito
    burn = bruciato|bruciate|consumo|consumato|dispendio|bruci|spesa|bruciando
    basal = basale|metabolismo basale
    foodNote = voto alimentare|nota alimentare|voto|punteggio alimentare
    debt = debito di sonno|deficit|debito
    need = fabbisogno di sonno|fabbisogno|bisogno
    bed = a letto|andato a letto|andata a letto|addormentato|addormentata|coricato|letto
    wake = svegliato|svegliata|sveglia|risveglio|alzato|alzata|in piedi
    breaks = interruzioni|interruzione|risvegli|disturbi
    zone = zona*
    e1rm = e1rm|1rm|massimale*|massimale stimato
    volume = volume|tonnellaggio
    load = carico di allenamento|carico
    training = allenament*|allenato|allenata|sessione|sessioni|sedute|seduta|attività|esercizio|uscita|uscite
    stress = stress
    caffeine = caffeina|caffè
    lift = panca|squat*|stacco|stacchi|lat machine|spinte|sollevato|bench press|back squat|lat pulldown|deadlift|overhead press|romanian deadlift|goblet squat|panca piana
    run = corsa|corse|corso|correre|corri|corsetta
    ride = bici|bicicletta|ciclismo|pedalato|pedalata|pedalate|in sella|pedalare
    swim = nuotato|nuoto|nuotare|nuotata|nuotate
    walk = camminata|camminate|camminato|camminare|passeggiata|passeggiate
    hike = escursione|escursioni|escursionismo|trekking
    row = canottaggio|remato|vogatore|remoergometro|remare|vogata|vogato
    yoga = yoga
    strength = forza|pesi in palestra
    uMin = minuti|minuto|minutini
    uH = ore|ora
    uSec = secondi|secondo|s
    uKm = chilometri|chilometro
    uMi = miglia|miglio
    uM = metri
    uKg = chili|chilo|chilogrammi
    uG = grammi|grammo
    uLb = libbre
    uMs = millisecondi
    uBpm = battiti al minuto|battiti/min|battiti|battito
    uKcal = calorie|chilocalorie
    uL = litri|litro
    uMl = millilitri
    uPct = per cento|percento
    uPt = punti|punto
    uC = gradi
    uStep = passi
    uBr = respiri al minuto|respiri|/min|atti al minuto|atti/min
    uDay = giorni|giorno|giornate
    uNight = notti|notte
    uWeek = settimane|settimana
    uMonth = mesi|mese
    uYear = anni|anno
    uTimes = volte|sessioni|allenamenti|uscite|corse|pasti|voci|interruzioni|risvegli|mattine|zone|misurazioni|pesate|sedute|escursioni|nuotate|camminate|sere
    uOclock = in punto
    am = del mattino|di mattina|di notte
    pm = di sera|della sera|del pomeriggio
    uRep = ripetizioni|reps
    uSet = serie
    today = oggi|stamattina|questa mattina|stamani|attuale|attualmente|finora|adesso|fin qui|per ora
    yesterday = ieri|ieri sera
    beforeYesterday = l'altro ieri|altro ieri|avantieri
    lastNight = stanotte|questa notte|la scorsa notte|scorsa notte|ultima notte|notte scorsa
    tomorrow = domani|stasera|settimana prossima|prossima settimana|dopodomani
    d1 = lunedì|lun
    d2 = martedì|mar
    d3 = mercoledì|mer
    d4 = giovedì|gio
    d5 = venerdì|ven
    d6 = sabato|sab
    d7 = domenica|dom
    m1 = gennaio
    m2 = febbraio
    m3 = marzo
    m4 = aprile
    m5 = maggio
    m6 = giugno
    m7 = luglio
    m8 = agosto
    m9 = settembre
    m10 = ottobre
    m11 = novembre
    m12 = dicembre
    thisWeek = questa settimana|la settimana|tua settimana|ultimi sette giorni|settimana in corso|in settimana
    lastWeek = scorsa settimana|settimana scorsa|settimana precedente|settimana prima|la settimana precedente|la settimana prima
    thisMonth = questo mese|in un mese|ultimo mese
    since = da|dal|dalla|dallo
    last = ultimi|ultime|ultimo|ultima|scorsi|scorse|scorso|scorsa
    ago = fa
    night = notte|notti
    avg = media*|medio|medi|medie|abitual*|solito|di solito|normal*|consueto|consueta|riferimento|base|in genere|mediamente|a notte|per notte
    perDay = al giorno|giornalier*|quotidian*|ogni giorno
    sum = in totale|in tutto|total*|insieme|somma|complessiv*|sommando|fanno|messo insieme|accumulato
    up = più|in più|sopra|al di sopra|aumentat*|aumento|salit*|superiore|maggiore|meglio|guadagnat*|cresciut*|crescita|sale|rialzo|oltre
    down = meno|in meno|sotto|al di sotto|diminuit*|calo|calat*|sces*|inferiore|minore|perso|persi|mancano|manca|restano|resta|differenza|scarto|distanza|perdita|ridott*|in difetto|corta|scende|bassa|basso
    than = di|rispetto|contro|che|del|della|dei|al posto
    approx = circa|intorno|quasi|più o meno|attorno|~|≈|all'incirca|pressappoco|verso|grosso modo|sui|sulle|sugli
    under = quasi|poco meno di|appena|meno di|fino a|scarse|scarsi|a malapena
    over = oltre|più di|poco più di|almeno|abbondanti|abbondante|un po' più di|buone|buoni
    propose = dovresti|prova*|propongo|proposta|suggerisco|consiglio|potresti|piano|punta*|mantieni|tieni|terrei|farei|magari|se vuoi|meglio|fai|andiamo|puoi|possiamo|basta*|sufficient*|obiettivo di oggi|vai|prendi|aggiungi|inizia|sarebbe|sarà|ideal*|massimo|opzione|poi|entro|prima delle|prima di|bevi|mangia|riscaldamento|fino a|limita|resta|evita|lascia|cerca|concediti|saresti|andrei|metti|riposa|comincia*|parti|ripeti*|ti farebbe|farebbe|cerca di|provare|portare|arrivare a|può|andare bene
    general = adulti|la maggior parte|in generale|raccomandat*|raccomandazion*|regola generale|oms|studi|persone|consigliano|si consiglia|regola classica|si considera normale|è considerato
    past = era|erano|eri|avevi|aveva|hai|ha|è stat*|è stato|sei|dormito|corso|raggiunto|fatto|registrato|è andata|bruciato|durat*|arrivato|arrivata|toccato|stato|stata|stati|state|segnava|segnato|bevuto|mangiato|nuotato|percorso|chiuso|camminato|messo|totalizzato|remato|sollevato|pedalato
    poss = tuo|tua|tuoi|tue|ti|hai|sei|tu
    goal = obiettivo|obiettivi|traguardo|target
    to = a|e|→|–|-|—
    and = e|ed|&
    from = da|tra|fra|dai|dal|dalle
    half = mezz'ora|mezza|mezzo
    but = ma|mentre|contro|invece|però|anche se
    scale = su|/
    forecast = previsione|previst*|proiezion*|stimat*|stima*|a questo ritmo|probabilmente
    latest = ultimo|ultima|più recente
    clock = alle|verso le|all'
    best = più alto|più alta|più lunga|più lungo|record|miglior*|peggior*|massimo|minimo|più basso|più bassa|più corta|più corto|più dur*|picco|di più|più intens*|più
    nightBefore = notte precedente|notte prima|sera prima|la notte precedente|la notte prima|della notte precedente
    christmasEve = vigilia|vigilia di natale
    christmas = natale|giorno di natale
    gentle = facil*|tranquill*
    """,
    "pt": """
    effort = esforço|carga do dia
    charge = recuperação|pontuação
    sleep = sono|dormiste|dormido|dormes|dormir|dormias
    sleepScore = qualidade do sono|pontuação do sono|rest
    deep = sono profundo|profundo
    light = sono leve|sono ligeiro
    rem = sono rem|fase rem
    eff = eficiência|eficiência do sono
    hrv = vfc|variabilidade|variabilidade cardíaca|variabilidade da frequência cardíaca
    rhr = frequência cardíaca em repouso|pulso em repouso|fc em repouso|em repouso|frequência em repouso|pulsação em repouso|repouso
    hr = frequência cardíaca|frequência média|pulsação*|pulso|fc média|fc|frequência cardíaca média|batimento médio
    hrmax = frequência máxima|fc máxima|frequência cardíaca máxima
    spo2 = oxigénio|saturação
    resp = frequência respiratória|respiração|respirações
    skin = temperatura da pele|temperatura cutânea|temperatura
    steps = passos
    water = água|bebeste|bebido|bebes|hidratação|beber|líquidos
    weight = peso|balança|pesas|pesavas|pesaste|pesagem|pesagens
    protein = proteína*
    carbs = hidratos*|hidratos de carbono
    fat = gordura*
    fibre = fibra*
    food = calorias|comeste|comido|comes|ingestão|refeição|refeições|registaste|pequeno-almoço|almoço|jantar|alimentação|comer|lanche
    burn = queimaste|queimado|gasto|gastaste|queimas|consumo|dispêndio|queimadas
    basal = basal|metabolismo basal
    foodNote = nota alimentar|nota de alimentação|nota
    debt = dívida de sono|défice|dívida
    need = necessidade de sono|necessidade
    bed = deitaste-te|deitaste|deitar|para a cama|na cama|adormeceste|cama|deitares|foste dormir
    wake = acordaste|levantaste|acordar|despertar|levantaste-te|acordares
    breaks = interrupções|interrupção|despertares|perturbações
    zone = zona*
    e1rm = e1rm|1rm|máximo estimado
    volume = volume|tonelagem
    load = carga de treino|carga
    training = treino*|treinaste|sessão|sessões|exercício|atividade*|treinado
    stress = stress|stresse
    caffeine = cafeína|café
    lift = supino|agachamento*|peso morto|puxada*|levantaste|press militar|bench press|back squat|lat pulldown|deadlift|overhead press|romanian deadlift|goblet squat|levantamento
    run = corrida*|correste|correr|corrido|corres
    ride = bicicleta|ciclismo|pedalaste|bike|pedalar|volta de bicicleta
    swim = nadaste|natação|nadar|nadado
    walk = caminhada*|caminhaste|caminhar|passeio*|andar a pé
    hike = trilho*|caminhada na montanha|percurso pedestre
    row = remo|remaste|remar
    yoga = ioga|yoga
    strength = força|musculação
    uMin = minutos|minuto
    uH = horas|hora
    uSec = segundos|segundo|s
    uKm = quilómetros|quilómetro
    uMi = milhas|milha
    uM = metros
    uKg = quilos|quilo|quilogramas
    uG = gramas|grama
    uLb = libras
    uMs = milissegundos
    uBpm = batimentos por minuto|pulsações por minuto|batimentos/min|batimentos|pulsações|batimento
    uKcal = calorias|quilocalorias
    uL = litros|litro
    uMl = mililitros
    uPct = por cento
    uPt = pontos|ponto
    uC = graus
    uStep = passos
    uBr = respirações por minuto|respirações|/min|rpm|ciclos por minuto
    uDay = dias|dia
    uNight = noites|noite
    uWeek = semanas|semana
    uMonth = meses|mês
    uYear = anos|ano
    uTimes = vezes|sessões|treinos|corridas|refeições|registos|interrupções|despertares|manhãs|zonas|medições|pesagens|caminhadas|voltas|passeios|tardes
    uOclock = em ponto
    am = da manhã|da madrugada
    pm = da noite|da tarde
    uRep = repetições|reps
    uSet = séries|série
    today = hoje|esta manhã|neste momento|atual*|agora|até agora
    yesterday = ontem
    beforeYesterday = anteontem
    lastNight = esta noite|a noite passada|noite passada|última noite|de ontem para hoje
    tomorrow = amanhã|próxima semana|logo à noite|depois de amanhã
    d1 = segunda-feira|segunda|seg.|seg
    d2 = terça-feira|terça|ter.|ter
    d3 = quarta-feira|quarta|qua.|qua
    d4 = quinta-feira|quinta|qui.|qui
    d5 = sexta-feira|sexta|sex.|sex
    d6 = sábado*|sáb.|sáb
    d7 = domingo*|dom.|dom
    m1 = janeiro
    m2 = fevereiro
    m3 = março
    m4 = abril
    m5 = maio
    m6 = junho
    m7 = julho
    m8 = agosto
    m9 = setembro
    m10 = outubro
    m11 = novembro
    m12 = dezembro
    thisWeek = esta semana|a semana|tua semana|últimos sete dias|da semana
    lastWeek = semana passada|semana anterior|na semana anterior
    thisMonth = este mês|num mês|último mês
    since = desde
    last = últimos|últimas|último|última|passado|passada|passados|passadas
    ago = há|atrás
    night = noite|noites
    avg = média*|médio|médios|habitual*|normal*|costume|costumas|referência|base|por noite|habitualmente|em regra
    perDay = por dia|ao dia|diári*|cada dia
    sum = no total|ao todo|total*|juntos|juntas|soma*|somando|em conjunto|acumul*|somaste
    up = mais|acima|subiu|subido|aumento*|aumentou|superior|maior|melhor|ganho*|ganhaste|subida|sobe|melhoria|subiste
    down = menos|abaixo|desceu|descido|descida|inferior|menor|perdeste|perdido|falta|faltam|queda|caiu|diferença|restam|baixou|baixado|curto|curta|sobram|baixo|desceste
    than = do que|que|face|comparado|comparação|contra|em vez|relativamente
    approx = cerca de|aproximadamente|à volta de|mais ou menos|por volta|uns|umas|perto de|~|≈|aprox.|em torno|sensivelmente|pelas
    under = quase|pouco menos de|menos de|até|mal|um pouco menos de
    over = mais de|pouco mais de|pelo menos|bem mais de|um pouco mais de|acima de
    propose = deves|devias|deverias|tenta*|sugiro|sugestão|proponho|proposta|recomendo|poderias|podias|podes|plano|aponta|mantém|faria|talvez|se quiseres|melhor|faz|vamos|objetivo de hoje|chega*|basta*|suficiente*|vai|toma|acrescenta|começa|seria|será|ideal*|máximo|opção|depois|antes das|antes de|bebe|come|deita-te|aquecimento|até|limita|fica|evita|experimenta|procura|aconselho|convém|reserva|repete*|far-te-ia|fazia-te bem|tenta|propuseres|apontava
    general = adultos|a maioria|em geral|recomendado*|recomendação|recomendações|regra geral|oms|estudos|pessoas|aconselha-se|recomenda-se|regra clássica|considera-se normal|é considerado
    past = foi|foram|foste|estava|estavas|estavam|tinhas|tinha|fizeste|dormiste|correste|chegaste|chegou|registaste|ficaste|ficou|era|eram|marcou|queimaste|tiveste|teve|bebeste|comeste|nadaste|durou|estiveste|esteve|subiu|desceu|caiu|percorreste|completaste|andaste|somaste|atingiste|atingiu|começou|acabaste|terminaste|pesavas|caminhaste|remaste|levantaste|houve|passaste|gastaste|consumiste|deu
    poss = teu|tua|teus|tuas|te|tens|estás|vais|tu
    goal = objetivo|objetivos|meta
    to = a|e|até|→|–|-|—
    and = e|&
    from = de|entre|desde|dos|das
    half = meia hora|meia|meio
    but = mas|enquanto|contra|embora|porém|ao passo
    scale = em|/
    forecast = previsão|previsto|prevista|projeção|estimad*|estima*|a este ritmo|provavelmente|aponta para
    latest = último|última|mais recente
    clock = às|à|pelas
    best = mais alto|mais alta|mais longa|mais longo|recorde|melhor|pior|máximo|mínimo|mais baixo|mais baixa|mais curta|mais curto|mais dur*|pico|mais intens*|mais
    nightBefore = noite anterior|véspera|na noite anterior|a noite anterior
    christmasEve = véspera de natal|consoada
    christmas = natal|dia de natal
    gentle = leve|fácil|fáceis|tranquil*
    """,
    "pl": """
    effort = wysił*|obciążeni* dnia|obciążenie dnia
    charge = regeneracj*
    sleep = sen|snu|śnie|snem|spałeś|spałaś|spałe*|śpisz|spać|przespa*|spania
    sleepScore = jakość snu|jakości snu|rest
    deep = sen głęboki|snu głębokiego|głębok*|głębokiego snu
    light = sen lekki|snu lekkiego|lekkiego snu|płytki*
    rem = snu rem|sen rem|fazy rem|fazie rem
    eff = wydajnoś*|efektywnoś*
    hrv = zmiennoś* rytmu|zmienność rytmu serca|zmienność tętna|zmienności
    rhr = tętno spoczynkowe|tętna spoczynkowego|tętnem spoczynkowym|spoczynkow*|tętno w spoczynku|puls spoczynkowy
    hr = tętn*|puls*|średnie tętno|średnim tętnie
    hrmax = tętno maksymalne|maksymaln* tętn*|hrmax
    spo2 = saturacj*|tlen*|natlenieni*
    resp = oddech*|częstość oddechów|częstoś* oddech*|oddychani*
    skin = temperatur* skóry|temperatura skóry|temperatury skóry|temperatur*
    steps = krok*
    water = wod*|wypiłe*|wypiła*|pijesz|nawodnien*|płyn*|wypite*
    weight = wag*|ważysz|ważyłe*|ważyła*|masa ciała|masy ciała|ważeni*
    protein = białk*
    carbs = węglowodan*
    fat = tłuszcz*
    fibre = błonnik*
    food = kalori*|zjadłe*|zjadła*|jesz|jadłe*|jadła*|posił*|śniadani*|obiad*|kolacj*|jedzeni*|zapisałe*|spożyci*|odżywiani*
    burn = spaliłe*|spaliła*|spalon*|spalan*|wydatek*|wydatk*|spalasz|zużyci*
    basal = podstawow* przemian*|ppm
    foodNote = ocen* żywieni*|ocen* jedzeni*|nota
    debt = dług snu|długu snu|dług senny|deficyt*|niedob*|dług
    need = zapotrzebowani*|potrzeb* snu
    bed = położyłe*|położyła*|do łóżka|w łóżku|zasnąłe*|zasnęła*|łóżk*|poszedłeś spać|poszłaś spać
    wake = obudziłe*|obudziła*|wstałe*|wstała*|pobudk*|przebudzeni*
    breaks = przerw*|przebudze*|wybudze*|zakłóce*
    zone = stref*
    e1rm = e1rm|1rm|szacowan* maks*|maksimum
    volume = objętoś*|tonaż*
    load = obciążeni* treningow*|obciążeni*
    training = trening*|trenowałe*|trenowała*|sesj*|aktywnoś*|ćwicz*
    stress = stres*
    caffeine = kofein*|kaw*
    lift = wyciskani*|przysiad*|martw* ciąg*|ściągani*|podniosłe*|podniosła*|bench press|back squat|lat pulldown|deadlift|overhead press|romanian deadlift|goblet squat
    run = bieg*|przebiegłe*|przebiegła*|pobiegłe*|biegałe*|biegała*|biegania
    ride = rower*|przejechałe*|przejechała*|jazd*|kolarstw*|jeździłe*
    swim = pływa*|przepłynąłe*|przepłynęła*|płynąłe*|basen*
    walk = spacer*|marsz*|chodzeni*
    hike = wędrów*|piesz*|wycieczk*|szlak*
    row = wiosł*|ergometr*|wioślars*
    yoga = jog*
    strength = siłow*|siłown*
    uMin = minut*
    uH = godzin*|godz|godz.
    uSec = sekund*|s|sek
    uKm = kilometr*
    uMi = mil|mile|mili|mila
    uM = metr*
    uKg = kilogram*|kilo
    uG = gram*
    uLb = funt*
    uMs = milisekund*
    uBpm = uderze* na minutę|uderze*/min|uderzeni*|uderzeń na minutę|uderzeń/min|uderzenia na minutę|uderzeń|ud./min|ud/min
    uKcal = kalori*|kilokalori*
    uL = litr*
    uMl = mililitr*
    uPct = procent*|proc.
    uPt = punkt*|pkt
    uC = stopni*
    uStep = krok*
    uBr = oddech* na minutę|oddechów na minutę|oddechu na minutę|oddech*|/min
    uDay = dni|dzień|dnia|dniach|dniem|dniami|dobę
    uNight = noc|nocy|noce|nocach|nocą
    uWeek = tydzień|tygodni*|tygodnia|tygodniu
    uMonth = miesiąc*|miesięc*|miesiące
    uYear = lat|lata|rok|roku
    uTimes = raz|razy|razie|treningi|treningów|treningach|biegi|biegów|sesje|sesji|posiłk*|wpis*|przerw*|przebudze*|poranki|poranków|stref*|pomiar*|ważeń|spacery|spacerów|wycieczk*|wędrów*|jazd|wybudze*|wieczor*
    uOclock = równo
    am = rano|nad ranem
    pm = wieczorem|w nocy|po południu
    uRep = powtórze*|powt.
    uSet = seri*
    today = dziś|dzisiaj|dzisiejsz*|dziś rano|teraz|obecnie|aktualn*|do tej pory|jak dotąd
    yesterday = wczoraj|wczorajsz*
    beforeYesterday = przedwczoraj
    lastNight = ostatniej nocy|dzisiejszej nocy|tej nocy|ostatnia noc|minionej nocy|zeszłej nocy|w nocy|ta noc|dziś w nocy|ostatnią noc
    tomorrow = jutro|jutrzejsz*|wieczorem|w przyszłym tygodniu|dziś wieczorem|pojutrze
    d1 = poniedział*|pon.|pn
    d2 = wtor*|wt.|wt
    d3 = środ*|środę|śr.|śr
    d4 = czwart*|czw.|czw
    d5 = piątek|piątk*|piątkow*|pt.|pt
    d6 = sobot*|sobotę|sob.|sob
    d7 = niedziel*|niedzielę|nd.|niedz.|nd
    m1 = stycz*
    m2 = lut*|luty
    m3 = marc*|marzec
    m4 = kwiec*|kwiet*
    m5 = maj|maja|maju
    m6 = czerwc*|czerwiec
    m7 = lipc*|lipiec
    m8 = sierp*
    m9 = wrzes*|wrześ*
    m10 = październik*
    m11 = listopad*
    m12 = grud*
    thisWeek = w tym tygodniu|ten tydzień|tego tygodnia|ostatnich siedmiu dni|tydzień|w tygodniu|twój tydzień
    lastWeek = zeszłym tygodniu|poprzednim tygodniu|zeszły tydzień|ubiegłym tygodniu|zeszłego tygodnia|poprzedniego tygodnia|ubiegłego tygodnia|tydzień wcześniej|w poprzednim tygodniu
    thisMonth = w tym miesiącu|w ciągu miesiąca|ostatni miesiąc|ostatnim miesiącu
    since = od
    last = ostatni*|miniony*|ubiegł*|zeszł*
    ago = temu
    night = noc|nocy|noce|nocach
    avg = średni*|przecięt*|zwykle|zazwyczaj|typow*|norm*|bazow*|na noc|zwykł*|wartoś* bazow*|przeważnie
    perDay = dziennie|na dzień|na dobę|codzienn*|dzienn*
    sum = łącznie|razem|w sumie|sum*|ogółem|całkowit*|łączn*|daje
    up = więcej|wyżej|powyżej|wzros*|wyższ*|dłuż*|lepiej|lepsz*|podsk*|zyskał*|ponad|skoczył*|w górę|przybył*|większ*|urosł*
    down = mniej|niżej|poniżej|spadł*|spade*|spadk*|niższ*|krócej|krótsz*|stracił*|brakuj*|zostało|schudł*|różnic*|zmniejsz*|obniż*|w dół|zabrakło|pozosta*|ubył*|do celu|gorzej|niedobór
    than = niż|od|w porównaniu|wobec|względem|zamiast|przy
    approx = około|ok.|ok|mniej więcej|jakieś|w okolicach|koło|~|≈|w przybliżeniu|circa|plus minus
    under = prawie|niemal|niecał*|nieco poniżej|do|blisko|niespełna|ledwie|ledwo|mniej niż|trochę poniżej
    over = ponad|przeszło|nieco ponad|co najmniej|więcej niż|trochę ponad|dobre|z okładem|z hakiem
    propose = powin*|spróbuj*|proponuj*|propozycj*|sugeruj*|polecam|zalecam|możesz|mógłby*|mogłaby*|plan|planuj|celuj*|trzymaj*|zrób|może|jeśli|wystarcz*|idź|połóż|postaraj|warto|dodaj|zacznij|będzie|byłoby|ideal*|maksymaln*|opcj*|potem|następnie|przed|pij|zjedz|rozgrzewk*|najlepiej|do|ogranicz|unikaj|zostań|weź|dorzuć|najpóźniej|niech|lepiej|zostaw|wypij|bym|zaplanuj|powtórz*|dobrze ci zrobi|zrobiłoby
    general = dorośli|dorosł*|większość|ogólnie|zaleca*|zalecen*|zasad*|who|badani*|zwykle od|ludzi*|osób|zalecan*|poleca się|klasyczna reguła|klasyczna zasada|uważa się za
    past = był*|było|były|miałe*|miała*|spałe*|spała*|przebiegł*|osiągnął*|osiągnęła*|wyniósł|wynios*|wyszł*|wyszło|zrobił*|spalił*|zjadł*|wypił*|zapisał*|trwał*|spadł*|wzrosł*|przejechał*|przepłyn*|miał|położył*|obudził*|zanotował*|pokazał*|wskaza*|przespał*|wstał*|wiosłował*|przeszedł*|przeszła*|podniosł*|dał*|zajął|zajęł*|ukończył*|jadł*|skończył*|dobił*|zaliczył*
    poss = twój|twoja|twoje|twojego|twojej|twoim|twoją|swoj*|masz|jesteś|ci|cię|ty|śpisz|ważysz|swój|twoich
    goal = cel|celu|celem
    to = do|i|a|→|–|-|—
    and = i|oraz|&
    from = od|między|z
    half = pół godziny|pół
    but = ale|natomiast|podczas gdy|wobec|jednak|chociaż|choć
    scale = na|/
    forecast = prognoz*|przewidywan*|przewiduj*|szacun*|szacow*|w tym tempie|prawdopodobnie
    latest = ostatni|ostatnia|ostatnie|najnowsz*
    clock = o|około|po
    best = najwyż*|najdłuż*|najniż*|najkrót*|rekord*|najlep*|najgor*|najwięcej|najmniej|najcięż*|szczyt*|maksimum|minimum
    nightBefore = poprzedniej nocy|poprzednia noc|noc wcześniej|noc przedtem
    christmasEve = wigili*
    christmas = boże narodzenie|pierwszy dzień świąt
    gentle = spokojn*|lekk*
    """,
    "ru": """
    effort = нагрузк*|усили*
    charge = восстановлени*|заряд*
    sleep = сон|сна|сну|сном|сне|спал*|спишь|проспал*|поспал*|спать|выспал*
    sleepScore = качество сна|качества сна|rest
    deep = глубокий сон|глубокого сна|глубок*|глубоком сне
    light = лёгкий сон|легкий сон|лёгкого сна|легкого сна|поверхностн*
    rem = быстрый сон|быстрого сна|rem-сон|rem-сна|фазы rem|быстром сне|быстр* фаз*
    eff = эффективност*
    hrv = вср|вариабельност*|вариабельность сердечного ритма
    rhr = пульс покоя|пульса покоя|пульс в покое|пульсом покоя|чсс покоя|чсс в покое|в покое|пульсе покоя|пульсу покоя
    hr = пульс*|чсс|средний пульс|среднем пульсе|средним пульсом
    hrmax = максимальный пульс|максимальн* чсс|максимальн* пульс*
    spo2 = кислород*|сатураци*
    resp = частота дыхания|частот* дыхани*|дыхани*|вдох*
    skin = температура кожи|температур* кожи|температур*
    steps = шаг*
    water = вод*|выпил*|пьёшь|пьешь|жидкост*|выпито|питьев*
    weight = вес|веса|весу|весом|весишь|весил*|взвеши*|весы|взвесил*|весах
    protein = бел*
    carbs = углевод*
    fat = жир*
    fibre = клетчатк*
    food = калори*|съел*|ешь|ел|ела|съедено|питани*|завтрак*|обед*|ужин*|записал*|рацион*|приём* пищи|съедал*
    burn = сжёг|сожгла|сжег|сожж*|расход*|потратил*|сжигаешь|сожгл*
    basal = базов* обмен*|основн* обмен*
    foodNote = оценка питания|оценк* питани*|оценк* рацион*
    debt = недосып*|дефицит*|долг сна|долг по сну|долг
    need = потребност*|норма сна
    bed = лёг|лег|легла|лёг спать|легла спать|в постел*|уснул*|заснул*|отбой|ложись|постел*|ложился|ложилась
    wake = проснул*|встал*|подъём*|подъем*|пробуждени*
    breaks = пробужден*|прерывани*|просыпани*|нарушени*
    zone = зон*
    e1rm = e1rm|1rm|расчётн* максимум*|расчетн* максимум*|1пм
    volume = объём*|объем*|тоннаж*
    load = тренировочная нагрузка|тренировочн* нагрузк*
    training = трениров*|заняти*|тренировал*|сесси*|активност*
    stress = стресс*
    caffeine = кофеин*|кофе
    lift = жим*|присед*|станов* тяг*|тяг*|поднял*|bench press|back squat|lat pulldown|deadlift|overhead press|romanian deadlift|goblet squat
    run = пробеж*|бег|бега|бегал*|пробежал*|бегать|бегу|бегом
    ride = велосипед*|проехал*|вело*|заезд*|катал*|поездк*
    swim = плава*|проплыл*|плыл*|заплыв*|бассейн*
    walk = прогулк*|ходьб*|прошёл*|прошел*|прошла*|пешком|гулял*|ходил*
    hike = поход*|хайкинг*
    row = гребл*|гребл|гребн*|грёб|прогрёб|грести
    yoga = йог*
    strength = силов*
    uMin = минут*|мин|мин.
    uH = час|часа|часов|ч|ч.|часам|часами
    uSec = секунд*|сек|с
    uKm = километр*|км
    uMi = мил*
    uM = метр*|м
    uKg = килограмм*|кг|кило
    uG = грамм*|г
    uLb = фунт*
    uMs = миллисекунд*|мс
    uBpm = уд/мин|уд./мин|ударов в минуту|удара в минуту|удар*|уд. в минуту|уд
    uKcal = калори*|ккал|килокалори*
    uKj = кдж
    uL = литр*|л
    uMl = миллилитр*|мл
    uPct = процент*|проц.
    uPt = балл*|пункт*|очк*
    uC = градус*|°
    uStep = шаг*
    uBr = вдохов в минуту|вдоха в минуту|вдох*|дыханий в минуту|/мин|в минуту
    uDay = дней|день|дня|дни|дням|дню|днях|днями|сутки|суток
    uNight = ночь|ночи|ночей|ночам|ночах
    uWeek = недел*
    uMonth = месяц*
    uYear = год|года|лет
    uTimes = раз|раза|тренировк*|тренировок|пробежек|пробежк*|заняти*|приём*|запис*|пробуждени*|утра|зон*|измерени*|взвешивани*|прогулок|прогулк*|походов|заплыв*|прерывани*|вечер*|сессий|сессии|заездов|заезда
    uConc = ммоль/л|мкмоль/л|мкг/л|нг/мл|ммоль/моль|г/л|мг/дл
    uPerKg = г/кг
    uOclock = ровно
    am = утра|ночи
    pm = вечера|дня
    uRep = повторени*|повтор*
    uSet = подход*
    today = сегодня|сегодняшн*|этим утром|сейчас|пока|на данный момент|сегодня утром
    yesterday = вчера|вчерашн*
    beforeYesterday = позавчера|позавчерашн*
    lastNight = этой ночью|прошлой ночью|за ночь|минувшей ночью|сегодня ночью|последняя ночь|прошлая ночь|эта ночь|ночью|эту ночь|последнюю ночь
    tomorrow = завтра|завтрашн*|вечером|на следующей неделе|сегодня вечером|послезавтра
    d1 = понедельник*|пн
    d2 = вторник*|вт
    d3 = сред|среда|среду|среды|среде|ср
    d4 = четверг*|чт
    d5 = пятниц*|пт
    d6 = суббот*|сб
    d7 = воскресень*|вс
    m1 = январ*
    m2 = феврал*
    m3 = март*
    m4 = апрел*
    m5 = май|мая|мае
    m6 = июн*
    m7 = июл*
    m8 = август*
    m9 = сентябр*
    m10 = октябр*
    m11 = ноябр*
    m12 = декабр*
    thisWeek = на этой неделе|эта неделя|эту неделю|за неделю|этой недели|последние семь дней|твоя неделя|неделю
    lastWeek = на прошлой неделе|прошлая неделя|прошлую неделю|прошлой недели|прошлой неделе|предыдущую неделю|предыдущей недел*|неделей раньше|неделю раньше|неделю до этого
    thisMonth = в этом месяце|за месяц|за последний месяц
    since = с|со
    last = последн*|прошл*|минувш*
    ago = назад
    night = ночь|ночи|ночей|ночам|ночью
    avg = средн*|в среднем|обычн*|норм*|базов*|привычн*|за ночь|как правило|типичн*
    perDay = в день|в сутки|ежедневн*|за день|дневн*
    sum = всего|итого|вместе|в сумме|суммарн*|общ*|в общей сложности|сумм*|набралось|набежал*
    up = больше|выше|вырос*|рост*|поднял*|прибав*|дольше|лучше|превыша*|на подъёме|плюс|прибавк*|подрос*|увелич*|длиннее
    down = меньше|ниже|снизил*|упал*|спад*|сниж*|короче|потерял*|осталось|не хватает|не хватило|минус|разниц*|хуже|ушло|остаётся|остается|похудел*|сброс*|просел*|не хватал*|отста*|опустил*|недобр*|скатил*
    than = чем|по сравнению|против|относительно|вместо|от
    approx = около|примерно|где-то|приблизительно|порядка|в районе|~|≈|округлённо|грубо
    under = почти|чуть меньше|до|не более|едва|менее|неполн*|без малого|чуть менее|меньше
    over = больше|более|свыше|чуть больше|не менее|чуть более|с лишним|с небольшим|добр*
    propose = попробуй*|предлага*|советую|рекоменд*|стоит|можешь|можно|мог бы|план*|план|держи*|сделай*|лучше|если|достаточно|хватит|ложись|постарайся|давай*|добавь|начни|будет|было бы|идеальн*|максимум|вариант*|потом|затем|перед|до|пей|съешь|разминк*|ограничь*|не больше|нужно|надо|цель на сегодня|отдохни|оставь|возьми|выпей|постарай*|пусть|желательно|хорошо бы|прогуляйся|повтори*|выйдешь|пойдёт на пользу|старайся|хотя бы|набрать|шаг*
    general = взрослы*|большинств*|обычно нужно|рекомендуется|рекомендаци*|в целом|воз|исследовани*|людей|людям|как правило|советуют|рекомендуют|классическое правило|считается нормой|считается
    past = был*|спал*|пробежал*|вышло|составил*|достиг*|проехал*|проплыл*|сжёг|сжег|сожгл*|съел*|выпил*|записал*|длил*|упал*|вырос*|поднял*|лёг|легла|встал*|проснул*|показал*|набрал*|сделал*|прошёл|прошел|прошла|снизил*|опустил*|занял*|получил*|весил*|пришл*|потратил*|уснул*|заснул*|провёл|провел*|держал*|оказал*|дал*|удалось|случил*|тренировал*|начал*
    poss = твой|твоя|твоё|твое|твои|твоего|твоей|твоих|твоему|твою|у тебя|ты|тебе|тебя|тобой|свой|своей|своего
    goal = цель|цели|целью|целевой|целевого|целевом
    to = до|и|по|→|–|-|—
    and = и|&
    from = от|с|между|из
    half = полчаса|пол|полтора|получас*|половиной|половина
    but = но|а|тогда как|против|однако|хотя|зато
    scale = из|/
    forecast = прогноз*|ожида*|расчётн*|при таком темпе|вероятно|оцен*
    latest = последний|последняя|последнее
    clock = в|к|около|с
    best = самый|самая|самое|самой|самого|самые|максимальн*|минимальн*|рекорд*|лучш*|худш*|больше всего|меньше всего|пик*|наибольш*|наименьш*
    nightBefore = предыдущей ночью|предыдущую ночь|предыдущая ночь|предыдущей ночи|ночью раньше|накануне
    christmasEve = сочельник*
    christmas = рождество
    gentle = лёгк*|легк*|спокойн*
    """,
    "zh": """
    effort = 负荷|劳累度|努力值|用力值|消耗分|运动强度|体力消耗|努力|劳累
    charge = 恢复分|恢复值|恢复度|恢复|充电|分数
    sleep = 睡眠|睡了|睡觉|睡着|睡|睡眠时间|睡眠时长|总睡眠
    sleepScore = 睡眠质量|睡眠评分|睡眠得分
    deep = 深度睡眠|深睡眠|深睡
    light = 浅度睡眠|浅睡眠|浅睡
    rem = 快速眼动|快速眼动睡眠|rem 睡眠|rem睡眠
    eff = 睡眠效率|效率
    hrv = 心率变异性|心率变异|心率变异度
    rhr = 静息心率|静止心率|静息|安静心率|静息脉搏
    hr = 心率|脉搏|平均心率
    hrmax = 最大心率|最高心率
    spo2 = 血氧|血氧饱和度|氧饱和度
    resp = 呼吸频率|呼吸率|呼吸
    skin = 皮肤温度|体表温度|皮温
    steps = 步数|步|走了
    water = 喝水|饮水|喝了|水|饮水量|补水|水分
    weight = 体重|体重秤|称重|秤
    protein = 蛋白质|蛋白
    carbs = 碳水化合物|碳水
    fat = 脂肪
    fibre = 膳食纤维|纤维
    food = 摄入|吃了|热量|饮食|记录了|早餐|午餐|晚餐|吃
    burn = 消耗|燃烧
    basal = 基础代谢
    foodNote = 饮食评分|饮食得分
    debt = 睡眠债|睡眠负债|睡眠不足|欠
    need = 睡眠需求|睡眠需要|需要
    bed = 上床|入睡|睡下|躺下|就寝|入睡时间|睡觉时间|睡着
    wake = 醒来|起床|醒|醒了
    breaks = 中断|醒来次数|觉醒|打扰|干扰|惊醒
    zone = 区间|心率区间
    e1rm = e1rm|1rm|估算最大|最大重量|估算极限|极限重量
    volume = 训练量|总重量|容量|训练容量|总量
    load = 训练负荷
    training = 训练|锻炼|运动|课
    stress = 压力
    caffeine = 咖啡因|咖啡
    lift = 卧推|深蹲|硬拉|高位下拉|下拉|推举|过头推举|罗马尼亚硬拉|举起|bench press|back squat|lat pulldown|deadlift|overhead press|romanian deadlift|goblet squat|高脚杯深蹲
    run = 跑步|跑了|跑|慢跑|长跑
    ride = 骑车|骑行|骑了|自行车|骑|单车
    swim = 游泳|游了|游
    walk = 散步|步行|快走|走路
    hike = 徒步|远足|爬山|登山
    row = 划船|划船机|赛艇|划了
    yoga = 瑜伽
    strength = 力量|力量训练|举重
    uMin = 分钟|分
    uH = 小时|个小时|个钟头|钟头|个多小时
    uSec = 秒
    uKm = 公里|千米
    uMi = 英里
    uM = 米
    uKg = 公斤|千克
    uG = 克
    uLb = 磅
    uMs = 毫秒
    uBpm = 次/分钟|次每分钟|次/分|下|次 / 分|下/分|跳
    uKcal = 千卡|大卡|卡路里|卡
    uL = 升
    uMl = 毫升
    uPct = 个百分点
    uPt = 分|个点|点
    uC = 度|摄氏度
    uStep = 步
    uBr = 次呼吸|次/分钟|次/分
    uDay = 天|日内|个晚上
    uNight = 晚|夜|个晚上|个夜晚
    uWeek = 周|个星期|星期|个礼拜
    uMonth = 个月|月
    uYear = 年|岁
    uTimes = 次|场|节|回|餐|条|组|顿|趟|个区|个训练|项|天次|堂
    uOclock = 点|点钟
    am = 早上|上午|凌晨|清晨|早晨
    pm = 晚上|下午|傍晚|晚间|夜里
    uRep = 次|个|下
    uSet = 组
    uPerKg = 克/公斤|克每公斤
    today = 今天|今早|今日|今天早上|今晨|目前|现在|到现在|到目前|目前为止|截至目前
    yesterday = 昨天|昨日|昨天早上
    beforeYesterday = 前天
    lastNight = 昨晚|昨夜|昨天晚上|昨夜里|今晨凌晨
    tomorrow = 明天|今晚|下周|明早|后天|明晚
    d1 = 星期一|周一|礼拜一
    d2 = 星期二|周二|礼拜二
    d3 = 星期三|周三|礼拜三
    d4 = 星期四|周四|礼拜四
    d5 = 星期五|周五|礼拜五
    d6 = 星期六|周六|礼拜六
    d7 = 星期日|星期天|周日|周天|礼拜天|礼拜日
    m1 = 一月
    m2 = 二月
    m3 = 三月
    m4 = 四月
    m5 = 五月
    m6 = 六月
    m7 = 七月
    m8 = 八月
    m9 = 九月
    m10 = 十月
    m11 = 十一月
    m12 = 十二月
    thisWeek = 这周|本周|这一周|这个星期|这星期|近一周|过去一周|最近一周|最近七天|过去七天|一周
    lastWeek = 上周|上个星期|上星期|上一周|前一周
    thisMonth = 这个月|本月|一个月来|近一个月|最近一个月
    since = 从|自从|自
    last = 最近|过去|近|上次|最后|上一次|前
    ago = 前|之前|以前
    night = 夜|晚
    avg = 平均|均值|平均值|平时|通常|一般|基线|往常|平常|日均|均|常态|正常|每晚
    perDay = 每天|一天|每日|日均
    sum = 一共|总共|合计|加起来|共|总计|总和|总|累计
    up = 高|高出|高于|多|多了|增加|上升|提高|涨|超过|长|升|更高|快|进步|增长|提升|回升|涨幅
    down = 低|低于|少|少了|下降|降低|减少|降|差|还差|短|跌|掉|还剩|剩|离|轻了|瘦|下滑|回落|相差|差距|缺|欠|跌幅|减
    than = 比|相比|对比|较|而不是
    approx = 大约|约|左右|大概|差不多|~|≈|上下|约莫|将近
    under = 将近|接近|不到|近|几乎|快|不足|差一点
    over = 多|超过|出头|以上|略高于|至少|略多于
    propose = 建议|应该|可以|试试|尝试|计划|不妨|最好|争取|保持|安排|控制在|如果|就好|够了|足够|之前|前|会|热身|先|再|然后|别超过|不要超过|考虑|推荐|请|多喝|早点|要不|只要|即可|吧|方案|改成|补|放在|重复|尽量|试着|抓在|定在|放到|每周增加|以下|往上加|更有价值
    general = 成年人|大多数人|一般来说|通常来说|通常需要|建议量|推荐量|指南|研究|世卫|人们|多数人|健康人|一般建议|建议成年人|专家|经典法则|算正常|属于正常|被认为
    past = 了|是|为|有|达到|只有|睡了|跑了|记录|喝了|吃了|骑了|游了|划了|走了|记录了|到了|过了
    poss = 你|你的|您|您的
    goal = 目标
    to = 到|至|和|→|–|-|—|~
    and = 和|与|及|、|加
    from = 从|在|介于
    half = 半小时|半个小时|半
    but = 但|但是|不过|而|然而|相比之下
    scale = 满分|/
    forecast = 预计|预测|估计|预期|按这个速度|照这个速度|估算|大概会
    latest = 最近一次|最新|上次|最近
    clock = 在
    best = 最高|最长|最低|最短|最好|最差|最多|最少|最重|最累|峰值|纪录|最大|最远|最辛苦
    nightBefore = 前一晚|前一天晚上|前一夜|前晚
    christmasEve = 平安夜
    christmas = 圣诞节|聖誕節|圣诞
    gentle = 轻松
    """]

    /// Traditional Chinese as written in Taiwan: the simplified table with these characters and words exchanged, both kept.
    private static let hantWords = """
    恢复=恢復|睡眠时长=睡眠時長|睡眠时间=睡眠時間|睡觉=睡覺|睡着=睡著|总睡眠=總睡眠|质量=品質|评分=評分|得分=得分|深度睡眠=深層睡眠|浅度睡眠=淺層睡眠|浅睡=淺睡|快速眼动=快速動眼|心率变异=心率變異|静息=靜息|静止=靜止|安静=安靜|脉搏=脈搏|最大心率=最大心率|呼吸频率=呼吸頻率|皮肤温度=皮膚溫度|体表温度=體表溫度|步数=步數|补水=補水|体重=體重|称重=秤重|蛋白质=蛋白質|膳食纤维=膳食纖維|纤维=纖維|摄入=攝取|热量=熱量|饮=飲|记录=記錄|早餐=早餐|消耗=消耗|燃烧=燃燒|基础代谢=基礎代謝|睡眠债=睡眠債|负债=負債|欠=欠|需要=需要|就寝=就寢|醒来=醒來|中断=中斷|觉醒=覺醒|干扰=干擾|区间=區間|训练=訓練|锻炼=鍛鍊|运动=運動|压力=壓力|卧推=臥推|深蹲=深蹲|过头推举=過頭推舉|推举=推舉|罗马尼亚硬拉=羅馬尼亞硬舉|硬拉=硬舉|举起=舉起|步=步|骑=騎|自行车=自行車|单车=單車|徒步=健行|远足=遠足|划船机=划船機|瑜伽=瑜珈|力量=肌力|举重=舉重|分钟=分鐘|小时=小時|钟头=鐘頭|个=個|英里=英里|千克=公斤|克=公克|磅=磅|次/分钟=次/分鐘|千卡=大卡|升=公升|毫升=毫升|百分点=百分點|点=點|摄氏度=度|周=週|礼拜=禮拜|顿=頓|场=場|节=節|条=條|组=組|项=項|早上=早上|凌晨=凌晨|晚间=晚間|夜里=夜裡|现在=現在|到现在=到現在|后天=後天|这=這|最近一周=最近一週|过去=過去|上个=上個|从=從|后=後|以前=以前|平均值=平均值|平时=平時|往常=往常|总=總|合计=合計|加起来=加起來|总计=總計|累计=累計|高于=高於|多了=多了|增加=增加|涨=漲|超过=超過|长=長|提升=提升|进步=進步|低于=低於|还差=還差|还剩=還剩|剩=剩|离=離|轻了=輕了|较=較|相比=相比|对比=對比|约=約|左右=左右|大概=大概|差不多=差不多|将近=將近|接近=接近|几乎=幾乎|至少=至少|建议=建議|应该=應該|试试=試試|尝试=嘗試|计划=計畫|目标=目標|保持=維持|如果=如果|够=夠|轻松=輕鬆|热身=暖身|会=會|请=請|推荐=推薦|一般来说=一般來說|大多数=大多數|多数=多數|研究=研究|为=為|达到=達到|过=過|只有=只有|与=與|预计=預計|预测=預測|估计=估計|按这个速度=照這個速度|估算=估算|最长=最長|最高=最高|峰值=峰值|纪录=紀錄|辛苦=辛苦|负荷=負荷|劳累度=勞累度|负=負|劳累=勞累|变=變|归=歸|体=體|温=溫|级=級|觉=覺|睡着=睡著|压=壓|氧=氧|总量=總量|秤=秤|近=近|剧=劇
    """

    // MARK: Lookup

    static let languages = ["en", "de", "es", "fr", "it", "pt", "pl", "ru", "zh"]

    static func code(_ language: String) -> String {
        let head = language.lowercased().split(whereSeparator: { $0 == "-" || $0 == "_" }).first.map(String.init) ?? "en"
        return languages.contains(head) ? head : "en"
    }

    /// Phrases of one language as a tree over scalars.
    final class Trie {
        struct Node { var next: [UInt32: Int32] = [:]; var tags: [Tag] = []; var open: [Tag] = []; var number: Double? }
        var nodes: [Node] = [Node()]

        func add(_ phrase: String, _ tag: Tag?, number: Double? = nil) {
            var text = phrase, at = 0, open = false
            if text.hasSuffix("*") { text.removeLast(); open = true }
            for scalar in CoachFigureText.fold(text) { at = step(at, scalar) }
            guard at > 0 else { return }
            if let tag {
                if open { if !nodes[at].open.contains(tag) { nodes[at].open.append(tag) } }
                else if !nodes[at].tags.contains(tag) { nodes[at].tags.append(tag) }
            }
            if let number { nodes[at].number = number }
        }
        private func step(_ from: Int, _ scalar: UInt32) -> Int {
            if let n = nodes[from].next[scalar] { return Int(n) }
            nodes.append(Node()); nodes[from].next[scalar] = Int32(nodes.count - 1)
            return nodes.count - 1
        }
    }

    private static let lock = NSLock()
    private static var built: [String: Trie] = [:]

    static func trie(_ language: String) -> Trie {
        let code = code(language)
        lock.lock(); defer { lock.unlock() }
        if let have = built[code] { return have }
        let trie = Trie()
        for block in shared + [tables[code] ?? ""] {
            for line in block.split(separator: "\n") {
                guard let eq = line.range(of: " = "), let tag = Tag(rawValue: line[..<eq.lowerBound].trimmingCharacters(in: .whitespaces)) else {
                    assertionFailure("coach figure words: \(line)"); continue
                }
                for phrase in line[eq.upperBound...].split(separator: "|") where !["–", "-", "—", "→", "/"].contains(phrase) {
                    for form in code == "zh" ? hantForms(String(phrase)) : [String(phrase)] {
                        if let star = form.firstIndex(of: "*"), star != form.index(before: form.endIndex) { addInner(form, tag, to: trie) }
                        else { trie.add(form, tag) }
                    }
                }
            }
        }
        for (word, value) in numberWords(code) { trie.add(word, nil, number: value) }
        built[code] = trie
        return trie
    }

    /// `zmienność* rytmu`: a phrase whose first words carry endings. Held as its own list, since a tree cannot skip letters.
    private(set) static var inner: [String: [(parts: [[UInt32]], tag: Tag)]] = [:]
    private static func addInner(_ form: String, _ tag: Tag, to trie: Trie) {
        // Only Polish and Russian use it; the endings that occur are few, so they are written out.
        let endings = ["", "e", "a", "i", "y", "u", "ę", "ą", "ego", "ej", "ych", "ym", "em", "ci", "ć", "ś", "ść", "ści", "ia", "ie", "iu", "ów", "nia", "nie",
                       "ая", "ой", "ую", "ый", "ого", "ые", "ых", "а", "у", "ы", "и", "ом", "ию", "ия", "ии", "ень"]
        guard let star = form.firstIndex(of: "*") else { return }
        let head = form[..<star], tail = form[form.index(after: star)...]
        for ending in endings { let next = head + ending + tail
            if next.dropLast().contains("*") { addInner(String(next), tag, to: trie) } else { trie.add(String(next), tag) } }
    }

    private static let hantPairs: [(String, String)] = hantWords.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "|")
        .compactMap { let p = $0.split(separator: "="); return p.count == 2 && p[0] != p[1] ? (String(p[0]), String(p[1])) : nil }
        .sorted { $0.0.count > $1.0.count }

    static func hantForms(_ phrase: String) -> [String] {
        var form = phrase
        for (s, t) in hantPairs where form.contains(s) { form = form.replacingOccurrences(of: s, with: t) }
        let plain = hantChars(phrase)
        return Array(Set([phrase, form, plain]))
    }
    private static func hantChars(_ text: String) -> String {
        var out = text
        for (s, t) in hantPairs where s.count == 1 && t.count == 1 { out = out.replacingOccurrences(of: s, with: t) }
        return out
    }

    // MARK: Number words

    private static func numberWords(_ code: String) -> [(String, Double)] {
        func list(_ text: String, from first: Int = 0, step: Int = 1) -> [(String, Double)] {
            text.split(separator: ",").enumerated().flatMap { i, forms in
                forms.split(separator: "/").map { (String($0), Double(first + i * step)) } }
        }
        func joined(_ units: [(String, Double)], _ tens: [(String, Double)], _ make: (String, String) -> [String]) -> [(String, Double)] {
            tens.flatMap { ten in units.filter { $0.1 >= 1 && $0.1 <= 9 }.flatMap { unit in make(ten.0, unit.0).map { ($0, ten.1 + unit.1) } } }
        }
        switch code {
        case "en":
            let u = list("zero,one/an/a,two,three,four,five,six,seven,eight,nine,ten,eleven,twelve,thirteen,fourteen,fifteen,sixteen,seventeen,eighteen,nineteen")
            let t = list("twenty,thirty,forty,fifty,sixty,seventy,eighty,ninety", from: 20, step: 10)
            return u + t + joined(u.filter { $0.0.count > 2 }, t) { ["\($0)-\($1)", "\($0) \($1)"] } + [("a hundred", 100), ("one hundred", 100), ("a couple of", 2)]
        case "de":
            let u = list("null,ein/eine/einen/einem/einer/eins,zwei,drei,vier,fünf,sechs,sieben,acht,neun,zehn,elf,zwölf,dreizehn,vierzehn,fünfzehn,sechzehn,siebzehn,achtzehn,neunzehn")
            let t = list("zwanzig,dreißig,vierzig,fünfzig,sechzig,siebzig,achtzig,neunzig", from: 20, step: 10)
            return u + t + joined(u.filter { !["eine", "einen", "einem", "einer", "eins"].contains($0.0) }, t) { ["\($1)und\($0)"] } + [("hundert", 100), ("eineinhalb", 1.5), ("anderthalb", 1.5), ("zweieinhalb", 2.5)]
        case "es":
            let u = list("cero,un/una/uno,dos,tres,cuatro,cinco,seis,siete,ocho,nueve,diez,once,doce,trece,catorce,quince,dieciséis,diecisiete,dieciocho,diecinueve,veinte,veintiuno/veintiún/veintiuna,veintidós,veintitrés,veinticuatro,veinticinco,veintiséis,veintisiete,veintiocho,veintinueve")
            let t = list("treinta,cuarenta,cincuenta,sesenta,setenta,ochenta,noventa", from: 30, step: 10)
            return u + t + joined(u, t) { ["\($0) y \($1)"] } + [("cien", 100)]
        case "fr":
            let u = list("zéro,un/une,deux,trois,quatre,cinq,six,sept,huit,neuf,dix,onze,douze,treize,quatorze,quinze,seize,dix-sept,dix-huit,dix-neuf")
            let t = list("vingt,trente,quarante,cinquante,soixante", from: 20, step: 10)
            var out = u + t + joined(u, t) { ["\($0)-\($1)", "\($0) \($1)", "\($0) et \($1)"] } + [("cent", 100), ("quatre-vingts", 80), ("quatre-vingt-dix", 90), ("soixante-dix", 70)]
            out += u.filter { $0.1 >= 11 }.map { ("soixante-\($0.0)", 60 + $0.1) } + u.filter { $0.1 >= 1 }.map { ("quatre-vingt-\($0.0)", 80 + $0.1) }
            return out
        case "it":
            let u = list("zero,un/uno/una/un',due,tre,quattro,cinque,sei,sette,otto,nove,dieci,undici,dodici,tredici,quattordici,quindici,sedici,diciassette,diciotto,diciannove")
            let t = list("venti,trenta,quaranta,cinquanta,sessanta,settanta,ottanta,novanta", from: 20, step: 10)
            return u + t + joined(u, t) { ten, unit in [("u" == unit.first || "o" == unit.first ? String(ten.dropLast()) : ten) + (unit == "tre" ? "tré" : unit)] } + [("cento", 100)]
        case "pt":
            let u = list("zero,um/uma,dois/duas,três,quatro,cinco,seis,sete,oito,nove,dez,onze,doze,treze,catorze,quinze,dezasseis,dezassete,dezoito,dezanove")
            let t = list("vinte,trinta,quarenta,cinquenta,sessenta,setenta,oitenta,noventa", from: 20, step: 10)
            return u + t + joined(u, t) { ["\($0) e \($1)"] } + [("cem", 100)]
        case "pl":
            let u = list("zero,jeden/jedna/jedną/jednej/jedno/jednego,dwa/dwie/dwóch/dwu/dwoma,trzy/trzech/trzema,cztery/czterech,pięć/pięciu,sześć/sześciu,siedem/siedmiu,osiem/ośmiu,dziewięć/dziewięciu,dziesięć/dziesięciu,jedenaście/jedenastu,dwanaście/dwunastu,trzynaście/trzynastu,czternaście/czternastu,piętnaście/piętnastu,szesnaście/szesnastu,siedemnaście/siedemnastu,osiemnaście/osiemnastu,dziewiętnaście/dziewiętnastu")
            let t = list("dwadzieścia/dwudziestu,trzydzieści/trzydziestu,czterdzieści/czterdziestu,pięćdziesiąt/pięćdziesięciu,sześćdziesiąt/sześćdziesięciu,siedemdziesiąt/siedemdziesięciu,osiemdziesiąt/osiemdziesięciu,dziewięćdziesiąt/dziewięćdziesięciu", from: 20, step: 10)
            return u + t + joined(u, t) { ["\($0) \($1)"] } + [("sto", 100), ("półtorej", 1.5), ("półtora", 1.5)]
        case "ru":
            let u = list("ноль,один/одна/одну/одной/одно/одного,два/две/двух/двум,три/трёх/трех,четыре/четырёх/четырех,пять/пяти,шесть/шести,семь/семи,восемь/восьми,девять/девяти,десять/десяти,одиннадцать/одиннадцати,двенадцать/двенадцати,тринадцать/тринадцати,четырнадцать/четырнадцати,пятнадцать/пятнадцати,шестнадцать/шестнадцати,семнадцать/семнадцати,восемнадцать/восемнадцати,девятнадцать/девятнадцати")
            let t = list("двадцать/двадцати,тридцать/тридцати,сорок/сорока,пятьдесят/пятидесяти,шестьдесят/шестидесяти,семьдесят/семидесяти,восемьдесят/восьмидесяти,девяносто/девяноста", from: 20, step: 10)
            return u + t + joined(u, t) { ["\($0) \($1)"] } + [("сто", 100), ("полтора", 1.5), ("полторы", 1.5), ("полутора", 1.5)]
        default: return []
        }
    }
}
