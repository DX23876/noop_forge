import Foundation

// i18n: words a wearer types in a meal or a recipe, per language; nothing here is shown

/// The small words of a typed meal in each app language: measures, numbers, what joins two foods and what only stands
/// before one. German and English are read together, as before; every other language is read beside English, since its
/// words would clash with German ones (Spanish "el" is no "EL").
struct FoodPhraseWords: Sendable {
    typealias Unit = FoodEveryday.Unit

    var units: [String: Unit] = [:]
    /// Grams or millilitres of one of it.
    var masses: [String: Double] = [:]
    var numbers: [String: Double] = [:]
    /// "und": two foods. Kept apart from "mit", which a recipe line does not split at.
    var and: [String] = []
    var with: [String] = []
    /// Articles and the like before the food.
    var leading: Set<String> = []
    /// Said about an amount or a food, meaning nothing for the search. Recipes only.
    var fillers: Set<String> = []
    /// "1 pinch of salt" weighs nothing that counts.
    var pinches: Set<String> = []
    /// Measures of several words or with points in them, written as one word before the text is split.
    var spelled: [(pattern: String, word: String)] = []

    static func of(_ language: String) -> FoodPhraseWords { byLanguage[language] ?? byLanguage["en"]! }

    /// The app's languages this file knows words for.
    static let languages = ["de", "en", "es", "fr", "it", "pl", "pt", "ru", "zh"]

    private static let byLanguage: [String: FoodPhraseWords] = {
        var out: [String: FoodPhraseWords] = [:]
        let de = parsed(german), en = parsed(english)
        out["de"] = de.joined(en)
        out["en"] = en.joined(de)
        for (language, text) in [("es", spanish), ("fr", french), ("it", italian), ("pl", polish), ("pt", portuguese),
                                 ("ru", russian), ("zh", chinese)] {
            var words = parsed(text)
            words.spelled = spelled[language] ?? []
            out[language] = words.joined(en)
        }
        return out
    }()

    /// Both languages' words; where they disagree this one's stand.
    private func joined(_ other: FoodPhraseWords) -> FoodPhraseWords {
        var out = self
        // A word this language uses for anything is not read the other language's way.
        let own = Set(units.keys).union(masses.keys).union(numbers.keys).union(leading).union(and).union(with)
        out.units.merge(other.units.filter { !own.contains($0.key) }) { mine, _ in mine }
        out.masses.merge(other.masses.filter { !own.contains($0.key) }) { mine, _ in mine }
        out.numbers.merge(other.numbers.filter { !own.contains($0.key) }) { mine, _ in mine }
        out.and += other.and.filter { !own.contains($0) }
        out.with += other.with.filter { !own.contains($0) }
        out.leading.formUnion(other.leading.filter { !own.contains($0) })
        out.fillers.formUnion(other.fillers)
        out.pinches.formUnion(other.pinches)
        out.spelled += other.spelled
        return out
    }

    /// `kind: words` per line; a kind is a unit's name, `=` with a number (`=2` for "two"), `*` with a factor (`*1000`
    /// for "kg"), or one of the lists.
    private static func parsed(_ text: String) -> FoodPhraseWords {
        var out = FoodPhraseWords()
        for line in text.split(separator: "\n") {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let kind = line[..<colon].trimmingCharacters(in: .whitespaces)
            let words = line[line.index(after: colon)...].split(separator: " ").map(String.init)
            switch kind {
            case "and": out.and = words
            case "with": out.with = words
            case "leading": out.leading = Set(words)
            case "fillers": out.fillers = Set(words)
            case "pinch": out.pinches = Set(words)
            default:
                if let unit = Unit(rawValue: kind) { for word in words { out.units[word] = unit } }
                else if kind.hasPrefix("="), let value = Double(kind.dropFirst()) { for word in words { out.numbers[word] = value } }
                else if kind.hasPrefix("*"), let value = Double(kind.dropFirst()) { for word in words { out.masses[word] = value } }
                else { assertionFailure("unknown kind \(kind)") }
            }
        }
        return out
    }

