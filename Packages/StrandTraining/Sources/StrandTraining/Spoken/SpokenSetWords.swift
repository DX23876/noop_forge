import Foundation

// i18n: table

/// What the words around the numbers of a set mean, per language. Chinese holds both scripts, since a recogniser may
/// write either.
enum SpokenSetWord: Sendable, Equatable {
    case kg, lb
    /// "Pfund", "livre", "斤": half a kilo to some and 453 g to others.
    case unclearPound
    case reps
    /// "times" and x: repetitions, or the sign between weight and repetitions.
    case times
    /// Stands before repetitions ("80 for 8") and before a weight ("8 at 80").
    case before, with
    /// "auf", "à", "a": before a weight ("8 à 80"), and before repetitions when a weight stands in front ("100 auf 5").
    case onto
    /// "to", "up to", "monté à", "加到": the number behind it is the weight itself, not a change of it. Between two numbers a range.
    case target
    case same, sameWeight
    /// "the last one", and "was" or "correct".
    case last, was
    /// "no": a correction before a comma or "was", otherwise a refusal.
    case no
    case more, plus, less
    case bodyweight
    /// "on the belt", "Zusatzgewicht": says that the weight hangs from the wearer.
    case added
    case rpe, rir
    /// "two in reserve" and, before the number, "could have done two".
    case reserve, reserveBefore
    case warmup
    case seconds, minutes, metres
    /// "a minute" said without a number.
    case aMinute
    /// "Just the one": one repetition, said without a number.
    case single
    case left, right
    case sets
    case or
    /// "about 80": one number, said loosely.
    case about
    /// Part of an exercise's name although it holds a number ("one arm row").
    case name
    case filler
    /// A question, a refusal or another subject.
    case stop

    // What a part of the sentence is about; `SpokenSetClauses` takes these out before the numbers are read.
    /// "Meant to do": a plan. "Almost": what did not happen. "My mate": somebody else. "Last week": another day.
    case aim, almost, other, earlier
    /// What sets the wearer's own set of now against those: "I", "today", "but", "ended up with".
    case me, today, but, result
    /// "85, not 75", "statt".
    case not
    /// "I mean", which alone corrects the last set, and "sorry", which alone says nothing.
    case rather, hesitate
    /// "3 minutes of rest", and "after 6".
    case rest, after
    /// "Minuten Pause", which other lists know as one phrase.
    case minutesRest
    case from, perSide, bar
    /// "a triple": three repetitions.
    case repsOf(Int)
    /// "Osiem dych": eight tens of kilos.
    case tens
    /// "A minute and a quarter".
    case secondsOf(Int)
    /// "5 off the bar": always weight, never repetitions.
    case offBar
    /// "Two plates": 225 lb to whoever lifts in pounds.
    case plates
    /// "Second set": twice in one sentence they are two sets.
    case nthSet
    /// "The sixth did not go".
    case ordinal(Int)
    /// "one more than last week": says nothing the set needs.
    case thanEarlier
    /// "多做了两个": that many more, never a new set of two.
    case extra
    /// "two more than last time".
    case thanLast
    /// "one short of ten", "差一个就十个".
    case shortOf, shortBefore
    /// 16.38 kg to the letter, 16 kg to everybody who lifts one.
    case pood
    /// "一分半鐘": half a minute that hangs on the minute.
    case halfMinute

    static func phrases(_ language: String) -> SpokenText.Phrases<SpokenSetWord> { tables[SpokenText.code(language)] ?? tables["en"]! }

    private static let everywhere: [(SpokenSetWord, String)] = [
        (.kg, "kg|kgs|kgx"), (.lb, "lb|lbs|lbx"), (.rpe, "rpe|r p e"), (.rir, "rir|r i r"), (.times, "x"),
    ]

