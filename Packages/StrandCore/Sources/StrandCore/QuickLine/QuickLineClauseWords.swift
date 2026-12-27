import Foundation

// i18n: table

/// Words that tell what a stretch of a line is about: a plan, somebody else, a correction, another reading of a value.
/// They come before the other words of a language, so a phrase named here means this. Read by `QuickLineClauses`.
extension QuickWord {
    /// English, German, Spanish, French, Italian, Portuguese, Polish, Russian, Chinese.
    static let clauseRows: [(QuickWord, [String])] = [
        // Plans and what nearly was.
        (.stop, [
            "was supposed to|supposed to|was going to|was gonna|meant to|wanted to|i wanted to|planned to|planned on|was planning to|had planned|nearly had|almost had|nearly drank|almost drank|nearly ate|almost ate|nearly went|almost went|nearly took|almost took|was about to|should have|didn t make it to|doctor wants|my doctor wants",
            "wollte|wollte eigentlich|wollte heute|eigentlich wollte ich|ich wollte|hätte fast|fast hätte|hätte beinahe|beinahe hätte|sollte eigentlich|sollte ich eigentlich|geplant war|geplant waren|hatte vor|der arzt will|mein arzt will|der arzt sagt",
            "iba a|me iba a|quería|yo quería|tenía que|tenía pensado|pensaba|casi me tomo|casi me como|casi bebo|por poco me|estuve a punto de|el médico quiere|tenía previsto",
            "j ai failli|failli|je voulais|je devais|j avais prévu|j étais censé|j étais censée|j allais|était prévu|le médecin veut|mon médecin veut",
            "volevo|dovevo|avevo in programma|stavo per|per poco non|quasi quasi|avrei dovuto|il medico vuole|avevo intenzione di",
            "era para|queria|ia para|ia fazer|devia ter|estive quase a|quase que|quase bebi|quase comi|tinha planeado|estava para|o médico quer|estive para",
            "miałem iść|miałam iść|miałem zrobić|miałam zrobić|miałem biegać|miałam biegać|chciałem|chciałam|planowałem|planowałam|o mało co|o mało nie|omal nie|prawie wypiłem|prawie wypiłam|prawie zjadłem|prawie zjadłam|lekarz chce|miało być|miał być|miała być",
            "чуть не|чуть было не|едва не|хотел|хотела|собирался|собиралась|планировал|планировала|должен был|должна была|думал|думала|врач хочет|почти выпил|почти выпила",
            "本来想|本來想|本来要|本來要|本来打算|本來打算|原本要|原本想|原本打算|原计划|原計劃|打算|差点|差點|差一点|差一點|险些|險些|医生要我|醫生要我|医生说|醫生說|应该要|應該要|本来应该|本來應該",
        ]),
        (.insteadOf, ["instead of|rather than", "statt|anstatt|anstelle von", "en vez de|en lugar de", "au lieu de|au lieu d|à la place de", "invece di|al posto di|anziché", "em vez de|em lugar de", "zamiast", "вместо", "而不是|代替"]),
        (.almost, ["almost|nearly", "fast|beinahe", "casi", "presque|quasiment", "quasi", "quase", "prawie|niemal", "почти", "快要|几乎|幾乎"]),
        // Somebody else.
        (.other, [
            "my wife|my husband|hubby|my hubby|wifey|my mum|my mom|my mother|my dad|my father|my brother|my sister|my son|my daughter|my kid|my kids|my boyfriend|my girlfriend|my partner|my friend|my mate|my buddy|my flatmate|my roommate|my neighbour|my neighbor|my colleague|my boss|my dog|my cat|the dog|the cat|the baby|my baby|my grandma|my grandpa|my gran|he|she|they|his|her|their",
            "meine frau|mein mann|meine mutter|mein vater|meine mama|mein papa|mein bruder|meine schwester|mein sohn|meine tochter|mein freund|meine freundin|mein kumpel|mein kollege|meine kollegin|mein partner|meine partnerin|mein hund|meine katze|der hund|die katze|das baby|mein mitbewohner|meine mitbewohnerin|meine oma|mein opa|er|er hat|sie hat|seine|meiner frau|meines mannes|meiner mutter|meines vaters",
            "mi mujer|mi marido|mi esposa|mi esposo|mi madre|mi padre|mi hermano|mi hermana|mi hijo|mi hija|mi novio|mi novia|mi amigo|mi amiga|mi compañero|mi compañera|mi perro|mi gato|mi pareja|mi abuela|mi abuelo|el perro|la de mi madre|el de mi madre|la de mi padre|la de mi mujer|la de mi marido|ella",
            "ma femme|mon mari|ma mère|mon père|mon frère|ma soeur|mon fils|ma fille|mon copain|ma copine|mon ami|mon amie|mon pote|mon conjoint|ma conjointe|mon chien|mon chat|le chien|mon collègue|ma collègue|celle de ma mère|celle de mon père|celle de ma femme|celle de mon mari|ma grand mère|mon grand père|il a|elle a|il|elle|lui",
            "mia moglie|mio marito|mia madre|mio padre|mia mamma|mio papà|mio fratello|mia sorella|mio figlio|mia figlia|il mio ragazzo|la mia ragazza|il mio amico|la mia amica|un amico|il mio compagno|la mia compagna|il mio cane|il mio gatto|mia nonna|mio nonno|quella di mia madre|quella di mio padre|quella di mia moglie|lui|lei",
            "a minha mulher|o meu marido|a minha mãe|o meu pai|o meu irmão|a minha irmã|o meu filho|a minha filha|o meu namorado|a minha namorada|o meu amigo|a minha amiga|o meu colega|a minha colega|o meu cão|o meu gato|a minha avó|o meu avô|a da minha mãe|a do meu pai|a da minha mulher|a do meu marido|o da minha mãe|o do meu pai|ele|ela",
            "żona|moja żona|mąż|mój mąż|mama|moja mama|tata|mój tata|brat|mój brat|siostra|moja siostra|syn|mój syn|córka|moja córka|mój chłopak|moja dziewczyna|kolega|mój kolega|koleżanka|moja koleżanka|kumpel|mój pies|mój kot|pies|babcia|dziadek|u mamy|u żony|u męża|u taty|on|ona",
            "жена|моя жена|у жены|муж|мой муж|у мужа|мама|моя мама|у мамы|папа|мой папа|у папы|отец|брат|мой брат|у брата|сестра|моя сестра|у сестры|сын|дочь|дочка|друг|мой друг|подруга|моя подруга|коллега|собака|моя собака|кот|бабушка|дедушка|парень|он|она|у него|у неё",
            "我老婆|老婆|我老公|老公|我妈|我媽|妈妈|媽媽|我爸|爸爸|我哥|我弟|我姐|我妹|哥哥|弟弟|姐姐|妹妹|朋友|我朋友|同事|我同事|儿子|兒子|女儿|女兒|男朋友|女朋友|我男朋友|我女朋友|室友|狗狗|我家狗|他|她|他们|他們|奶奶|爷爷|爺爺|孩子",
        ]),
        (.me, [
            "me|i|i m|myself|mine|me i m", "ich|ich bin|ich dagegen|ich selbst|meiner|bei mir|ich hab|ich habe", "yo|la mía|el mío|yo estoy|a mí", "moi|moi je|moi j|moi je suis|la mienne|le mien|moi c est|moi j ai",
            "io|io invece|la mia|il mio|io ho", "eu|a minha|o meu|eu estou|eu cá", "ja|a ja|ja mam|u mnie|moje|ja niestety", "я|а я|у меня|мой|моё|моё давление", "我|我自己|我的|我呢|我只",
        ]),
        (.but, [
            "but|though|however", "aber|dagegen|doch|jedoch|sondern", "pero|sino|en cambio", "mais|par contre|en revanche", "ma|però|invece", "mas|porém", "ale|za to|natomiast|jednak", "но|зато|однако|а",
            "但是|但|不过|不過|可是|却|卻",
        ]),
        (.result, [
            "ended up|ended up doing|ended up with|ended up having|in the end|instead|settled for|only managed|turned into|went for|had to settle for|just did", "am ende|stattdessen|am ende doch nur|letztlich|geworden|wurde dann|bin dann|hab dann|habe dann|dann doch|es wurden|dafür|aber dann",
            "al final|finalmente|acabé|acabé haciendo|me quedé en|al final he|al final solo", "finalement|au final|à la place|du coup|je me suis contenté de|je me suis contentée de|j ai fini par|à la fin",
            "alla fine|ho finito per|ho ripiegato su|mi sono fermato a|mi sono fermata a|poi alla fine", "no fim|no final|afinal|acabei por|acabei a|fiquei me por|fiquei me pelos|fiquei me pelas|acabei por fazer|acabei com|em vez disso",
            "w końcu|ostatecznie|skończyło się na|skończyłem na|skończyłam na|wyszło|stanęło na|koniec końców", "в итоге|в результате|обошёлся|обошлась|получилось|вышло|вместо этого|ограничился|ограничилась|в конце концов",
            "结果|結果|最后|最後|改成|改为|改為|最后只|最後只|结果只|結果只|实际|實際|结果在家|結果在家",
        ]),
        // Corrections. Only words that take something back; "actually" says too little.
        (.correct, [
            "sorry|sorry no|no sorry|no wait|wait no|i mean|i meant|make that|scratch that|correction|or rather|rather|oops|er no|uh no|no actually|actually no|wait", "quatsch|ach nein|ach nee|äh nein|äh nee|äh ne|sorry|ich meine|ich meinte|korrektur|vielmehr|besser gesagt|nein warte|moment|stopp nein|ach quatsch|nee|nein|halt nein|tschuldigung|beziehungsweise",
            "digo|perdón|perdona|mejor dicho|quiero decir|no espera|espera|miento|corrijo|no perdón|bueno no|ay no", "pardon|non pardon|enfin|enfin non|je veux dire|ou plutôt|plutôt|euh non|non attends|correction|ah non|oups",
            "anzi|cioè|scusa|scusate|volevo dire|no aspetta|aspetta|no scusa|correggo|ops|macché", "aliás|quer dizer|digo|perdão|desculpa|ou melhor|não espera|espera|minto|corrijo|queria dizer",
            "znaczy|to znaczy|przepraszam|sorry|nie czekaj|czekaj|raczej|poprawka|a właściwie|chciałem powiedzieć|tfu", "то есть|вернее|точнее|ой|ой нет|извини|нет вру|вру|поправка|в смысле|стоп|погоди",
            "不对|不對|说错了|說錯了|啊不|啊不是|哦不|喔不|更正|应该是|應該是|讲错了|講錯了|我是说|我是說|等等|不不",
        ]),
        (.correct, ["misread it|sorry misread it|misread|typo", "verlesen|hab mich verlesen|vertippt|hab mich vertippt|verguckt", "me equivoqué|lo leí mal|he leído mal", "je me suis trompé|je me suis trompée|mal lu|j ai mal lu", "ho sbagliato|ho letto male|mi sono sbagliato|mi sono sbagliata", "enganei me|li mal", "pomyliłem się|pomyliłam się|źle odczytałem|źle odczytałam", "ошибся|ошиблась|не то написал|не то написала", "看错了|看錯了|打错了|打錯了|写错了|寫錯了"]),
        (.another, ["another one|and another one|one more|and one more", "noch einen|noch eine|noch einer|noch eins|und noch einen|und noch eine", "otro|otra|otro más|otra más|uno más|una más", "un autre|une autre|encore un|encore une", "un altro|un altra|ancora uno|ancora una", "outro|outra|mais um|mais uma", "jeszcze jedną|jeszcze jedna|jeszcze jeden|jeszcze jedno|kolejną|kolejna", "ещё один|ещё одну|ещё одна|ещё одно", "又一杯|再一杯|又来一杯|又來一杯|再来一杯|再來一杯"]),
        (.outOfPlan, ["of the planned|of my planned|of a planned|out of the planned|of the intended", "von geplanten|von den geplanten|der geplanten|statt der geplanten", "de los|de las|de los planeados", "sur les|des|sur les prévus", "dei|delle|sui|dei previsti", "dos|das|dos planeados", "z planowanych|z zaplanowanych", "из запланированных|вместо запланированных", ""]),
        (.forgot, ["forgot|forgot my|forgot the|forgot to take|forgot about", "vergessen", "olvidé|me olvidé|me olvidé de|se me olvidó|he olvidado|se me ha olvidado", "oublié|j ai oublié|j ai oublié de prendre", "dimenticato|ho dimenticato|mi sono dimenticato|mi sono dimenticata", "esqueci|esqueci me|esqueci me de|esqueci me da|esqueci me do", "zapomniałem|zapomniałam|zapomniałem o|zapomniałam o", "забыл|забыла|забыл про|забыла про", "忘了吃|忘记吃|忘記吃|忘了|忘记了|忘記了|忘了吃了"]),
        (.compare, [
            "less than|more than|lighter than|heavier than|down from|up from|lower than|higher than", "weniger als|mehr als|leichter als|schwerer als|höher als|niedriger als", "menos que|más que|menos de lo|más de lo",
            "de moins que|de plus que|de moins qu|de plus qu|en moins qu|en moins que", "in meno di|in più di|meno di|più di|in meno rispetto|in più rispetto|meno rispetto|più rispetto", "a menos do que|a mais do que|menos do que|mais do que|menos que",
            "mniej niż|więcej niż|lżej niż|ciężej niż", "меньше чем|больше чем|легче чем|тяжелее чем", "",
        ]),
        (.low, [
            "diastolic|bottom number|lower number", "diastolisch|der untere|unterer wert|der untere wert|unten", "la mínima|mínima|la baja|diastólica", "diastolique|la minima|minima", "la minima|minima|diastolica", "a mínima|mínima|a baixa|diastólica",
            "rozkurczowe|dolne", "нижнее|диастолическое|нижняя", "低压|低壓|舒张压|舒張壓",
        ]),
        (.high, [
            "systolic|top number|upper number", "systolisch|der obere|oberer wert|der obere wert", "la máxima|máxima|la alta|sistólica", "systolique|la maxima|maxima", "la massima|massima|sistolica", "a máxima|máxima|a alta|sistólica", "skurczowe|górne",
            "верхнее|систолическое|верхняя", "高压|高壓|收缩压|收縮壓",
        ]),
        (.wentTo, [
            "down to|up to|now down to|dropped to|went down to|went up to", "runter auf|rauf auf|hoch auf|gesunken auf|gestiegen auf|auf jetzt", "bajó a|bajé a|he bajado a|subió a|subí a|he subido a|ha bajado a|ha subido a", "descendu à|descendue à|monté à|passé à|passée à|je suis passé à",
            "sceso a|scesa a|salito a|passato a|sono sceso a|sono scesa a", "desci para|baixei para|subi para|passei para|baixou para", "spadło do|zszedłem do|zeszłam do|spadła do|wzrosło do", "упал до|упала до|снизился до|снизилась до|дошёл до|похудел до|похудела до",
            "减到|減到|降到|瘦到|增到|升到|变成|變成",
        ]),
        // Amounts said as one phrase.
        (.volume(750), ["three quarters of a litre|three quarters of a liter|three quarter litre", "dreiviertel liter|einen dreiviertel liter|drei viertel liter", "tres cuartos de litro", "trois quarts de litre|trois quarts de litre d|trois quarts d un litre", "tre quarti di litro|tre quarti di litro d",
                        "três quartos de litro", "trzy czwarte litra", "три четверти литра", ""]),
        (.volume(250), ["quarter of a litre|a quarter litre|quarter litre", "viertel liter|einen viertel liter|viertelliter", "cuarto de litro|un cuarto de litro", "quart de litre|un quart de litre|un quart de litre d", "quarto di litro|un quarto di litro|un quarto di litro d", "quarto de litro|um quarto de litro",
                        "ćwierć litra", "четверть литра", ""]),
        (.hecto, ["", "", "", "", "etto|etti", "", "", "", ""]),
        // Drinks people name by their size, a brand or a nickname.
        (.beerLarge, ["pint|pints|a pint of beer|pints of beer|pint of lager|pints of lager", "halbe|halbes|eine halbe|halbe bier|maß", "", "pinte|pintes|une pinte", "birra media|birre medie|una media", "caneca|canecas", "duże piwo|duże piwa", "", ""]),
        (.beerSmall, ["half pint|half a pint|half a pint of beer|half pints", "kölsch|pils vom fass|stange bier", "caña|cañas|una caña|quinto|botellín|botellines", "un demi|demis|galopin", "birra piccola|birre piccole|una piccola", "imperial|imperiais|uma imperial|fino|finos|um fino|mini", "małe piwo|małe piwa", "", ""]),
        (.journal("pain_relief"), ["ibuprofen|paracetamol|tylenol|advil|aspirin|painkiller|painkillers", "ibuprofen|paracetamol|aspirin|schmerztablette|schmerztabletten|ibu", "ibuprofeno|paracetamol|aspirina|analgésico|nolotil|gelocatil", "doliprane|efferalgan|ibuprofène|paracétamol|aspirine|dafalgan|advil",
                                   "tachipirina|ibuprofene|paracetamolo|aspirina|antidolorifico|moment act|oki", "ben u ron|brufen|paracetamol|ibuprofeno|aspirina", "ibuprom|apap|paracetamol|ibuprofen|aspiryna|przeciwbólowa", "ибупрофен|нурофен|парацетамол|аспирин|обезболивающее|цитрамон", "布洛芬|止痛药|止痛藥|扑热息痛|撲熱息痛|普拿疼|阿司匹林"]),
        (.sport("Strength"), ["lifted|lifting|lifted weights|gym session|hit the gym", "gepumpt|pumpen|gewichte gestemmt|eisen gestemmt", "pesas|hice pesas|gimnasio", "muscu|soulevé de la fonte", "pesi|ho fatto pesi|sala pesi", "pesos|fiz pesos|musculação", "siłownia|na siłowni|siłka|siłkę|na siłce", "качался|качалась|качалка|тягал железо|в качалке", "重训|重訓|撸铁|擼鐵|举铁|舉鐵|力量训练|力量訓練"]),
        (.sport("Pool swim"), ["", "", "", "", "", "", "basen|na basenie|basenie", "бассейн|в бассейне|плавал|плавала", ""]),
        (.outOfFirst, ["", "", "", "", "", "", "", "", "分给|分給|分里面有|分裡面有|分里有|分裡有"]),
        (.fastStart, ["starting my fast now|starting the fast now|fast starts now", "fange jetzt an zu fasten|starte jetzt das fasten", "empiezo ahora el ayuno|empiezo el ayuno", "je commence maintenant le jeûne|je commence le jeûne", "comincio adesso il digiuno|comincio il digiuno|inizio adesso il digiuno|comincio ora il digiuno", "começo agora o jejum|começo o jejum", "zaczynam post|zaczynam teraz post", "начинаю голодание|начинаю голодать", "现在开始断食|現在開始斷食|开始断食|開始斷食"]),
        (.fastStop, ["", "", "", "", "", "", "", "", "断食到此为止|斷食到此為止|断食结束|斷食結束|结束断食|結束斷食"]),
        (.journal("sauna"), ["", "", "", "", "", "", "", "баньке|баньку|банька", ""]),
        (.clock(13), ["", "", "", "", "", "", "", "в час дня|час дня", ""]),
        (.clock(1), ["", "", "", "", "", "", "", "в час ночи|час ночи", ""]),
        // Time and small words.
        (.regionalQuarter(15), ["", "viertel", "", "", "", "", "", "", ""]),
        (.regionalQuarter(45), ["", "dreiviertel|drei viertel", "", "", "", "", "", "", ""]),
        // Only in front of a number.
        (.weighAt, ["i m at|i m down to|i m up to|i m still|still at", "ich bin bei|bin bei|bin auf|stehe bei|ich steh bei", "estoy en|sigo en|ya estoy en", "je suis à|j en suis à", "sono a|sto a", "estou com|estou nos", "jestem na", "я на", "我现在|我現在"]),
        (.weigh, ["scales|the scales|weighs|weigh", "wiegt", "en la báscula|peso|pesa", "je pèse|pèse", "la bilancia|pesa", "pesa", "waży", "вешу|весит", "称了一下|稱了一下|秤了一下|上秤|磅了一下|量体重|量體重"]),
        (.no, ["none at all|not one|not a drop|not a single one|not a single|zilch|nada", "fehlanzeige|keinen tropfen|kein einziges|keinen einzigen|keine einzige|gar nichts|nichts", "ni una|ni uno|ni gota|ni una gota|nada", "pas une goutte|pas une|pas un|rien|que dalle|aucune goutte", "neanche una|neanche un|nemmeno una|nemmeno uno|niente|neanche una goccia|nulla",
               "nem uma|nem um|nem uma gota|nada", "ani jednego|ani jednej|ani kropli|ani jeden|nic", "ни одного|ни одной|ни капли|ничего|ни глотка", "一滴都没沾|一滴都沒沾|一滴没沾|一滴沒沾|一滴都没喝|一滴都沒喝|一口都没喝|一口都沒喝|一杯都没喝|一杯都沒喝"]),
        (.eat, ["", "", "cayeron|han caído|cayó", "", "", "", "", "", "吃完|才吃完"]),
        (.night(1), ["didn t sleep well|did not sleep well", "nicht gut geschlafen", "no he dormido bien|no dormí bien", "mal dormi|pas bien dormi", "non ho dormito bene", "não dormi bem|não dormi nada bem", "nie spałem dobrze|nie spałam dobrze", "плохо спал|плохо спала|не выспался|не выспалась", "没睡好|沒睡好|睡得不好"]),
        (.night(2), ["slept okay|slept ok|okay night|average night", "nacht war okay|okay geschlafen|mittelmäßig geschlafen|geht so geschlafen", "noche regular|dormí regular|he dormido regular", "nuit moyenne|une nuit moyenne|dormi moyen|dormi moyennement|nuit bof", "dormito così così|notte così così", "dormi assim assim|noite assim assim|dormi mais ou menos", "spałem tak sobie|spałam tak sobie|noc taka sobie", "спал так себе|спала так себе|спал нормально|спала нормально", "睡得一般|睡得还行|睡得還行|睡得普通|睡得還可以"]),
        (.night(3), ["didn t sleep badly|not a bad night|slept not bad", "nicht schlecht geschlafen|gar nicht schlecht geschlafen", "no he dormido nada mal|no dormí nada mal|no he dormido mal", "pas mal dormi|plutôt bien dormi", "non ho dormito male|dormito niente male", "não dormi nada mal|não dormi mal", "nieźle spałem|nieźle spałam|spałem całkiem nieźle|spałam całkiem nieźle", "неплохо спал|неплохо спала|спал неплохо|спала неплохо", "睡得不错|睡得不錯|睡得挺好|睡得蠻好"]),
        (.sport("Running"), ["ran|runs", "lief|rannte", "corrió|corrí|corrieron", "a couru|couru", "ha corso|corso", "correu|corri", "biegał|biegała|przebiegł|przebiegła", "пробежал|пробежала|бегал|бегала", ""]),
        (.caffeine("tea_cup"), ["", "", "", "", "", "", "herbatą|herbaty", "чаем", ""]),
        (.caffeine("coffee_cup"), ["", "", "", "", "", "", "kawą", "", ""]),
        (.water, ["", "", "", "", "", "", "wodą", "водой", ""]),
        (.pulse, ["resting pulse|resting heart rate|resting hr", "ruhepuls|puls in ruhe", "pulso en reposo|frecuencia en reposo", "pouls au repos|fréquence cardiaque au repos", "polso a riposo|battiti a riposo|frequenza a riposo", "pulso em repouso|frequência em repouso", "tętno spoczynkowe|puls spoczynkowy|tętno w spoczynku|puls w spoczynku", "пульс в покое|пульс покоя", "静息脉搏|靜息脈搏|静息心率|靜息心率|安静心率|安靜心率|休息心率"]),
        (.couple, ["", "", "", "", "", "", "", "пару|пара|парочку", ""]),
        // Beside one of these no number is certain.
        (.unsure, ["can t remember|cannot remember|don t remember|not sure|no idea|i forget|something|or something|dunno", "weiß nicht mehr|weiß ich nicht mehr|keine ahnung|bin nicht sicher|bin mir nicht sicher|irgendwas|irgendwie so|glaub ich zumindest", "no me acuerdo|no recuerdo|no estoy seguro|no estoy segura|no sé|ni idea|y pico|y algo",
                   "je sais plus|je ne sais plus|je me rappelle plus|je ne me rappelle plus|pas sûr|pas sûre|aucune idée|et quelques|et des poussières", "non ricordo|non mi ricordo|non sono sicuro|non sono sicura|boh|non so|e qualcosa|e rotti", "não me lembro|já não me lembro|não tenho a certeza|não sei|já não sei|e tal|e qualquer coisa|e picos",
                   "nie pamiętam|nie jestem pewien|nie jestem pewna|nie wiem|coś koło tego|z hakiem|z groszami", "не помню|не уверен|не уверена|не знаю|с чем то|с копейками", "不记得了|不記得了|不记得|不記得|不确定|不確定|记不清|記不清"]),
        (.sugar, ["sugar", "zucker", "azúcar", "sucre", "zucchero", "açúcar", "cukier", "сахар", ""]),
        (.one, ["just one|only one|just the one", "nur eine|nur einer|nur einen|nur eins|nur ein einziges|nur eine einzige", "solo una|solo uno|una sola|uno solo|sólo una|sólo uno", "une seule|un seul", "una sola|uno solo|solo una|solo uno", "só uma|só um|apenas uma|apenas um", "tylko jedno|tylko jeden|tylko jedną|tylko jedna", "только один|только одну|только одна|всего один|всего одну", ""]),
        (.finished, ["finished it|ended it|broke it|stopped it", "beendet|fertig damit|gebrochen", "lo rompí|lo he roto|lo terminé|rompí el ayuno|he roto el ayuno", "je l ai rompu|je l ai arrêté|rompu", "l ho interrotto|l ho rotto|interrotto|l ho finito", "quebrei o|acabei o|terminei o|quebrei o jejum", "skończyłem|skończyłam|zakończyłem|zakończyłam|przerwałem|przerwałam", "закончил|закончила|прервал|прервала", "结束|結束|结束了|結束了"]),
        (.deka, ["", "deka|dag|dkg", "", "", "", "", "deko|dag|dkg|deka", "", ""]),
        (.night(1), ["slept rubbish|slept like crap|slept terribly|slept awfully|barely slept|hardly slept|didn t sleep a wink", "kaum geschlafen|beschissen geschlafen|kein auge zugetan|kein auge zugemacht", "no he pegado ojo|no pegué ojo|no e pegado ojo|he dormido fatal|dormí fatal", "pas fermé l oeil|dormi comme une merde|très mal dormi", "non ho chiuso occhio|dormito malissimo", "não preguei olho|dormi pessimamente", "nie zmrużyłem oka|nie zmrużyłam oka|fatalnie spałem|fatalnie spałam", "не сомкнул глаз|не сомкнула глаз|ужасно спал|ужасно спала", "超难睡|超難睡|很难睡|很難睡|失眠|一夜没睡|一夜沒睡"]),
        (.journal("pain_relief"), ["headache pill|headache tablet", "kopfschmerztablette|kopfwehtablette", "pastilla para la cabeza|pastilla para el dolor", "cachet pour la tête|cachet contre le mal de tête", "pastiglia per il mal di testa|pasticca per il mal di testa", "comprimido para as dores|comprimido para a cabeça", "tabletka na ból głowy|tabletkę na ból głowy|tabletkę na głowę", "таблетка от головы|таблетку от головы|таблетку от головной боли", "头痛药|頭痛藥"]),
        (.sport("Walking"), ["", "", "caminé|he caminado", "j ai marché", "ho camminato", "a andar|andei|andei a pé|caminhei", "", "ходил пешком|ходила пешком", ""]),
        (.filler, ["any|stuck to|its|it s|still|sat at|today it s|thats|that s", "ausnahmsweise|vorhin|die letzten|nur noch|nen|ner|und dann noch|war dann", "otra vez|encima|que quería|que me|ya|me ha dado|me ha salido|me sale|me da", "tout juste|déjà", "già|solo", "já|vou em|já vou em|só", "jakieś|jakieś takie|dopiero|już", "пока|уже|всего|где то|в покое|сидел|сидела", "才|只|就|先|改喝|改到|改|下雨|外面下雨|靠|撐著|撑着|撐|撑|在家|做了|量了|三合一"]),
    ]
}