    private static let german = """
    piece: stück stücke stk filet filets
    slice: scheibe scheiben
    glass: glas gläser
    cup: tasse tassen becher
    bowl: schale schalen schüssel
    tbsp: el esslöffel
    tsp: tl teelöffel
    handful: handvoll
    bottle: flasche flaschen
    can: dose dosen
    portion: portion portionen
    pack: packung packungen tüte tüten
    ball: kugel kugeln
    clove: zehe zehen
    bar: tafel tafeln riegel
    scoop: messlöffel
    *1: g gr gramm ml
    *10: cl
    *100: dl
    *1000: kg kilo l liter
    =1: ein eine einen einem einer
    =2: zwei
    =3: drei
    =4: vier
    =5: fünf
    =6: sechs
    =0.5: halbe halber halbes halben
    =1.5: anderthalb
    and: und
    with: mit
    leading: von etwas
    fillers: ca circa etwa ungefähr gestr gestrichener gestrichene gehäufter gehäufte geh große großer großes kleine kleiner kleines kl mittelgroße mittelgroßer mittlere frische frischer frisches frisch
    pinch: prise prisen
    """

    private static let english = """
    piece: piece pieces filet filets
    slice: slice slices
    glass: glass glasses
    cup: cup cups
    mug: mug mugs
    bowl: bowl bowls
    tbsp: tbsp tablespoon tablespoons
    tsp: tsp teaspoon teaspoons
    handful: handful handfuls
    bottle: bottle bottles
    can: can cans
    portion: serving servings
    pack: pack packs
    ball: ball balls
    clove: clove cloves
    bar: bar bars
    scoop: scoop scoops
    *1: g gram grams ml
    *10: cl
    *100: dl
    *1000: kg kilo l litre liter
    =1: a an one
    =2: two
    =3: three
    =4: four
    =5: five
    =6: six
    =0.5: half
    and: and
    with: with plus
    leading: of a an the some
    fillers: about approx large small medium fresh level heaped
    pinch: pinch
    """

    private static let spanish = """
    piece: unidad unidades ud uds pieza piezas trozo trozos filete filetes
    slice: rebanada rebanadas loncha lonchas rodaja rodajas
    glass: vaso vasos copa copas
    cup: taza tazas
    mug: tazón tazones
    bowl: cuenco cuencos bol boles
    tbsp: cucharada cucharadas cda cdas
    tsp: cucharadita cucharaditas cdta cdtas cdita cditas
    handful: puñado puñados
    bottle: botella botellas
    can: lata latas
    portion: porción porciones ración raciones plato platos
    pack: paquete paquetes bolsa bolsas
    ball: bola bolas
    clove: diente dientes
    bar: tableta tabletas barrita barritas
    scoop: cacito cacitos medida medidas
    *1: g gr gramo gramos ml
    *1000: kg kilo kilos l litro litros
    =1: un una uno
    =2: dos
    =3: tres
    =4: cuatro
    =5: cinco
    =6: seis
    =0.5: medio media
    and: y e
    with: con más
    leading: de del la el los las
    fillers: aprox aproximadamente unos unas grande grandes pequeño pequeña pequeños pequeñas mediano mediana medianos medianas fresco fresca frescos frescas colmada rasa
    pinch: pizca pizcas
    """

    private static let french = """
    piece: pièce pièces unité unités morceau morceaux filet filets carré carrés
    slice: tranche tranches rondelle rondelles
    glass: verre verres
    cup: tasse tasses pot pots
    mug: mug mugs
    bowl: bol bols
    tbsp: càs cas cs
    tsp: càc cac cc
    handful: poignée poignées
    bottle: bouteille bouteilles
    can: canette canettes boîte boîtes
    portion: portion portions part parts assiette assiettes
    pack: paquet paquets sachet sachets
    ball: boule boules
    clove: gousse gousses
    bar: tablette tablettes barre barres
    scoop: mesure mesures
    *1: g gr gramme grammes ml
    *10: cl
    *1000: kg kilo kilos l litre litres
    =1: un une
    =2: deux
    =3: trois
    =4: quatre
    =5: cinq
    =6: six
    =0.5: demi demie
    and: et
    with: avec
    leading: de du des la le les l d
    fillers: environ gros grosse grosses grand grande petit petite petits petites moyen moyenne moyens moyennes frais fraîche fraîches bombée rase
    pinch: pincée pincées
    """