    private static let tables: [String: SpokenText.Phrases<SpokenSetWord>] = ([
        "en": [
            (.target, "to|up to|went up to|down to|went down to|dropped to|dropped down to|went back to|back to|moved up to|moved down to|increased to|increase to|raised to|lowered to|reduced to|switched to|changed to|jumped to"),
            (.single, "a single|for a single|single|just one|only one|just the one"),
            (.filler, "that was|okay so"),
            (.kg, "kilo|kilos|kilogram|kilograms|kilogramme|kilogrammes|kay gee"), (.lb, "pound|pounds"),
            (.reps, "rep|reps|repetition|repetitions"), (.times, "times|by"), (.before, "for"), (.with, "at|with|using"),
            (.same, "same again|same thing again|same thing|same as before|same as last time|same set again|same|again|repeat|ditto|one more like that|another one like that|another one the same"),
            (.sameWeight, "same weight|same load|weight the same"),
            (.last, "last one|the last one|last set|the last set|previous set|that last one|correction|correct that to|make that|make it|change that to|i meant"),
            (.was, "was|were|it was|that was|it were"), (.no, "no|nope"),
            (.more, "more|another"), (.plus, "plus|add"), (.less, "less|minus|lighter|take off"),
            (.more, "heavier|up"),
            (.bodyweight, "bodyweight|body weight|just bodyweight|no weight|without weight|unweighted"),
            (.rpe, "effort"), (.rir, "reps in reserve of"),
            (.reserve, "in reserve|reps in reserve|in the tank|left in the tank|more in the tank|rep in reserve|left in reserve"),
            (.reserveBefore, "could have done|could do|i had"),
            (.warmup, "warm up|warmup|warm up set|warmup set|warming up"),
            (.seconds, "second|seconds|sec|secs"), (.minutes, "minute|minutes|min|mins"), (.metres, "metre|metres|meter|meters"),
            (.left, "left|on the left|left side"), (.right, "right|on the right|right side"),
            (.sets, "sets"), (.or, "or"), (.about, "maybe|about|around|roughly"), (.name, "one arm|one leg|one armed|one legged|single arm|single leg"),
            (.filler, "i|did|have|just|now|then|and|with a|the|a|an|it|that|of|set|a set of|set of|this|this one|got|managed|done|lifted|pressed|pulled|squatted|log|please|okay|ok|so|um|uh|weight|each|held|hold|held it|held it for|for a|today|easy|hard|heavy|was hard|was easy|felt good|good|on|my|in total|new set|next set|next|next one|all"),
            (.stop, "how|what|when|why|who|where|should|could|would|can|will|did i|do not|don t|didn t|not|never|cancel|delete|remove|skip|stop|minutes ago|hours|hour|percent|dollars|people|tomorrow|yesterday|week|month|if|until|miles|calories"),
            (.filler, "only|just only|but|but only|this time|actually|oh|ah|well|right then|alright|like|like an|felt like|that felt|that felt like|it felt|got it for|came out|went|went for|did it|knocked out|banged out|squeezed out|hit|put up|moved|called it|i think|there|here|done with|with it|me|was it|full|clean|good ones|solid|total|straight|reps of it|sorry|hey|yeah|yep|yes|also|even|still|finished|in the end|on the bar|bar"),
            (.plus, "went up|up by|went up by|increase by|increased by|added|adding|put on|up to another"),
            (.less, "down|down by|went down|went down by|dropped|dropped by|took off|decrease by|reduce by"),
            (.more, "extra|further|additional"),
            (.same, "the same again|the exact same|exact same|exactly the same|same as that|same as the last one|same as the last set|same deal|identical|once more|one more time|and again"),
            (.sameWeight, "the same weight|same weight again|same weight as before|keeping the weight"),
            (.last, "the last one was actually|last was|that one was|the one before|previous one|scratch that|i mean|sorry it was"),
            (.added, "on the belt|on a belt|belt|with a belt|added weight|extra weight|vest|with a vest|with a plate|added|hanging"),
            (.reserve, "left|to spare|still in me|in me|in the bag|shy of failure"),
            (.reserveBefore, "could have done another|had another|had|could have got|i could have done|could still have done"),
            (.aMinute, "a minute|for a minute|a full minute"),
        ],
        "de": [
            (.target, "hoch auf|runter auf|rauf auf|erhöht auf|erhöhe auf|gesteigert auf|reduziert auf|hochgegangen auf|raufgegangen auf|runtergegangen auf|gewechselt auf|zurück auf"),
            (.onto, "auf|a"),
            (.single, "nur eine|nur einer|nur einen|eine einzige|ein einziger|einen einzigen|einzelne|einzelner"),
            (.kg, "kilo|kilos|kilogramm|kilogram"), (.unclearPound, "pfund"),
            (.reps, "wiederholung|wiederholungen|wdh|wdhs|wh|reps|rep|stück|stücke"), (.times, "mal|male"),
            (.before, "für|zu"), (.with, "mit|bei|je"),
            (.same, "das gleiche|das gleiche nochmal|nochmal das gleiche|das selbe|dasselbe|nochmal dasselbe|dasselbe nochmal|noch mal das gleiche|gleich|gleiche|genauso|nochmal|noch mal|noch einmal|nochmal so|wie eben|wie vorhin|wie davor|wie der letzte|noch so einer|wieder das gleiche|identisch|noch ein satz wie eben"),
            (.sameWeight, "gleiches gewicht|das gleiche gewicht|selbes gewicht|dasselbe gewicht|gewicht gleich|gewicht bleibt|mit dem gleichen gewicht|gleichem gewicht"),
            (.last, "der letzte|die letzte|das letzte|letzter satz|der letzte satz|beim letzten|im letzten satz|letzte|letzter|korrektur|ich meinte|ich meine|korrigiere|korrigiere auf|ändere auf"),
            (.was, "war|waren|es war|es waren|das war|das waren|sind es|es sind"), (.no, "nein|nee|ne|doch nicht"),
            (.more, "noch|noch weitere|weitere|mehr|schwerer"), (.plus, "plus|und nochmal plus|dazu"), (.less, "weniger|minus|leichter"),
            (.bodyweight, "körpergewicht|eigengewicht|mit körpergewicht|mit eigengewicht|ohne gewicht|ohne zusatzgewicht|nur körpergewicht"),
            (.rpe, "anstrengung"),
            (.reserve, "im tank|in reserve|in der reserve|reserve|wären noch gegangen|gingen noch|waren noch drin|wären noch drin gewesen|noch im tank|wdh in reserve|wiederholungen in reserve"),
            (.reserveBefore, "hätte noch"),
            (.warmup, "aufwärmsatz|aufwärmen|zum aufwärmen|warmup|warm up|aufwärmsatz mit"),
            (.seconds, "sekunde|sekunden|sek"), (.minutes, "minute|minuten|min"), (.metres, "meter|metern"),
            (.left, "links|auf links|linke seite"), (.right, "rechts|auf rechts|rechte seite"),
            (.sets, "sätze|sätzen"), (.or, "oder"), (.about, "vielleicht|ungefähr|etwa|circa|ca|rund"),
            (.name, "einarmiges|einarmiger|einbeinige|einbeiniges"),
            (.filler, "ich|hab|habe|geschafft|gemacht|gehalten|gedrückt|gezogen|gehoben|gebeugt|und|dann|jetzt|der|die|das|den|dem|es|satz|einen satz|ein satz|bitte|okay|ok|so|äh|ähm|gewicht|notiere|notier|trag ein|schreib|schreib auf|lang|heute|schwer|leicht|war schwer|war leicht|gut|insgesamt|neuer satz|nächster satz|nächster|von|pro|jede|jeweils|alle|also"),
            (.stop, "wie|was|wann|warum|wer|wo|soll|sollte|kann|könnte|nicht|kein|keine|nie|abbrechen|lösche|löschen|entferne|stopp|vor|uhr|stunde|stunden|prozent|euro|leute|morgen|gestern|woche|monat|wenn|bis|kilometer|kalorien|minuten pause|pause"),
            (.filler, "nur|aber|aber nur|diesmal|dieses mal|jetzt grad|grad|gerade|eben|genau|so das waren jetzt|noch dazu|sauber|saubere|ging|gingen|gegangen|ging gut|raus|rausgeholt|rausgekommen|geworden|waren jetzt|puh|ja|jo|ach|ach so|übrigens|dabei|damit|dran|drauf|hier|mal eben|fertig|durch|durchgehalten|ausgehalten|geschafft hab|weggedrückt|hochgekriegt|hochbekommen|bekommen|gekriegt|ganze|ganz|voll|volle|knapp|sauber geschafft|am ende|gesamt|rückgängig nicht|dann noch|im|beim|vom|aus|zum|sorry|entschuldigung|moment|eigentlich|tatsächlich|bin bei|bei mir|von mir|waren das|sich angefühlt|hat sich angefühlt|fühlte sich an|angefühlt|gefühlt"),
            (.plus, "draufgepackt|drauf gepackt|hochgegangen|erhöht um|erhöht|um|lege|leg|zugelegt|gesteigert|gesteigert um|raufgegangen|hoch um"),
            (.less, "runter|runtergegangen|reduziert|reduziert um|abgezogen|runter um|abgenommen"),
            (.more, "zusätzliche|zusätzlich|nochmal|noch mal|noch einmal|mehr als eben|mehr als vorhin|mehr drauf|drauf mehr"),
            (.same, "nochmal genau das gleiche|genau das gleiche|genau das gleiche nochmal|genau dasselbe|exakt das gleiche|exakt gleich|genau gleich|selbe nochmal|das gleiche wie eben|das gleiche wie vorhin|wie der letzte satz|gleicher satz|gleicher satz nochmal|wieder so|wieder genauso|dito|wie gehabt|unverändert"),
            (.sameWeight, "mit gleichem gewicht|selbes gewicht wie eben|gleiches gewicht wie eben|gewicht unverändert|mit demselben gewicht|mit dem selben gewicht|das selbe gewicht"),
            (.last, "der davor|satz davor|vorheriger satz|der vorige|voriger satz|beim letzten satz|beim letzten mal|der eben|der satz eben|den letzten|letzten satz|den letzten satz|falsch|stimmt nicht"),
            (.added, "zusatzgewicht|mit zusatzgewicht|zusätzlichem gewicht|am gürtel|gürtel|mit gürtel|mit weste|weste|gewichtsweste|angehängt|extra gewicht|zusatz"),
            (.reserve, "wäre noch gegangen|wäre noch drin gewesen|war noch drin|wären drin gewesen|waren noch im tank|noch übrig|übrig|hätte ich noch geschafft|hätten noch gepasst|hätte noch gepasst|hätt ich noch geschafft|hätt ich noch gehabt|hätte ich noch gehabt|noch drin|bis zum versagen|vor dem versagen|luft"),
            (.reserveBefore, "hätte ich noch|hätt ich noch|ich hätte noch|hatte noch|ich hatte noch"),
            (.aMinute, "minutenlang"),
        ],
        "es": [
            (.less, "más ligero|más ligera|menos peso"),
            (.more, "más pesado|más peso|más pesada"),
            (.target, "subí a|he subido a|subido a|le he subido a|subiendo a|sube a|bajé a|he bajado a|bajado a|le he bajado a|bajando a|baja a|pasé a|he pasado a|vuelvo a"),
            (.onto, "a"),
            (.single, "solo una|sólo una|una sola|solamente una"),
            (.kg, "kilo|kilos|kilogramo|kilogramos"), (.lb, "libra|libras"),
            (.reps, "repetición|repeticiones|rep|reps|repes"), (.times, "veces|vez"), (.before, "por|para"), (.with, "con"),
            (.same, "lo mismo|lo mismo otra vez|otra vez lo mismo|otra vez|igual|igual que antes|igual que la última|repite|repetir|otra igual|una más igual|de nuevo|lo mismo de antes"),
            (.sameWeight, "mismo peso|el mismo peso|con el mismo peso|igual peso"),
            (.last, "la última|la última serie|el último|la última vez|la anterior|corrección|corrige|corrige a|quise decir"),
            (.was, "fue|fueron|era|eran|han sido|ha sido|son"), (.no, "no"),
            (.more, "más|otras|otros"), (.plus, "sube|suma|añade"), (.less, "menos|baja|quita"),
            (.bodyweight, "peso corporal|con peso corporal|con el peso corporal|sin peso|sin lastre|peso del cuerpo|solo peso corporal"),
            (.rpe, "esfuerzo"),
            (.reserve, "en reserva|en la reserva|en recámara|en la recámara|repeticiones en reserva|de reserva"),
            (.reserveBefore, "podría haber hecho|me quedaban"),
            (.warmup, "calentamiento|serie de calentamiento|de calentamiento|calentando"),
            (.seconds, "segundo|segundos|seg"), (.minutes, "minuto|minutos|min"), (.metres, "metro|metros"),
            (.left, "izquierda|a la izquierda|con la izquierda|izquierdo"), (.right, "derecha|a la derecha|con la derecha|derecho"),
            (.sets, "series"), (.or, "o"), (.about, "quizás|quizá|unos|unas|más o menos|aproximadamente"), (.name, "a un brazo|con un brazo|a una pierna|a una mano"),
            (.filler, "he hecho|hice|hago|he|hecho|he levantado|levanté|y|entonces|ahora|la|el|las|los|una serie de|serie|serie de|serie con|por favor|vale|aguanté|aguantando|aguante|peso|cada|de|hoy|apunta|anota|registra|fácil|difícil|duro|bien|en total|nueva serie|siguiente|siguiente serie|un total de|me salieron"),
            (.stop, "cómo|qué|cuándo|cuánto|cuántos|cuántas|por qué|quién|dónde|debería|puedo|nunca|ni|cancela|borra|elimina|para el|hora|horas|por ciento|euros|personas|mañana|ayer|semana|mes|si|hasta|kilómetros|calorías|no lo|no la|tren"),
            (.filler, "sacado|he sacado|saqué|saco|salido|han salido|me han salido|me salieron|salieron|me salió|vale|pues|bueno|a ver|esta vez|solo|sólo|pero|pero solo|pero con|perdona|perdón|en realidad|de verdad|esa|ese|esta|este|esto|esa ha sido|ha sido|ha sido un|un|una|uno de|que|me|le|le he|se|creo|creo que|sí|ya|ya está|terminado|acabo de hacer|acabo|acabado|he aguantado|he hecho unas|limpias|buenas|completas|completa|como|como un|me ha parecido|han caído|cayeron|al final|total|venga|en|del|al|conseguido|he conseguido|logré|metido|he metido|he puesto|puse|movido|tirado|empujado|encima|barra|también"),
            (.plus, "subido|he subido|le he subido|subí|subiendo|añadido|he añadido|sumado|aumentado|aumenta|metiendo|puse más"),
            (.less, "bajado|he bajado|le he bajado|bajé|bajando|quitado|he quitado|le he quitado|quité|reducido"),
            (.same, "exactamente igual|exactamente lo mismo|lo mismo que antes|lo mismo que la última|igualito|idéntico|idéntica|otra vez igual|la misma|la misma otra vez|como la anterior|como la última|como antes|misma serie|la misma serie|otra más igual|calcado|calcada"),
            (.sameWeight, "con mismo peso|el peso igual|peso igual|sin cambiar el peso|con el peso de antes|al mismo peso"),
            (.last, "la de antes|la última serie fueron|en la última|en la última serie|me equivoqué|me he equivocado|rectifico|perdona la última|la serie anterior|la pasada"),
            (.added, "de lastre|lastre|con lastre|en el cinturón|cinturón|colgando|colgados|chaleco|con chaleco|extra"),
            (.reserve, "me quedaban|más podía|más en el depósito|en el tanque|en el depósito|más me salían|para el fallo|del fallo|de margen|me sobraban|más habrían salido"),
            (.reserveBefore, "me sobraban|me quedaba|me quedaban|podía haber hecho|podría haber hecho|habría podido hacer|me guardé|podía hacer"),
            (.aMinute, "un minuto entero"),
        ],
        "fr": [
            (.less, "plus léger"),
            (.more, "plus lourd"),
            (.target, "monté à|montée à|je suis monté à|je suis montée à|je monte à|descendu à|descendue à|je suis descendu à|je suis descendue à|redescendu à|je descends à|passé à|je suis passé à|je suis passée à|je passe à|augmenté à|baissé à|réduit à|jusqu à"),
            (.onto, "à"),
            (.single, "une seule|juste une|seulement une"),
            (.kg, "kilo|kilos|kilogramme|kilogrammes"), (.unclearPound, "livre|livres"),
            (.reps, "répétition|répétitions|rep|reps|répets"), (.times, "fois"), (.before, "pour|sur"), (.with, "avec"),
            (.same, "pareil|la même chose|la même|même chose|idem|encore pareil|encore la même chose|encore une fois|comme avant|comme la dernière|on refait|je refais|le même|identique|même série"),
            (.sameWeight, "même poids|le même poids|au même poids|avec le même poids|même charge"),
            (.last, "la dernière|la dernière série|le dernier|correction|corrige|je voulais dire|la précédente"),
            (.was, "c était|était|étaient|c étaient|il y en avait|j en ai fait"), (.no, "non"),
            (.more, "encore|de plus|en plus|supplémentaires|autres"), (.plus, "plus|ajoute|rajoute"), (.less, "moins|de moins|en moins|enlève"),
            (.bodyweight, "poids du corps|au poids du corps|poids de corps|au poids de corps|sans poids|sans charge|sans lest"),
            (.rpe, "effort"),
            (.reserve, "en réserve|de réserve|répétitions en réserve|sous la pédale"), (.reserveBefore, "j aurais pu en faire|j aurais pu faire"),
            (.warmup, "échauffement|série d échauffement|en échauffement|pour l échauffement"),
            (.seconds, "seconde|secondes|sec"), (.minutes, "minute|minutes|min"), (.metres, "mètre|mètres"),
            (.left, "gauche|à gauche|côté gauche"), (.right, "droite|à droite|côté droit"),
            (.sets, "séries"), (.or, "ou"), (.about, "peut être|environ|à peu près"), (.name, "à un bras|à une main|à une jambe"),
            (.filler, "j ai fait|j ai|j|ai|fait|je|tenu|j ai tenu|soulevé|puis|et|maintenant|la|le|les|une série de|série de|série|s il te plaît|ok|d accord|poids|chaque|de|du|d|aujourd hui|note|noter|facile|dur|difficile|bien|au total|nouvelle série|prochaine|poussé"),
            (.stop, "combien|comment|quoi|quand|pourquoi|qui|où|est ce que|dois|devrais|puis je|ne|pas|jamais|annule|supprime|efface|heure|heures|pour cent|euros|personnes|demain|hier|semaine|mois|si|jusqu|kilomètres|calories|train|dans"),
            (.filler, "alors|alors là|là|bon|ben|euh|voilà|sur celle là|celle là|celle ci|cette fois|cette fois ci|en fait|juste|seulement|mais|mais seulement|mais juste|c est|ça|ça fait|ça a fait|j en ai|j en ai fait|en|que|sorti|sorties|j ai sorti|passé|passées|c est passé|réussi|j ai réussi|fini|terminé|propres|complètes|un|une|un petit|petites|bonnes|un gros|au final|finalement|allez|oui|ouais|pardon|désolé|désolée|je dirais|comme|genre|ressenti|on dirait|tiré|tirées|sur|sur la barre|barre|poussées|enchaîné|enchaînées|aussi|environ là|celui là|encore là|il|m|j|n|s|l|ai|a|suis|tenus|tenue|tenues"),
            (.plus, "monté de|je monte de|je suis monté de|je suis montée de|augmenté de|ajouté|j ai ajouté|j ai rajouté|rajouté|mis en plus|j ai mis en plus|montée de"),
            (.less, "descendu de|je suis descendu de|je suis descendue de|baissé de|enlevé|j ai enlevé|retiré|j ai retiré|réduit de"),
            (.more, "de plus que tout à l heure|en rab"),
            (.same, "pareil que la dernière fois|pareil que la dernière|pareil que tout à l heure|pareil qu avant|exactement pareil|exactement la même chose|la même qu avant|la même série|les mêmes|même chose qu avant|même chose que la dernière|la même encore|encore la même|rebelote|même topo|identique à la dernière|je recommence|une autre pareille"),
            (.sameWeight, "pareil en poids|poids pareil|le même poids qu avant|même poids qu avant|sans changer le poids|sans changer de poids|poids identique|même charge qu avant"),
            (.last, "la dernière fois|celle d avant|la série d avant|dernière série|sur la dernière|je me suis trompé|je me suis trompée|je corrige|erreur|dernière"),
            (.added, "à la ceinture|ceinture|avec ceinture|lest|de lest|avec lest|lesté de|lestée de|lesté|gilet|avec gilet|accroché|accrochés"),
            (.reserve, "sous le pied|en rab|dans le réservoir|de marge|il m en restait|avant l échec|de l échec"),
            (.reserveBefore, "il m en restait|il me restait|j en avais encore|j en gardais|j aurais pu en faire encore|il en restait|j avais encore"),
            (.aMinute, "une bonne minute"),
        ],
        "it": [
            (.less, "più leggero|più leggera"),
            (.more, "più pesante"),
            (.target, "salito a|salita a|sono salito a|sono salita a|sceso a|scesa a|sono sceso a|sono scesa a|passato a|passata a|sono passato a|sono passata a|aumentato a|ho aumentato a|abbassato a|ho abbassato a|fino a|arrivato a|sono arrivato a|sono arrivata a"),
            (.onto, "a"),
            (.single, "solo una|una sola|soltanto una|una soltanto"),
            (.kg, "chilo|chili|kilo|kili|chilogrammo|chilogrammi"), (.lb, "libbra|libbre"),
            (.reps, "ripetizione|ripetizioni|rep|reps"), (.times, "volte|volta"), (.before, "per|da"), (.with, "con"),
            (.same, "uguale|lo stesso|lo stesso di prima|come prima|di nuovo|ancora uguale|stessa cosa|la stessa cosa|ancora lo stesso|un altra uguale|ripeti|idem|come l ultima|uguale a prima"),
            (.sameWeight, "stesso peso|lo stesso peso|con lo stesso peso|peso uguale"),
            (.last, "l ultima|l ultima serie|ultima|ultima serie|l ultimo|quella di prima|correzione|correggi|volevo dire"),
            (.was, "era|erano|sono state|è stata|sono"), (.no, "no"),
            (.more, "altre|altri|ancora|in più|di più"), (.plus, "più|aggiungi|aumenta"), (.less, "meno|in meno|di meno|togli"),
            (.bodyweight, "corpo libero|a corpo libero|peso corporeo|con peso corporeo|senza peso|senza zavorra|senza pesi"),
            (.rpe, "sforzo"),
            (.reserve, "di riserva|in riserva|nel serbatoio|ripetizioni di riserva"), (.reserveBefore, "ne avrei fatte ancora|ne avevo ancora"),
            (.warmup, "riscaldamento|serie di riscaldamento|di riscaldamento"),
            (.seconds, "secondo|secondi|sec"), (.minutes, "minuto|minuti|min"), (.metres, "metro|metri"),
            (.left, "sinistra|a sinistra|sinistro"), (.right, "destra|a destra|destro"),
            (.sets, "serie"), (.or, "o|oppure"), (.about, "forse|circa"), (.name, "a un braccio|con un braccio|a una gamba"),
            (.filler, "ho fatto|ho|fatto|tenuto|ho tenuto|sollevato|e|poi|adesso|ora|la|il|le|i|una serie di|una serie da|per favore|ok|va bene|peso|ogni|di|oggi|segna|registra|facile|difficile|duro|bene|in totale|nuova serie|prossima|fatte|fatti"),
            (.stop, "quanto|quanti|quante|come|cosa|che|quando|perché|chi|dove|dovrei|posso|non|mai|annulla|cancella|elimina|ora esatta|ore|per cento|euro|persone|domani|ieri|settimana|mese|se|fino|chilometri|calorie|treno|tra|alle"),
            (.filler, "allora|ok allora|ne|ne ho fatte|ne ho fatti|e ne ho fatte|scusa|no scusa|scusate|però|ma|ma solo|solo|soltanto|stavolta|questa volta|quella|quello|questa|questo|un|una|uno|un po|direi|come|tipo|venute|mi sono venute|sono venute|uscite|sono uscite|mi sono uscite|chiuse|finito|finita|pulite|buone|complete|sì|ecco|vabbè|appena|ho appena fatto|alla fine|infine|totale|colpi|spinto|tirato|tirate|spinte|messo|ho messo|caricato|resistito|ho resistito|retto|ho retto|al|del|dello|della|sul|sulla|bilanciere|anche|c|ci|si|mi|l|in realtà|veramente"),
            (.plus, "ho aggiunto|aggiunto|aggiunti|sono salito di|sono salita di|salito di|salita di|alzato di|ho alzato di|aumentato|aumentato di|ho aumentato di|ho messo altri"),
            (.less, "ho tolto|tolto|tolti|sceso di|scesa di|sono sceso di|sono scesa di|abbassato di|ho abbassato di|calato di|ridotto di"),
            (.same, "uguale a prima identica|identica|identico|identica a prima|uguale identica|esattamente uguale|esattamente lo stesso|stessa serie|la stessa serie|stessa di prima|la stessa di prima|la stessa|come quella di prima|come sopra|come l ultima volta|ancora una uguale|un altra così|sempre uguale|pari pari|tale e quale"),
            (.sameWeight, "a parità di peso|peso invariato|stesso carico|con lo stesso carico|con stesso peso|peso di prima"),
            (.last, "la scorsa|la serie prima|quella prima|nell ultima|nell ultima serie|mi sono sbagliato|mi sono sbagliata|ho sbagliato|sbagliato|la precedente|precedente"),
            (.added, "di zavorra|zavorra|con zavorra|alla cintura|cintura|con la cintura|zavorrato|zavorrata|giubbotto|appesi|di sovraccarico|sovraccarico"),
            (.reserve, "nel serbatoio|di margine|al cedimento|dal cedimento|di scorta"),
            (.reserveBefore, "ne avevo ancora|ne potevo fare ancora|potevo farne ancora|potevo farne altre|me ne restavano|me ne rimanevano|ne avevo|ne avrei fatte altre|ne avrei fatta ancora"),
            (.stop, "oggi peso|peso oggi|mi peso"),
        ],
        "pt": [
            (.less, "mais leve"),
            (.more, "mais pesado"),
            (.target, "subi para|subi até|aumentei para|baixei para|desci para|reduzi para|passei para|voltei a|voltei aos"),
            (.onto, "a"),
            (.single, "só uma|uma só|apenas uma|somente uma"),
            (.kg, "quilo|quilos|kilo|kilos|quilograma|quilogramas"), (.lb, "libra|libras"),
            (.reps, "repetição|repetições|rep|reps"), (.times, "vezes|vez"), (.before, "por|para"), (.with, "com"),
            (.same, "igual|o mesmo|o mesmo outra vez|outra vez o mesmo|outra vez|a mesma coisa|igual à última|como antes|de novo|outra igual|repete|mais uma igual|igual à anterior"),
            (.sameWeight, "mesmo peso|o mesmo peso|com o mesmo peso|peso igual"),
            (.last, "a última|a última série|última|última série|o último|a anterior|correção|corrige|queria dizer"),
            (.was, "foi|foram|era|eram|são"), (.no, "não"),
            (.more, "mais|a mais|outras"), (.plus, "soma|acrescenta|aumenta"), (.less, "menos|a menos|tira"),
            (.bodyweight, "peso corporal|com peso corporal|peso do corpo|com o peso do corpo|sem peso|sem carga|sem lastro"),
            (.rpe, "esforço"),
            (.reserve, "em reserva|de reserva|na reserva|repetições em reserva"), (.reserveBefore, "podia ter feito|ainda conseguia"),
            (.warmup, "aquecimento|série de aquecimento|de aquecimento"),
            (.seconds, "segundo|segundos|seg"), (.minutes, "minuto|minutos|min"), (.metres, "metro|metros"),
            (.left, "esquerda|à esquerda|esquerdo"), (.right, "direita|à direita|direito"),
            (.sets, "séries"), (.or, "ou"), (.about, "talvez|cerca de|mais ou menos"), (.name, "a um braço|com um braço|a uma perna|unilateral"),
            (.filler, "fiz|eu fiz|eu|aguentei|segurei|levantei|e|depois|agora|o|os|as|uma série de|série de|série|por favor|ok|está bem|peso|cada|de|hoje|regista|anota|fácil|difícil|pesado|bem|no total|nova série|próxima|feito|feitas"),
            (.stop, "quanto|quantos|quantas|como|que|quando|porque|porquê|quem|onde|devia|posso|nunca|cancela|apaga|elimina|hora|horas|por cento|euros|pessoas|amanhã|ontem|semana|mês|se|até|quilómetros|calorias|comboio|daqui|às"),
            (.filler, "pronto|então|bom|olha|afinal|só|só com|mas|mas só|desta vez|essa|esse|esta|este|isto|essa foi|um|uma|meti|saíram|saiu|sairam me|saíram me|me|deu|deram|consegui|conseguidas|limpas|boas|completas|completa|acabei|acabei de fazer|acabado|terminei|acho|acho que|sim|já|já está|desculpa|na verdade|no fim|total|tipo|como|como um|senti|pareceu|pareceu me|pus|puxei|empurrei|aguentados|aguentar|em|na|no|do|da|à|ao|também|barra|na barra|que|se|lá|peguei em|cá|prontos|mesmo|mesmo assim"),
            (.plus, "meti mais|pus mais|subi|aumentei|acrescentei|adicionei|juntei|subi mais"),
            (.less, "baixei|tirei|reduzi|desci|retirei"),
            (.same, "igualzinho|igualzinho outra vez|igualzinha|exatamente igual|exatamente o mesmo|igual outra vez|igual ao anterior|a mesma|a mesma outra vez|a mesma série|mesma série|mesma coisa|o mesmo que antes|como a última|como a anterior|idêntica|idêntico|tal e qual|outra vez igual|mais uma vez igual|repito|mais do mesmo"),
            (.sameWeight, "com mesmo peso|peso igual ao anterior|sem mudar o peso|mesma carga|com a mesma carga|a mesma carga|ao mesmo peso"),
            (.last, "a de antes|a série anterior|na última|na última série|enganei me|corrijo|a outra|a série passada"),
            (.added, "à cintura|cinto|no cinto|com cinto|lastro|de lastro|com lastro|colete|com colete|pendurados|extra"),
            (.reserve, "no depósito|no tanque|de margem|para a falha|da falha|de sobra"),
            (.reserveBefore, "ainda me sobravam|sobravam me|me sobravam|ainda tinha|ainda dava para|ainda dava|ainda fazia|podia fazer mais|restavam me"),
            (.aMinute, "um minuto inteiro"),
        ],
        "pl": [
            (.less, "lżej|lżejsze"),
            (.target, "do|zszedłem do|zeszłam do|zszedłem na|zeszłam na|wszedłem na|weszłam na|zwiększyłem do|zwiększyłam do|zmniejszyłem do|zmniejszyłam do|doszedłem do|doszłam do|przeszedłem na|przeszłam na|podniosłem do|podniosłam do|dołożyłem do|dołożyłam do"),
            (.single, "tylko jedno|tylko raz|jeden raz|jedno powtórzenie|tylko jeden raz"),
            (.reps, "powtórka|powtórki|powtórek|powtórkami"),
            (.added, "dociążenia|dociążenie|z dociążeniem|dociążeniem|doczepione"),
            (.kg, "kilo|kila|kilogram|kilogramy|kilogramów|kilogramów|kilogramach|kilogramami|kilosy"), (.lb, "funt|funty|funtów"),
            (.reps, "powtórzenie|powtórzenia|powtórzeń|powt|reps"), (.times, "raz|razy"), (.before, "na|po"), (.with, "z|ze|przy"),
            (.same, "to samo|jeszcze raz to samo|jeszcze raz|tak samo|to samo co wcześniej|jak poprzednio|jak wcześniej|powtórz|znowu to samo|znowu|bez zmian|identycznie"),
            (.sameWeight, "ten sam ciężar|tym samym ciężarem|z tym samym ciężarem|ta sama waga|to samo obciążenie|ciężar bez zmian"),
            (.last, "ostatnia|ostatnia seria|ostatnia to|w ostatniej|w ostatniej serii|poprzednia|poprzednia seria|poprawka|popraw|popraw na|ostatni|ostatnie|miało być"),
            (.was, "było|była|były|to było|to były|to była"), (.no, "nie"),
            (.more, "jeszcze|więcej|kolejne|kolejnych"), (.plus, "plus|dodaj|dołóż"), (.less, "mniej|minus|odejmij"),
            (.bodyweight, "masa ciała|z masą ciała|ciężar ciała|z ciężarem ciała|bez obciążenia|bez ciężaru|własny ciężar"),
            (.rpe, "wysiłek"),
            (.reserve, "w zapasie|zapasu|w rezerwie|powtórzenia w zapasie"), (.reserveBefore, "mógłbym jeszcze|mogłabym jeszcze"),
            (.warmup, "rozgrzewka|seria rozgrzewkowa|na rozgrzewkę|rozgrzewkowa|w rozgrzewce"),
            (.seconds, "sekunda|sekundy|sekund|sek|sekundę"), (.minutes, "minuty|minut|min"), (.aMinute, "minutę|minuta"), (.metres, "metr|metry|metrów"),
            (.left, "lewa|lewą|na lewą|lewa strona|lewej"), (.right, "prawa|prawą|na prawą|prawa strona|prawej"),
            (.sets, "serie|serii|serie po"), (.or, "albo|lub|czy"), (.about, "może|około|jakieś"), (.name, "jednorącz|jednonóż|jedną ręką|na jednej nodze"),
            (.filler, "zrobiłem|zrobiłam|zrobione|trzymałem|trzymałam|podniosłem|podniosłam|wycisnąłem|wycisnęłam|i|a|teraz|potem|seria|seria po|proszę|ok|dobra|ciężar|każda|dziś|dzisiaj|zapisz|lekko|ciężko|dobrze|razem|nowa seria|następna|ze mnie|udało się"),
            (.stop, "ile|jak|co|kiedy|dlaczego|kto|gdzie|powinienem|powinnam|mogę|nigdy|anuluj|usuń|skasuj|godzina|godziny|godzin|procent|złotych|osób|jutro|wczoraj|tydzień|tygodniu|miesiąc|jeśli|kilometrów|kalorii|pociąg|za|o"),
            (.filler, "dobra|weszło|weszły|poszło|poszły|no|to|no to|tym razem|tylko|ale|ale tylko|miałem|miałam|zrobiłem tylko|udało mi się|wyszło|wyszły|właśnie|właściwie|jednak|ok to|tak|sorry|przepraszam|chyba|jakby|czułem|czułam|czuć|wytrzymałem|wytrzymałam|wytrzymane|utrzymałem|utrzymałam|czyste|czystych|pełne|pełnych|dobre|dobrych|skończone|zrobione już|na koniec|się|był|to był|to była|jak|w|we|ta|ten|tej|tę|tą|sztanga|na sztandze|założyłem|założyłam|dźwignąłem|dźwignęłam|i zrobiłem|i zrobiłam|pociągnąłem|pociągnęłam|też"),
            (.plus, "dołożyłem|dołożyłam|dodałem|dodałam|dorzuciłem|dorzuciłam|zwiększyłem o|zwiększyłam o|podniosłem o|podniosłam o|w górę o|o"),
            (.less, "zdjąłem|zdjęłam|odjąłem|odjęłam|zmniejszyłem o|zmniejszyłam o|zszedłem o|zeszłam o|lżej o|w dół o"),
            (.more, "cięższe|więcej niż przed chwilą|ciężej"),
            (.same, "to samo co przed chwilą|to samo co ostatnio|dokładnie to samo|identyczna|identyczna seria|taka sama|taka sama seria|jak przed chwilą|jak ostatnio|to samo jeszcze raz|znów to samo|znów|powtórka|tyle samo|bez zmian jeszcze raz|ta sama seria"),
            (.sameWeight, "tym samym ciężarem co wcześniej|ciężar ten sam|ten sam ciężar co wcześniej|to samo obciążenie co wcześniej|przy tym samym ciężarze|na tym samym ciężarze"),
            (.last, "w poprzedniej|w poprzedniej serii|pomyliłem się|pomyliłam się|pomyłka|błąd|ostatnia seria to|ta ostatnia|ostatnio było"),
            (.added, "z obciążeniem|obciążenie|obciążenia|na pasie|przy pasie|pas|z pasem|kamizelka|w kamizelce|dodatkowego ciężaru|dodatkowe"),
            (.reserve, "w baku|mógłbym zrobić|mogłabym zrobić|jeszcze bym zrobił|jeszcze bym zrobiła|do upadku|zostały w zapasie|zostało"),
            (.reserveBefore, "zostało mi|zostały mi|zrobiłbym jeszcze|zrobiłabym jeszcze|dałbym radę jeszcze|dałabym radę jeszcze"),
            (.aMinute, "przez minutę|całą minutę"),
        ],
        "ru": [
            (.target, "до|поднял до|подняла до|поднялся до|поднялась до|увеличил до|увеличила до|снизил до|снизила до|уменьшил до|уменьшила до|опустил до|опустила до|спустился до|спустилась до|сбросил до|сбросила до|перешёл на|перешла на|дошёл до|дошла до"),
            (.single, "только один|один раз|всего один|только один раз"),
            (.kg, "кг|кило|килограмм|килограмма|килограммов|килограммах|кила"), (.lb, "фунт|фунта|фунтов"),
            (.reps, "повторение|повторения|повторений|повтор|повтора|повторов|повт"), (.times, "раз|раза"), (.before, "на"), (.with, "с|со|по|при"),
            (.same, "то же самое|тоже самое|ещё раз то же самое|ещё раз|так же|также|как в прошлый раз|как раньше|повтори|снова то же|снова|опять то же самое|без изменений|столько же"),
            (.sameWeight, "тот же вес|с тем же весом|вес тот же|такой же вес|тем же весом"),
            (.last, "последний|последний подход|в последнем|в последнем подходе|последние|предыдущий|исправь|исправь на|поправка|прошлый подход|я имел в виду|я имела в виду"),
            (.was, "было|был|были|это было"), (.no, "нет"),
            (.more, "ещё|больше|тяжелее"), (.plus, "плюс|добавь|прибавь"), (.less, "меньше|минус|убавь|легче"),
            (.bodyweight, "свой вес|со своим весом|собственный вес|с собственным весом|без веса|без отягощения|вес тела"),
            (.rpe, "усилие"),
            (.reserve, "в запасе|в резерве|повтора в запасе|повторения в запасе|запаса"), (.reserveBefore, "мог бы ещё|могла бы ещё"),
            (.warmup, "разминка|разминочный|разминочный подход|на разминку|для разминки"),
            (.seconds, "секунда|секунды|секунд|секунду|сек"), (.minutes, "минуты|минут|мин"), (.aMinute, "минуту|минута"), (.metres, "метр|метра|метров"),
            (.left, "левая|левой|на левую|слева|левую"), (.right, "правая|правой|на правую|справа|правую"),
            (.sets, "подхода|подходов|сета|сетов|подходы"), (.or, "или"), (.about, "может быть|примерно|около"), (.name, "одной рукой|на одной ноге|одной ногой"),
            (.filler, "сделал|сделала|я сделал|я сделала|держал|держала|я|поднял|подняла|пожал|пожала|и|а|потом|теперь|сейчас|подход|сет|пожалуйста|ок|хорошо|вес|каждый|сегодня|запиши|легко|тяжело|всего|новый подход|следующий|получилось|это"),
            (.stop, "сколько|как|что|когда|почему|кто|где|нужно|могу|не|никогда|отмени|удали|сотри|час|часа|часов|процентов|рублей|человек|завтра|вчера|неделе|неделю|неделя|месяц|если|километров|калорий|поезд|через|в"),
            (.filler, "так|ну|вот|ой|ох|только|но|но только|в этот раз|на этот раз|всего лишь|вышло|вышла|вышли|получилась|получились|смог|смогла|осилил|осилила|выжал|выжала|потянул|потянула|закончил|закончила|готово|чисто|чистых|полных|да|извини|извините|вообще то|на самом деле|наверное|кажется|как|будто|ощущалось|ощущение|простоял|простояла|продержался|продержалась|выстоял|выстояла|стоял|стояла|итого|в итоге|взял|взяла|поставил|поставила|сделано|раз пошло|тоже|у|меня|мне|мой|на штанге|штанга|эта|этот|эту|весом|с весом"),
            (.plus, "накинул|накинула|добавил|добавила|прибавил|прибавила|докинул|докинула|увеличил на|увеличила на|поднял на|подняла на"),
            (.less, "скинул|скинула|снял|сняла|убрал|убрала|сбросил|сбросила|уменьшил на|уменьшила на|опустил на"),
            (.more, "дополнительных|лишних|опять|снова ещё"),
            (.same, "точно так же|точно то же самое|всё то же самое|всё так же|такой же подход|такой же|как и раньше|как в прошлом|как только что|то же что и раньше|то же|повтор прошлого|повторил|повторила|один в один|аналогично|идентично"),
            (.sameWeight, "тот же самый вес|вес не менял|вес не меняла|вес прежний|с прежним весом|с тем же самым весом|при том же весе|на том же весе"),
            (.last, "в прошлом|в прошлом подходе|прошлый|в предыдущем|в предыдущем подходе|ошибся|ошиблась|ошибка|я ошибся|я ошиблась|не так"),
            (.rpe, "рпе|эр пи и|ар пи и|тяжесть"),
            (.rir, "рир"),
            (.added, "с блином|блин|блином|с отягощением|отягощение|отягощения|на поясе|с поясом|пояс|жилет|в жилете|дополнительного веса|доп веса"),
            (.reserve, "мог бы|могла бы|мог бы ещё|могла бы ещё|до отказа|оставалось|осталось|ещё мог бы|ещё могла бы|в баке"),
            (.reserveBefore, "оставалось ещё|осталось ещё|мог бы сделать ещё|могла бы сделать ещё|мог ещё|могла ещё"),
            (.aMinute, "целую минуту"),
        ],
        "zh": [
            (.target, "到|加到|加重到|增加到|升到|提高到|减到|減到|降到|减少到|減少到|减轻到|減輕到|换到|換到|换成|換成|改成|改到"),
            (.filler, "只|推起来|推起來|而已|只有|就|只做了|舉起來|举起来"),
            (.bodyweight, "自體重量|自体重量|徒手重量"),
            (.kg, "公斤|千克|公斤重"), (.lb, "磅|英镑|英磅"), (.unclearPound, "斤"),
            (.reps, "次|下|个|個|回"), (.times, "乘|乘以"), (.before, "做了|做|打"), (.with, "用|以|拿"),
            (.same, "一样|一樣|一样的|一樣的|再来一组一样的|再來一組一樣的|再来一组|再來一組|跟刚才一样|跟剛才一樣|跟上一组一样|跟上一組一樣|和上一组一样|和上一組一樣|同样|同樣|重复|重複|照旧|照舊|同上"),
            (.sameWeight, "重量不变|重量不變|同样重量|同樣重量|同样的重量|同樣的重量|重量一样|重量一樣|一样的重量|一樣的重量"),
            (.last, "上一组|上一組|刚才那组|剛才那組|上组|上組|最后一组|最後一組|改成|更正|更正为|更正為|我是说|我是說"),
            (.was, "是|其实是|其實是|应该是|應該是"), (.no, "不对|不對|不是|错了|錯了"),
            (.more, "再来|再來|再做|再|多"), (.plus, "加|加上|增加|加重"), (.less, "减|減|减少|減少|少|减轻|減輕"),
            (.bodyweight, "自重|徒手|体重|體重|无负重|無負重|不加重|不负重|不負重"),
            (.rpe, "强度|強度"), (.reserve, "次余力|次餘力|个余力|個餘力"),
            (.reserveBefore, "还能做|還能做|还可以做|還可以做|还剩|還剩|余力|餘力|预留|預留"),
            (.warmup, "热身|熱身|热身组|熱身組|暖身|暖身组|暖身組"),
            (.seconds, "秒|秒钟|秒鐘"), (.minutes, "分钟|分鐘|分"), (.metres, "米|公尺"),
            (.left, "左|左边|左邊|左手|左腿|左侧|左側"), (.right, "右|右边|右邊|右手|右腿|右侧|右側"),
            (.sets, "组|組"), (.or, "或|或者|还是|還是"), (.about, "大概|大约|大約|左右|差不多|可能"), (.name, "单臂|單臂|单腿|單腿|单手|單手"),
            (.filler, "我|了|我做了|的|一组|一組|这组|這組|这一组|這一組|坚持了|堅持了|坚持|堅持|撑了|撐了|撑|撐|举了|舉了|推了|拉了|蹲了|请记录|請記錄|记录|記錄|记一下|記一下|好|好的|然后|然後|现在|現在|今天|重量|总共|總共|每边|每邊|完成|完成了|很重|很轻|很輕|下一组|下一組"),
            (.stop, "多少|怎么|怎麼|什么|什麼|什么时候|什麼時候|为什么|為什麼|谁|誰|哪里|哪裡|吗|嗎|不要|别|別|不|没|沒|取消|删除|刪除|点|點|小时|小時|分钟后|分鐘後|后|後|百分之|人|明天|昨天|上周|上週|星期|月|如果|公里|卡路里|火车|火車"),
            (.filler, "刚才|剛才|刚刚|剛剛|刚|剛|欸|诶|嗯|呃|啊|喔|哦|啦|吧|呢|耶|这次|這次|只|只有|只做了|就|但|但是|不过|不過|其实|其實|推|拉|蹲|举|舉|抬|撐住|撑住|一下|力气|力氣|的力气|的力氣|感觉|感覺|觉得|覺得|算是|标准|標準|完整|搞定|结束|結束|最后|最後|在|有|了一组|了一組|那组|那組|杆|桿|能|挂|掛|腰上|也|都|再推|成功|又"),
            (.more, "重了|更重|重一点|重一點|又做了|再做了|又来|又來|又|再来了|再來了|再推|再拉|多做"),
            (.plus, "比刚刚多|比剛剛多|比刚才多|比剛才多|比上一组多|比上一組多|多加|加了|加到多|再加|又加|又加了|加重了|多"),
            (.less, "轻了|輕了|更轻|更輕|轻一点|輕一點|减了|減了|少了|降了|降"),
            (.same, "一模一样|一模一樣|跟刚才一模一样|跟剛才一模一樣|完全一样|完全一樣|跟上一组完全一样|跟上一組完全一樣|跟刚刚一样|跟剛剛一樣|同样的|同樣的|再一组一样的|再一組一樣的|照样|照樣|老样子|老樣子|同样再来|同樣再來|和刚才一样|和剛才一樣|再来一次|再來一次|一样再来一组|一樣再來一組"),
            (.sameWeight, "同重量|同样重|同樣重|重量没变|重量沒變|重量相同|不换重量|不換重量"),
            (.last, "上一次|刚那组|剛那組|刚刚那组|剛剛那組|前一组|前一組|更正一下|更正上一组|更正上一組|说错了|說錯了|讲错了|講錯了|记错了|記錯了|那组|那組"),
            (.added, "负重|負重|挂了|掛了|挂|掛|腰带|腰帶|腰上挂|腰上掛|负重带|負重帶|背心"),
            (.reserve, "的余力|的餘力|没力前|力竭前"),
            (.reserveBefore, "还能再做|還能再做|还能再来|還能再來|还能|還能|还可以再做|還可以再做|还剩下|還剩下|还有|還有|还差|還差|保留|可以再做"),
        ],
    ] as [String: [(SpokenSetWord, String)]]).reduce(into: [:]) { $0[$1.key] = SpokenText.Phrases(everywhere + SpokenSetClauseWords.rows($1.key) + $1.value) }
}
