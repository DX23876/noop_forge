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
    case same, sameWeight
    /// "the last one", and "was" or "correct".
    case last, was
    /// "no": a correction before a comma or "was", otherwise a refusal.
    case no
    case more, plus, less
    case bodyweight
    case rpe, rir
    /// "two in reserve" and, before the number, "could have done two".
    case reserve, reserveBefore
    case warmup
    case seconds, minutes, metres
    /// "a minute" said without a number.
    case aMinute
    case left, right
    case sets
    case or
    /// Part of an exercise's name although it holds a number ("one arm row").
    case name
    case filler
    /// A question, a refusal or another subject.
    case stop

    static func phrases(_ language: String) -> SpokenText.Phrases<SpokenSetWord> { tables[SpokenText.code(language)] ?? tables["en"]! }

    private static let everywhere: [(SpokenSetWord, String)] = [
        (.kg, "kg|kgs|kgx"), (.lb, "lb|lbs|lbx"), (.rpe, "rpe|r p e"), (.rir, "rir|r i r"), (.times, "x"),
    ]

    private static let tables: [String: SpokenText.Phrases<SpokenSetWord>] = [
        "en": [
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
            (.sets, "sets"), (.or, "or|maybe|about|around|roughly"), (.name, "one arm|one leg|one armed|one legged|single arm|single leg"),
            (.filler, "i|did|have|just|now|then|and|with a|the|a|an|it|that|of|set|a set of|set of|this|this one|got|managed|done|lifted|pressed|pulled|squatted|log|please|okay|ok|so|um|uh|weight|each|held|hold|held it|held it for|for a|today|easy|hard|heavy|was hard|was easy|felt good|good|on|to|my|in total|new set|next set|next|next one|all"),
            (.stop, "how|what|when|why|who|where|should|could|would|can|will|did i|do not|don t|didn t|not|never|cancel|delete|remove|skip|stop|minutes ago|hours|hour|percent|dollars|people|tomorrow|yesterday|week|month|if|until|miles|calories"),
        ],
        "de": [
            (.kg, "kilo|kilos|kilogramm|kilogram"), (.unclearPound, "pfund"),
            (.reps, "wiederholung|wiederholungen|wdh|wdhs|wh|reps|rep|stück|stücke"), (.times, "mal|male"),
            (.before, "für|zu"), (.with, "mit|bei|auf|a|je"),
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
            (.sets, "sätze|sätzen"), (.or, "oder|vielleicht|ungefähr|etwa|circa|ca|rund"),
            (.name, "einarmiges|einarmiger|einbeinige|einbeiniges"),
            (.filler, "ich|hab|habe|geschafft|gemacht|gehalten|gedrückt|gezogen|gehoben|gebeugt|und|dann|jetzt|der|die|das|den|dem|es|satz|einen satz|ein satz|bitte|okay|ok|so|äh|ähm|gewicht|notiere|notier|trag ein|schreib|schreib auf|lang|heute|schwer|leicht|war schwer|war leicht|gut|insgesamt|neuer satz|nächster satz|nächster|von|pro|jede|jeweils|alle|also"),
            (.stop, "wie|was|wann|warum|wer|wo|soll|sollte|kann|könnte|nicht|kein|keine|nie|abbrechen|lösche|löschen|entferne|stopp|vor|uhr|stunde|stunden|prozent|euro|leute|morgen|gestern|woche|monat|wenn|bis|kilometer|kalorien|minuten pause|pause"),
        ],
        "es": [
            (.kg, "kilo|kilos|kilogramo|kilogramos"), (.lb, "libra|libras"),
            (.reps, "repetición|repeticiones|rep|reps|repes"), (.times, "veces|vez"), (.before, "por|para"), (.with, "con|a"),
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
            (.sets, "series"), (.or, "o|quizás|quizá|unos|unas|más o menos|aproximadamente|casi"), (.name, "a un brazo|con un brazo|a una pierna|a una mano"),
            (.filler, "he hecho|hice|hago|he|hecho|he levantado|levanté|y|entonces|ahora|la|el|las|los|una serie de|serie|serie de|serie con|por favor|vale|aguanté|aguantando|aguante|peso|cada|de|hoy|apunta|anota|registra|fácil|difícil|duro|bien|en total|nueva serie|siguiente|siguiente serie|un total de|me salieron"),
            (.stop, "cómo|qué|cuándo|cuánto|cuántos|cuántas|por qué|quién|dónde|debería|puedo|nunca|ni|cancela|borra|elimina|para el|hora|horas|por ciento|euros|personas|mañana|ayer|semana|mes|si|hasta|kilómetros|calorías|no lo|no la|tren"),
        ],
        "fr": [
            (.kg, "kilo|kilos|kilogramme|kilogrammes"), (.unclearPound, "livre|livres"),
            (.reps, "répétition|répétitions|rep|reps|répets"), (.times, "fois"), (.before, "pour|sur"), (.with, "à|avec"),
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
            (.sets, "séries"), (.or, "ou|peut être|environ|à peu près|presque"), (.name, "à un bras|à une main|à une jambe"),
            (.filler, "j ai fait|j ai|j|ai|fait|je|tenu|j ai tenu|soulevé|puis|et|maintenant|la|le|les|une série de|série de|série|s il te plaît|ok|d accord|poids|chaque|de|du|d|aujourd hui|note|noter|facile|dur|difficile|bien|au total|nouvelle série|prochaine|poussé"),
            (.stop, "combien|comment|quoi|quand|pourquoi|qui|où|est ce que|dois|devrais|puis je|ne|pas|jamais|annule|supprime|efface|heure|heures|pour cent|euros|personnes|demain|hier|semaine|mois|si|jusqu|kilomètres|calories|train|dans"),
        ],
        "it": [
            (.kg, "chilo|chili|kilo|kili|chilogrammo|chilogrammi"), (.lb, "libbra|libbre"),
            (.reps, "ripetizione|ripetizioni|rep|reps"), (.times, "volte|volta"), (.before, "per|da"), (.with, "con|a"),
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
            (.sets, "serie"), (.or, "o|oppure|forse|circa|quasi"), (.name, "a un braccio|con un braccio|a una gamba"),
            (.filler, "ho fatto|ho|fatto|tenuto|ho tenuto|sollevato|e|poi|adesso|ora|la|il|le|i|una serie di|una serie da|per favore|ok|va bene|peso|ogni|di|oggi|segna|registra|facile|difficile|duro|bene|in totale|nuova serie|prossima|fatte|fatti"),
            (.stop, "quanto|quanti|quante|come|cosa|che|quando|perché|chi|dove|dovrei|posso|non|mai|annulla|cancella|elimina|ora esatta|ore|per cento|euro|persone|domani|ieri|settimana|mese|se|fino|chilometri|calorie|treno|tra|alle"),
        ],
        "pt": [
            (.kg, "quilo|quilos|kilo|kilos|quilograma|quilogramas"), (.lb, "libra|libras"),
            (.reps, "repetição|repetições|rep|reps"), (.times, "vezes|vez"), (.before, "por|para"), (.with, "com|a"),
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
            (.sets, "séries"), (.or, "ou|talvez|cerca|cerca de|quase|mais ou menos"), (.name, "a um braço|com um braço|a uma perna|unilateral"),
            (.filler, "fiz|eu fiz|eu|aguentei|segurei|levantei|e|depois|agora|o|os|as|uma série de|série de|série|por favor|ok|está bem|peso|cada|de|hoje|regista|anota|fácil|difícil|pesado|bem|no total|nova série|próxima|feito|feitas"),
            (.stop, "quanto|quantos|quantas|como|que|quando|porque|porquê|quem|onde|devia|posso|nunca|cancela|apaga|elimina|hora|horas|por cento|euros|pessoas|amanhã|ontem|semana|mês|se|até|quilómetros|calorias|comboio|daqui|às"),
        ],
        "pl": [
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
            (.sets, "serie|serii|serie po"), (.or, "albo|lub|czy|może|około|jakieś|prawie"), (.name, "jednorącz|jednonóż|jedną ręką|na jednej nodze"),
            (.filler, "zrobiłem|zrobiłam|zrobione|trzymałem|trzymałam|podniosłem|podniosłam|wycisnąłem|wycisnęłam|i|a|teraz|potem|seria|seria po|proszę|ok|dobra|ciężar|każda|dziś|dzisiaj|zapisz|lekko|ciężko|dobrze|razem|nowa seria|następna|ze mnie|udało się"),
            (.stop, "ile|jak|co|kiedy|dlaczego|kto|gdzie|powinienem|powinnam|mogę|nigdy|anuluj|usuń|skasuj|godzina|godziny|godzin|procent|złotych|osób|jutro|wczoraj|tydzień|tygodniu|miesiąc|jeśli|do|kilometrów|kalorii|pociąg|za|o"),
        ],
        "ru": [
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
            (.sets, "подхода|подходов|сета|сетов|подходы"), (.or, "или|может|может быть|примерно|около|почти"), (.name, "одной рукой|на одной ноге|одной ногой"),
            (.filler, "сделал|сделала|я сделал|я сделала|держал|держала|я|поднял|подняла|пожал|пожала|и|а|потом|теперь|сейчас|подход|сет|пожалуйста|ок|хорошо|вес|каждый|сегодня|запиши|легко|тяжело|всего|новый подход|следующий|получилось|это"),
            (.stop, "сколько|как|что|когда|почему|кто|где|нужно|могу|не|никогда|отмени|удали|сотри|час|часа|часов|процентов|рублей|человек|завтра|вчера|неделе|неделю|неделя|месяц|если|до|километров|калорий|поезд|через|в"),
        ],
        "zh": [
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
            (.sets, "组|組"), (.or, "或|或者|还是|還是|大概|大约|大約|左右|差不多|可能"), (.name, "单臂|單臂|单腿|單腿|单手|單手"),
            (.filler, "我|了|我做了|的|一组|一組|这组|這組|这一组|這一組|坚持了|堅持了|坚持|堅持|撑了|撐了|撑|撐|举了|舉了|推了|拉了|蹲了|请记录|請記錄|记录|記錄|记一下|記一下|好|好的|然后|然後|现在|現在|今天|重量|总共|總共|每边|每邊|完成|完成了|很重|很轻|很輕|下一组|下一組"),
            (.stop, "多少|怎么|怎麼|什么|什麼|什么时候|什麼時候|为什么|為什麼|谁|誰|哪里|哪裡|吗|嗎|不要|别|別|不|没|沒|取消|删除|刪除|点|點|小时|小時|分钟后|分鐘後|后|後|百分之|人|明天|昨天|上周|上週|星期|月|如果|公里|卡路里|火车|火車"),
        ],
    ].mapValues { SpokenText.Phrases(everywhere + $0) }
}