    private static let italian = """
    piece: pezzo pezzi filetto filetti quadratino quadratini
    slice: fetta fette
    glass: bicchiere bicchieri calice calici
    cup: tazza tazze tazzina tazzine vasetto vasetti
    bowl: ciotola ciotole scodella scodelle
    tbsp: cucchiaio cucchiai
    tsp: cucchiaino cucchiaini
    handful: manciata manciate
    bottle: bottiglia bottiglie
    can: lattina lattine scatoletta scatolette barattolo barattoli
    portion: porzione porzioni piatto piatti
    pack: pacchetto pacchetti confezione confezioni busta buste
    ball: pallina palline
    clove: spicchio spicchi
    bar: tavoletta tavolette barretta barrette
    scoop: misurino misurini
    *1: g gr grammo grammi ml
    *100: etto etti
    *1000: kg chilo chili l litro litri
    =1: un uno una
    =2: due
    =3: tre
    =4: quattro
    =5: cinque
    =6: sei
    =0.5: mezzo mezza
    and: e ed
    with: con più
    leading: di del della dello dei delle degli d il lo la i gli le l
    fillers: circa grande grandi piccolo piccola piccoli piccole medio media medi medie fresco fresca freschi fresche colmo raso
    pinch: pizzico pizzichi
    """

    private static let polish = """
    piece: sztuka sztuki sztuk szt kawałek kawałki kawałków filet filety kostka kostki
    slice: kromka kromki kromek kromkę plaster plastry plastrów plasterek plasterki plasterków
    glass: szklanka szklanki szklanek szklankę kieliszek kieliszki kieliszków
    cup: filiżanka filiżanki filiżanek filiżankę kubeczek kubeczki
    mug: kubek kubki kubków
    bowl: miska miski misek miskę miseczka miseczki miseczkę
    tbsp: łyżka łyżki łyżek łyżkę
    tsp: łyżeczka łyżeczki łyżeczek łyżeczkę
    handful: garść garści garście
    bottle: butelka butelki butelek butelkę
    can: puszka puszki puszek puszkę
    portion: porcja porcje porcji porcję talerz talerze talerzy
    pack: opakowanie opakowania opakowań paczka paczki paczek paczkę torebka torebki
    ball: kulka kulki kulek gałka gałki gałek
    clove: ząbek ząbki ząbków
    bar: tabliczka tabliczki tabliczek tabliczkę baton batony batonik batoniki
    scoop: miarka miarki miarek miarkę
    *1: g gr gram gramy gramów ml
    *10: dag deka deko dkg
    *1000: kg kilo l litr litry litrów litra
    =1: jeden jedna jedno jedną
    =2: dwa dwie
    =3: trzy
    =4: cztery
    =5: pięć
    =6: sześć
    =0.5: pół
    =1.5: półtora półtorej
    and: i oraz
    with: z ze plus
    fillers: ok około duży duża duże mały mała małe średni średnia średnie świeży świeża świeże płaska czubata
    pinch: szczypta szczypty szczyptę
    """

    private static let portuguese = """
    piece: unidade unidades unid pedaço pedaços peça peças filete filetes filé filés
    slice: fatia fatias rodela rodelas
    glass: copo copos taça taças
    cup: chávena chávenas xícara xícaras
    mug: caneca canecas
    bowl: tigela tigelas
    tbsp: colher colheres
    handful: punhado punhados mão-cheia
    bottle: garrafa garrafas
    can: lata latas
    portion: porção porções dose doses prato pratos
    pack: pacote pacotes embalagem embalagens
    ball: bola bolas
    clove: dente dentes
    bar: tablete tabletes barra barras
    scoop: medida medidas
    *1: g gr grama gramas ml
    *1000: kg quilo quilos l litro litros
    =1: um uma
    =2: dois duas
    =3: três
    =4: quatro
    =5: cinco
    =6: seis
    =0.5: meio meia
    and: e
    with: com mais
    leading: de do da dos das d o os a as
    fillers: aprox cerca grande grandes pequeno pequena pequenos pequenas médio média médios médias fresco fresca frescos frescas
    pinch: pitada pitadas
    """

