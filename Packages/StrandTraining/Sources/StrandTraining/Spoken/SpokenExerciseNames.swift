import Foundation

// i18n: table

/// What lifters call the starter exercises when they speak: plurals, verbs and gym words that no catalogue title
/// carries ("Latzug", "podciągnięć", "подтянулся"). A whole phrase names one exercise; anything else goes through
/// `ExerciseSearch`. Never shown.
///
/// Only names that mean ONE movement are here. "Squat", "Kniebeugen" or "sentadillas" alone stay out where the
/// starter list holds several of them, so the page asks.
enum SpokenExerciseNames {
    /// The starter exercise a phrase names in a language, by its folded words.
    static func id(_ phrase: String, language: String) -> String? { tables[SpokenText.code(language)]?[phrase] }

    private static let tables: [String: [String: String]] = lists.mapValues { entries in
        var out: [String: String] = [:]
        for (id, names) in entries { for name in names.split(separator: "|") { out[SpokenText.foldPhrase(String(name))] = "noop:" + id } }
        return out
    }

    private static let lists: [String: [String: String]] = [
        "en": [
            "barbell-bench-press": "bench|bench press|benching|benched|flat bench|flat bench press|barbell bench",
            "back-squat": "back squat|back squats|barbell squat|barbell squats|high bar squat|low bar squat",
            "front-squat": "front squats|front squat", "deadlift": "deadlift|deadlifts|deads|conventional deadlift|deadlifted",
            "romanian-deadlift": "rdl|rdls|romanian deadlifts|romanians", "pull-up": "pull up|pull ups|pullups|pullup|chins",
            "push-up": "push up|push ups|pushups|pushup|press ups|press up", "plank": "plank|planks|planking",
            "barbell-row": "barbell row|barbell rows|bent over row|bent over rows|bent over barbell row", "leg-press": "leg press|leg presses|leg pressed",
            "lat-pulldown": "lat pulldown|lat pulldowns|lat pull down|lat pull downs|pulldowns|pull downs",
            "overhead-press": "overhead press|ohp|military press|shoulder press|strict press|press overhead",
            "hip-thrust": "hip thrust|hip thrusts|barbell hip thrust|thrusts", "lateral-raise": "lateral raises|side raises|lat raises|laterals|side laterals",
        ],
        "de": [
            "barbell-bench-press": "bankdrücken|bank|flachbank|flachbankdrücken|drücken auf der bank|langhantelbankdrücken|bank gedrückt|bankdrücken langhantel",
            "back-squat": "kniebeuge|kniebeugen|beugen|langhantelkniebeuge|langhantelkniebeugen|langhantel kniebeuge|back squat",
            "front-squat": "frontkniebeuge|frontkniebeugen|front squat|front squats|frontbeuge|frontbeugen",
            "deadlift": "kreuzheben|heben|gekreuzhoben|deadlift|konventionelles kreuzheben",
            "romanian-deadlift": "rumänisches kreuzheben|rdl|rumänisch|rumänisch kreuzheben", "pull-up": "klimmzug|klimmzüge|klimmzügen|klimmis|pull ups",
            "push-up": "liegestütz|liegestütze|liegestützen|push ups", "plank": "unterarmstütz|plank|planken|planke|unterarmstütze",
            "barbell-row": "langhantelrudern|vorgebeugtes rudern|rudern vorgebeugt|rudern mit der langhantel|langhantel rudern",
            "leg-press": "beinpresse|beinpressen|an der beinpresse|leg press", "lat-pulldown": "latziehen|latzug|lat zug|lat ziehen|latzug zur brust|am latzug",
            "overhead-press": "schulterdrücken|überkopfdrücken|military press|überkopf drücken|schulter drücken|schulterdrücken stehend",
            "hip-thrust": "hip thrust|hip thrusts|hüftheben|beckenheben mit der langhantel", "lateral-raise": "seitheben|seitenheben|seitlich heben",
        ],
        "es": [
            "barbell-bench-press": "press de banca|press banca|banca|press de pecho|press plano|en banca|press de banca plano",
            "back-squat": "sentadilla trasera|sentadillas traseras|sentadilla con barra|sentadillas con barra|sentadilla trasera con barra|sentadilla tras nuca",
            "front-squat": "sentadilla frontal|sentadillas frontales|sentadilla delantera", "deadlift": "peso muerto|pesos muertos|peso muerto convencional|muerto",
            "romanian-deadlift": "peso muerto rumano|rumano|rumanos|peso muerto rumano con barra", "pull-up": "dominada|dominadas|dominadas pronas",
            "push-up": "flexión|flexiones|lagartijas|flexiones de pecho|flexiones de brazos", "plank": "plancha|planchas|plancha abdominal|la plancha",
            "barbell-row": "remo con barra|remo|remos con barra|remo inclinado", "leg-press": "prensa|prensa de piernas|prensa de pierna|en la prensa",
            "lat-pulldown": "jalón al pecho|jalones al pecho|jalón|jalones|polea al pecho|jalón en polea", "overhead-press": "press militar|press de hombro|press de hombros|militar",
            "hip-thrust": "hip thrust|empuje de cadera|empujes de cadera|puente de glúteo con barra",
            "lateral-raise": "elevaciones laterales|elevación lateral|laterales|vuelos laterales",
        ],
        "fr": [
            "barbell-bench-press": "développé couché|couché|bench|développé couché barre|développé couché à la barre|dc",
            "back-squat": "squat arrière|squat barre|squat à la barre|squats arrière|back squat", "front-squat": "squat avant|front squat|squats avant|squat devant",
            "deadlift": "soulevé de terre|soulevés de terre|soulevé|terre|sdt|deadlift", "romanian-deadlift": "soulevé de terre roumain|soulevé roumain|roumain|rdl",
            "pull-up": "traction|tractions|tractions pronation", "push-up": "pompe|pompes|des pompes", "plank": "gainage|planche|la planche|gainage planche",
            "barbell-row": "rowing barre|rowing à la barre|rowing|tirage barre|rowing buste penché", "leg-press": "presse à cuisses|presse|à la presse|presse cuisses",
            "lat-pulldown": "tirage vertical|tirage poitrine|tirage poulie haute|tirage haut|tirage nuque", "overhead-press": "développé militaire|militaire|développé épaules|développé debout",
            "hip-thrust": "hip thrust|hip thrusts|poussée de hanches|relevé de bassin à la barre", "lateral-raise": "élévations latérales|élévation latérale|latérales",
        ],
        "it": [
            "barbell-bench-press": "panca piana|panca|distensioni su panca|in panca|panca piana con bilanciere",
            "back-squat": "squat con bilanciere|squat con il bilanciere|back squat|squat dietro|squat bilanciere", "front-squat": "front squat|squat frontale|squat frontali|squat davanti",
            "deadlift": "stacco da terra|stacco|stacchi|stacchi da terra|stacco classico", "romanian-deadlift": "stacco rumeno|stacchi rumeni|rumeno|rumeni",
            "pull-up": "trazione|trazioni|trazioni alla sbarra|trazione alla sbarra", "push-up": "piegamenti|piegamenti sulle braccia|flessioni|piegamento", "plank": "plank|il plank|tavola",
            "barbell-row": "rematore con bilanciere|rematore|rematore bilanciere", "leg-press": "leg press|pressa|pressa per le gambe|alla pressa",
            "lat-pulldown": "lat machine|lat|alla lat machine|lat pulldown", "overhead-press": "lento avanti|military press|lento avanti con bilanciere|spinte sopra la testa",
            "hip-thrust": "hip thrust|ponte con bilanciere|spinta d anca", "lateral-raise": "alzate laterali|alzata laterale|laterali",
        ],
        "pt": [
            "barbell-bench-press": "supino com barra|supino|supino reto|supino plano|no supino|supino reto com barra", "back-squat": "agachamento com barra|agachamentos com barra|agachamento livre|agachamento atrás",
            "front-squat": "agachamento frontal|agachamentos frontais|agachamento à frente", "deadlift": "peso morto|pesos mortos|levantamento terra|peso morto convencional",
            "romanian-deadlift": "peso morto romeno|romeno|peso morto romano", "pull-up": "elevações|elevação na barra|elevações na barra|barra fixa|elevação",
            "push-up": "flexão|flexões|flexões de braços|flexão de braços", "plank": "prancha|pranchas|a prancha",
            "barbell-row": "remada com barra|remada|remada curvada|remadas com barra", "leg-press": "leg press|prensa|prensa de pernas|na prensa",
            "lat-pulldown": "puxada na polia alta|puxada|puxadas|puxada alta|puxada na polia|puxador", "overhead-press": "desenvolvimento militar|press militar|press de ombros|desenvolvimento de ombros",
            "hip-thrust": "elevação de anca|elevação da anca|hip thrust|elevação pélvica", "lateral-raise": "elevação lateral|elevações laterais|laterais",
        ],
        "pl": [
            "barbell-bench-press": "wyciskanie|wyciskanie leżąc|wyciskanie na ławce|wyciskanie na ławce płaskiej|wyciskanie sztangi|ławka|ława|klata|na ławce|wyciskanie sztangi leżąc",
            "back-squat": "przysiad ze sztangą|przysiady ze sztangą|przysiad ze sztangą na plecach|siady ze sztangą", "front-squat": "przysiad przedni|przysiady przednie|front squat|przysiad ze sztangą z przodu",
            "deadlift": "martwy ciąg|martwy|martwe|martwego ciągu|ciąg|martwe ciągi|w martwym ciągu", "romanian-deadlift": "martwy ciąg rumuński|rumuński|rumuński martwy ciąg|rdl",
            "pull-up": "podciąganie|podciągnięć|podciągnięcia|podciągnięcie|podciągań|podciągnąłem się|podciągnęłam się|podciąganie na drążku|drążek|na drążku",
            "push-up": "pompka|pompki|pompek|pompkach", "plank": "deska|deskę|plank|desce|w desce", "barbell-row": "wiosłowanie sztangą|wiosłowanie|wiosło|wiosłowanie w opadzie",
            "leg-press": "wypychanie nogami|suwnica|wypychanie na suwnicy|prasa|na suwnicy|wyciskanie nogami", "lat-pulldown": "ściąganie drążka|ściąganie drążka wyciągu|ściąganie|wyciąg górny|ściąganie drążka do klatki",
            "overhead-press": "wyciskanie nad głowę|wyciskanie żołnierskie|ohp|wyciskanie stojąc|żołnierskie|wyciskanie sztangi nad głowę", "hip-thrust": "hip thrust|wypychanie bioder|unoszenie bioder ze sztangą|hip thrusty",
            "lateral-raise": "unoszenie bokiem|wznosy bokiem|wznosy boczne|unoszenie hantli bokiem|wznosy hantli bokiem",
        ],
        "ru": [
            "barbell-bench-press": "жим лёжа|жим штанги лёжа|жим|лёжа|жим на скамье|пожал лёжа|в жиме лёжа", "back-squat": "приседания со штангой|присед со штангой|приседание со штангой|присел со штангой|присела со штангой",
            "front-squat": "фронтальные приседания|фронтальный присед|фронтальный|присед со штангой на груди", "deadlift": "становая|становая тяга|становую|становую тягу|в становой|тяга становая",
            "romanian-deadlift": "румынская тяга|румынская|румынскую|румынскую тягу|румынка", "pull-up": "подтягивания|подтягивание|подтянулся|подтянулась|подтягиваний|на турнике",
            "push-up": "отжимания|отжимание|отжался|отжалась|отжиманий|отжимания от пола", "plank": "планка|планку|в планке|планке", "barbell-row": "тяга штанги|тяга штанги в наклоне|тягу штанги в наклоне|тяга в наклоне",
            "leg-press": "жим ногами|жима ногами|платформа|жим ног|жим платформы", "lat-pulldown": "тяга верхнего блока|верхний блок|тяга блока|тягу верхнего блока|тяга верхнего блока к груди",
            "overhead-press": "жим стоя|армейский жим|жим над головой|армейский|жим штанги стоя", "hip-thrust": "ягодичный мост|ягодичный мост со штангой|ягодичный мостик|хип траст|мостик со штангой",
            "lateral-raise": "махи в стороны|махи гантелями|махи гантелями в стороны|разведения в стороны|махи",
        ],
        "zh": [
            "barbell-bench-press": "卧推|臥推|杠铃卧推|槓鈴臥推|平板卧推|平板臥推|平板杠铃卧推", "back-squat": "杠铃深蹲|槓鈴深蹲|颈后深蹲|頸後深蹲|背蹲|背蹲举|背蹲舉|后蹲|後蹲|杠铃后蹲",
            "front-squat": "前蹲|颈前深蹲|頸前深蹲|前蹲举|前蹲舉|前深蹲", "deadlift": "硬拉|硬舉|传统硬拉|傳統硬舉|杠铃硬拉|槓鈴硬舉", "romanian-deadlift": "罗马尼亚硬拉|羅馬尼亞硬舉|罗马硬拉|羅馬硬舉",
            "pull-up": "引体向上|引體向上|引体|引體|单杠|單槓|拉单杠|拉單槓", "push-up": "俯卧撑|伏地挺身|俯臥撐", "plank": "平板支撑|平板支撐|平板|棒式|棒式撐体|棒式撐體",
            "barbell-row": "杠铃划船|槓鈴划船|俯身划船|俯身杠铃划船", "leg-press": "腿举|腿推|腿推举|腿推舉|腿推机|腿推機|倒蹬|腿举机", "lat-pulldown": "高位下拉|滑轮下拉|滑輪下拉|背阔肌下拉|下拉",
            "overhead-press": "杠铃推举|槓鈴肩推|肩推|推举|推舉|站姿推举|站姿推舉|站姿肩推|实力推|實力推", "hip-thrust": "臀推|槓鈴臀推|杠铃臀推|臀桥|臀橋",
            "lateral-raise": "侧平举|側平舉|哑铃侧平举|啞鈴側平舉|飞鸟侧平举",
        ],
    ]
}