    private static let russian = """
    piece: штука штуки штук шт кусок куска кусков кусочек кусочка кусочков
    slice: ломтик ломтика ломтиков ломоть ломтя
    glass: стакан стакана стаканов бокал бокала бокалов рюмка рюмки
    cup: чашка чашки чашек чашку
    mug: кружка кружки кружек кружку
    bowl: миска миски мисок миску
    tbsp: ложка ложки ложек ложку
    handful: горсть горсти горстей
    bottle: бутылка бутылки бутылок бутылку
    can: банка банки банок банку
    portion: порция порции порций порцию тарелка тарелки тарелок тарелку
    pack: упаковка упаковки упаковок упаковку пачка пачки пачек пачку
    ball: шарик шарика шариков
    clove: зубчик зубчика зубчиков
    bar: плитка плитки плиток плитку батончик батончика батончиков
    *1: г гр грамм грамма граммов мл
    *1000: кг кило л литр литра литров
    =1: один одна одно одну
    =2: два две
    =3: три
    =4: четыре
    =5: пять
    =6: шесть
    =0.5: пол половина половинка
    =1.5: полтора полторы
    and: и
    with: с со плюс
    fillers: примерно около большой большая большое большие маленький маленькая маленькое средний средняя среднее средние свежий свежая свежие
    pinch: щепотка щепотки щепотку
    """

    // Chinese writes no spaces: `spaced` puts them around the amount first.
    private static let chinese = """
    piece: 个 個 只 枚 颗 顆 块 塊 条 根 粒
    slice: 片
    cup: 杯
    glass: 玻璃杯
    bowl: 碗
    tbsp: 汤匙 湯匙 大勺 勺
    tsp: 茶匙 小勺
    handful: 把
    bottle: 瓶
    can: 罐 听
    portion: 份 盘 盤
    pack: 包 袋 盒
    ball: 球
    clove: 瓣
    *1: 克 毫升
    *500: 斤
    *1000: 公斤 千克 升
    =1: 一
    =2: 二 两 兩
    =3: 三
    =4: 四
    =5: 五
    =6: 六
    =7: 七
    =8: 八
    =9: 九
    =10: 十
    =0.5: 半
    leading: 的
    fillers: 大约 约
    pinch: 少许 撮
    """

    private static let spelled: [String: [(pattern: String, word: String)]] = [
        "es": [(#"\bcucharad(a|as) soperas?\b"#, "cucharada"), (#"\bcucharad(a|as) de postre\b"#, "cucharadita")],
        "fr": [(#"\b(?:cuill[eè]res?|cuil\.?|c\.?)\s*(?:à|a)\.?\s*(?:soupe\b|s\b\.?)"#, "càs"),
               (#"\b(?:cuill[eè]res?|cuil\.?|c\.?)\s*(?:à|a)\.?\s*(?:caf[eé](?!\p{L})|c\b\.?)"#, "càc")],
        "pt": [(#"\bcolher(?:es)? de (?:sopa|sobremesa)\b"#, "tbsp"), (#"\bcolher(?:es)? de (?:chá|café)(?!\p{L})"#, "tsp"),
               (#"\bc\. ?(?:de )?s(?:opa)?\."#, "tbsp"), (#"\bc\. ?(?:de )?c(?:há)?\."#, "tsp")],
        "ru": [(#"(?<!\p{L})ст(?:оловая|оловые|оловых|оловую|оловой)?\.?\s*л(?:ожка|ожки|ожек|ожку)?\.?(?!\p{L})"#, "tbsp"),
               (#"(?<!\p{L})ч(?:айная|айные|айных|айную|айной)?\.?\s*л(?:ожка|ожки|ожек|ожку)?\.?(?!\p{L})"#, "tsp")],
        "pl": [(#"\błyżk(?:a|i|ę) stołow(?:a|e|ej|ą|ych)(?!\p{L})"#, "łyżka")],
    ]

    /// "2个鸡蛋和150克米饭" with the spaces and separators the reader splits at. Only an amount followed by a measure is
    /// taken apart, so the number in "三文鱼" (salmon) stays in its word.
    static func spaced(_ text: String) -> String {
        let measures = "毫升|公斤|千克|克|斤|升|玻璃杯|杯|汤匙|湯匙|大勺|茶匙|小勺|勺|个|個|只|枚|颗|顆|块|塊|条|根|粒|片|碗|把|瓶|罐|听|份|盘|盤|包|袋|盒|球|瓣|撮"
        var out = text.replacingOccurrences(of: #"[和跟](?!牛)"#, with: "|", options: .regularExpression)
        // "半个" and "一个半" both name an amount; "两个半" is rare enough to stay as it is.
        out = out.replacingOccurrences(of: #"(\d+(?:\.\d+)?|(?<![\p{Han}])[一二两兩三四五六七八九十半])\s*("# + measures + ")",
                                       with: " $1 $2 ", options: .regularExpression)
        return out
    }
}
