import Foundation

// i18n: table search words and amounts in German and English; every other language shows the English one, as it does for the names of the BLS foods

/// The foods people type every day, with the words they type for them and the household amounts they eat them in.
///
/// The bundled BLS table is complete but written for nutrition science: an egg is "Hühnerei roh", a floret
/// "Broccoli", pasta "Teigwaren eifrei", and no row carries a portion. Measured 2026-12-26 over the bundled
/// table: "ei" led with Eiswein, "milch" with Milchschokolade, "bananen" did not find a banana, "brokkoli" and
/// "hühnchen" found nothing. This list says which row an everyday word means first; the search still finds
/// everything it found before, below it.
///
/// The amounts are typical household weights of the edible part, rounded, written for this app. They are a start
/// for the amount, never a measurement: the grams stand beside every one and the wearer can type their own.
public enum FoodEveryday {
    /// A household measure. The raw value is the wire and table name.
    public enum Unit: String, Sendable, Codable, CaseIterable {
        case piece, slice, glass, cup, mug, bowl, tbsp, tsp, handful, bottle, can, portion, pack, ball, clove, bar, scoop
    }

    public struct Portion: Equatable, Sendable {
        public var unit: Unit
        /// Grams, as every BLS row counts, drinks included.
        public var grams: Double
        var de: String, en: String
        /// "1 Scheibe", in the language the catalogue names its foods in.
        public func label(language: String) -> String { language == "de" ? de : en }
    }

    /// Measures of which two or three are eaten at once.
    static let countable: Set<Unit> = [.piece, .slice, .glass, .cup, .tbsp, .tsp]

    struct Food { var id: String; var terms: [String]; var portions: [Portion] }

    /// The first household amount of a catalogue food is the one a one-tap add uses.
    public static func portions(foodId: String) -> [Portion] {
        if let own = byId[foodId] { return own }
        // A preparation of a listed food ("Banane getrocknet") weighs something else, so nothing is passed on,
        // except from one raw row to the cooked rows that name the same piece.
        guard let source = sameAs[foodId] else { return [] }
        return byId[source] ?? []
    }

    /// How strongly `words` (normalised) mean each listed food: 1 for the whole term, less for its beginning.
    static func hits(_ words: [String]) -> [String: Double] {
        let query = words.joined(separator: " ")
        guard !query.isEmpty else { return [:] }
        var out: [String: Double] = [:]
        var same = 0
        for food in foods {
            for term in food.terms {
                let strength: Double
                // Among rows meant by the same word the table's order decides, clearly enough that a shorter name
                // cannot turn it round.
                if term == query { strength = max(0.4, 1 - Double(same) * 0.15); same += 1 }
                else if query.count >= 2, term.hasPrefix(query) { strength = 0.5 * Double(query.count) / Double(term.count) }
                else { continue }
                out[food.id] = max(out[food.id] ?? 0, strength)
            }
        }
        return out
    }

    /// Another spelling or everyday word for a word the BLS writes differently, so it also works inside a longer
    /// query ("brokkoli gekocht"). Both sides normalised.
    static let synonyms: [String: [String]] = [
        "brokkoli": ["broccoli"], "huhnchen": ["hahnchen"], "huhnerbrust": ["hahnchenbrust"], "truthahn": ["pute"],
        "mohre": ["karotte"], "ruebli": ["karotte"], "nudel": ["teigwaren"], "pasta": ["teigwaren"],
        "spaghetti": ["teigwaren"], "penne": ["teigwaren"], "makkaroni": ["teigwaren"], "semmel": ["brotchen"],
        "schrippe": ["brotchen"], "weckerl": ["brotchen"], "faschiertes": ["hackfleisch"], "paradeiser": ["tomate"],
        "erdapfel": ["kartoffel"], "topfen": ["quark"], "obers": ["sahne"], "yoghurt": ["joghurt"],
        "jogurt": ["joghurt"], "marille": ["aprikose"], "marmelade": ["konfiture"], "gummibarchen": ["fruchtgummi"],
        "hafermilch": ["haferdrink"], "sojamilch": ["sojadrink"], "mandelmilch": ["mandeldrink"],
        "reismilch": ["reisdrink"], "blaubeere": ["heidelbeere"], "fisolen": ["bohnen"], "shrimps": ["garnele"],
        "leitungswasser": ["trinkwasser"], "graubrot": ["roggenmischbrot"],
    ]

    static let byId = Dictionary(foods.map { ($0.id, $0.portions) }, uniquingKeysWith: { first, _ in first })
        .filter { !$0.value.isEmpty }

    /// Rows that are the same piece as a listed one.
    static let sameAs: [String: String] = [
        "bls:E107122": "bls:E111100", "bls:E111182": "bls:E111100", "bls:B254072": "bls:B254000",
        "bls:B111272": "bls:B111200", "bls:B314072": "bls:B314000", "bls:B314172": "bls:B314000",
        "bls:B314100": "bls:B314000", "bls:B314200": "bls:B314000", "bls:B531000": "bls:B511000",
        "bls:B551000": "bls:B511000", "bls:B561000": "bls:B511000", "bls:B591000": "bls:B511000",
        "bls:B521000": "bls:B511000", "bls:B411000": "bls:B401000", "bls:B421000": "bls:B401000",
        "bls:B491000": "bls:B401000", "bls:B121000": "bls:B101000", "bls:B131000": "bls:B101000",
        "bls:B221000": "bls:B271000", "bls:M401400": "bls:M401600", "bls:M401500": "bls:M401600",
        "bls:M400500": "bls:M400600", "bls:M400700": "bls:M400600", "bls:N120000": "bls:N110000",
        "bls:N127000": "bls:N110000", "bls:N128000": "bls:N110000",
    ]

    /// The raw or dry row of an everyday food whose first meaning on a plate is the cooked one. A recipe states what
    /// goes into the pot.
    static let rawOf: [String: String] = [
        "bls:X820162": "bls:C352000", "bls:C352032": "bls:C352000", "bls:E401032": "bls:E401000", "bls:K110132": "bls:K110100",
        "bls:V416182": "bls:V416100", "bls:G312132": "bls:G312100", "bls:C119232": "bls:C119200", "bls:C119132": "bls:C119100",
        "bls:H730132": "bls:H725100", "bls:H730032": "bls:H730000", "bls:G770432": "bls:G770400", "bls:H742132": "bls:H742100",
        "bls:E111132": "bls:E111100", "bls:E111182": "bls:E111100",
    ]
    /// Cooked pulses, the ones also bought ready in a tin or a jar.
    static let pulses: Set<String> = ["bls:H730132", "bls:H730032", "bls:G770432", "bls:H742132"]

    /// `id | words, best first | unit:grams:Deutsch:English; ...`. Every id must be in the bundled table
    /// (`FoodEverydayTests`). Words are compared after `FoodSearchText.normalised`.
    private static let table = """
    E111100|ei;eier;hühnerei;egg;eggs|piece:55:1 Ei:1 egg
    E111132|gekochtes ei;ei gekocht;eier gekocht;hartes ei;boiled egg;ei;eier;egg|piece:55:1 Ei:1 egg
    E111182|gebratenes ei;fried egg|piece:55:1 Ei:1 egg
    E113100|eiklar;eiweiß;egg white|piece:33:1 Eiklar:1 egg white
    E112100|eigelb;egg yolk|piece:19:1 Eigelb:1 yolk
    F503100|banane;bananen;banana;bananas|piece:120:1 Banane:1 banana
    F110100|apfel;äpfel;apple;apples|piece:150:1 Apfel:1 apple
    F130100|birne;birnen;pear;pears|piece:150:1 Birne:1 pear
    F603100|orange;orangen;apfelsine;oranges|piece:150:1 Orange:1 orange
    F301100|erdbeeren;erdbeere;strawberries;strawberry|bowl:150:1 Schale:1 bowl;piece:12:1 Erdbeere:1 strawberry
    F302100|himbeeren;himbeere;raspberries|handful:60:1 Handvoll:1 handful
    F304100|heidelbeeren;heidelbeere;blaubeeren;blueberries|handful:60:1 Handvoll:1 handful
    F310100|weintrauben;trauben;weintraube;grapes|handful:100:1 Handvoll:1 handful
    G561100|tomate;tomaten;tomato;tomatoes|piece:80:1 Tomate:1 tomato
    G620100|karotte;karotten;möhre;möhren;carrot;carrots|piece:80:1 Karotte:1 carrot
    G543100|paprika;paprika rot;rote paprika;pepper|piece:150:1 Paprika:1 pepper
    G541100|paprika;paprika grün;grüne paprika|piece:150:1 Paprika:1 pepper
    G542100|paprika;paprika gelb;gelbe paprika|piece:150:1 Paprika:1 pepper
    G480100|zwiebel;zwiebeln;onion;onions|piece:80:1 Zwiebel:1 onion
    G490100|knoblauch;garlic|clove:3:1 Zehe:1 clove
    G312100|brokkoli;broccoli|portion:150:1 Portion:1 serving
    G312132|brokkoli gekocht;brokkoli;broccoli|portion:150:1 Portion:1 serving
    K110132|kartoffeln;kartoffel;kartoffeln gekocht;salzkartoffeln;potatoes;potato|piece:80:1 Kartoffel:1 potato;portion:200:1 Portion:1 serving
    K110100|kartoffeln roh;kartoffel roh;kartoffeln;kartoffel|piece:80:1 Kartoffel:1 potato
    K420100|süßkartoffel;süßkartoffeln;sweet potato|piece:200:1 Süßkartoffel:1 sweet potato
    M111300|milch;vollmilch;milk;whole milk|glass:200:1 Glas:1 glass;cup:150:1 Tasse:1 cup;tbsp:15:1 EL:1 tbsp
    M113300|h milch;haltbare milch|glass:200:1 Glas:1 glass;cup:150:1 Tasse:1 cup;tbsp:15:1 EL:1 tbsp
    C660000|hafermilch;haferdrink;oat milk;oat drink|glass:200:1 Glas:1 glass;cup:150:1 Tasse:1 cup
    H841100|sojamilch;sojadrink;soy milk|glass:200:1 Glas:1 glass;cup:150:1 Tasse:1 cup
    H800000|mandelmilch;mandeldrink;almond milk|glass:200:1 Glas:1 glass;cup:150:1 Tasse:1 cup
    Q611000|butter|tsp:5:1 TL:1 tsp;portion:10:1 Portion (Brot):1 serving (bread);tbsp:12:1 EL:1 tbsp
    M141300|joghurt;naturjoghurt;yogurt;yoghurt|cup:150:1 Becher:1 cup;tbsp:20:1 EL:1 tbsp
    M141200|joghurt;fettarmer joghurt;joghurt fettarm|cup:150:1 Becher:1 cup;tbsp:20:1 EL:1 tbsp
    M710100|skyr|cup:150:1 Portion:1 serving;tbsp:25:1 EL:1 tbsp
    M713100|magerquark;quark|pack:250:1 Becher:1 tub;tbsp:30:1 EL:1 tbsp
    M713300|quark;speisequark|pack:250:1 Becher:1 tub;tbsp:30:1 EL:1 tbsp
    M711100|körniger frischkäse;hüttenkäse;cottage cheese|cup:200:1 Becher:1 tub;tbsp:25:1 EL:1 tbsp
    M400600|käse;cheese;schnittkäse|slice:25:1 Scheibe:1 slice
    M402600|käse;gouda|slice:25:1 Scheibe:1 slice
    M401600|edamer|slice:25:1 Scheibe:1 slice
    M304600|emmentaler|slice:25:1 Scheibe:1 slice
    V416182|hähnchenbrust;hähnchen;hühnchen;huhn;chicken breast;chicken|piece:120:1 Filet:1 fillet
    V416100|hähnchenbrust roh;hähnchenbrust;hähnchen;hühnchen;huhn;chicken breast;chicken|piece:150:1 Filet:1 fillet
    V486100|putenbrust;pute;turkey|piece:150:1 Schnitzel:1 fillet
    U010100|rinderhackfleisch;rinderhack;hackfleisch;hack;minced beef;ground beef|portion:125:1 Portion:1 serving
    U040100|hackfleisch;hackfleisch gemischt;gemischtes hackfleisch;hack|portion:125:1 Portion:1 serving
    W211200|wiener;wiener würstchen|piece:50:1 Würstchen:1 sausage
    W140000|salami|slice:8:1 Scheibe:1 slice
    X820162|reis;reis gekocht;rice;cooked rice|portion:180:1 Portion:1 serving;tbsp:20:1 EL:1 tbsp
    C352000|reis roh;reis|portion:60:1 Portion:1 serving
    E401032|nudeln;nudeln gekocht;pasta;spaghetti;penne;teigwaren|portion:220:1 Portion:1 serving
    E401000|nudeln roh;nudeln;pasta;spaghetti;penne|portion:90:1 Portion:1 serving
    C133000|haferflocken;oats;oatmeal;rolled oats|tbsp:10:1 EL:1 tbsp;portion:50:1 Portion:1 serving
    C119232|couscous;couscous gekocht|portion:180:1 Portion:1 serving
    B271000|brot;mischbrot;graubrot;bread|slice:45:1 Scheibe:1 slice
    B101000|vollkornbrot;brot;wholemeal bread|slice:50:1 Scheibe:1 slice
    B311000|weißbrot;brot;white bread;bread|slice:30:1 Scheibe:1 slice
    B314000|toast;toastbrot;buttertoast|slice:25:1 Scheibe:1 slice
    B254000|toast;toastbrot|slice:25:1 Scheibe:1 slice
    B111200|vollkorntoast;toast|slice:25:1 Scheibe:1 slice
    B511000|brötchen;semmel;weizenbrötchen;bread roll;roll|piece:50:1 Brötchen:1 roll
    B401000|vollkornbrötchen;brötchen|piece:60:1 Brötchen:1 roll
    D771600|croissant|piece:60:1 Croissant:1 croissant
    Q120000|olivenöl;öl;olive oil;oil|tbsp:10:1 EL:1 tbsp;tsp:4:1 TL:1 tsp
    Q180000|rapsöl;öl;rapeseed oil|tbsp:10:1 EL:1 tbsp;tsp:4:1 TL:1 tsp
    Q320000|sonnenblumenöl;öl;sunflower oil|tbsp:10:1 EL:1 tbsp;tsp:4:1 TL:1 tsp
    H120100|walnüsse;walnuss;walnut;walnuts|handful:30:1 Handvoll:1 handful;piece:5:1 Walnuss:1 walnut
    H210100|mandeln;mandel;almonds;almond|handful:30:1 Handvoll:1 handful
    H130100|haselnüsse;haselnuss;hazelnuts|handful:30:1 Handvoll:1 handful
    H170100|cashews;cashewkerne;cashew|handful:30:1 Handvoll:1 handful
    H250100|pistazien;pistachios|handful:30:1 Handvoll:1 handful
    H880200|erdnussbutter;peanut butter|tbsp:16:1 EL:1 tbsp;tsp:8:1 TL:1 tsp
    H110800|erdnussmus;erdnussbutter;peanut butter|tbsp:16:1 EL:1 tbsp;tsp:8:1 TL:1 tsp
    S145000|nutella;nuss nougat creme;schokocreme|tbsp:20:1 EL:1 tbsp;tsp:10:1 TL:1 tsp
    S120000|honig;honey|tsp:8:1 TL:1 tsp;tbsp:20:1 EL:1 tbsp
    S132000|marmelade;konfitüre;jam|tsp:10:1 TL:1 tsp;tbsp:20:1 EL:1 tbsp
    S111000|zucker;sugar|tsp:4:1 TL:1 tsp;tbsp:12:1 EL:1 tbsp
    S530000|schokolade;milchschokolade;vollmilchschokolade;chocolate|piece:4:1 Stück:1 square;bar:100:1 Tafel:1 bar
    S560000|zartbitterschokolade;dunkle schokolade;dark chocolate;schokolade|piece:4:1 Stück:1 square;bar:100:1 Tafel:1 bar
    S361000|gummibärchen;fruchtgummi;weingummi;gummy bears|handful:30:1 Handvoll:1 handful
    K280100|chips;kartoffelchips;crisps;potato chips|handful:25:1 Handvoll:1 handful;pack:175:1 Tüte:1 bag
    N410100|kaffee;kaffee schwarz;coffee;filterkaffee|cup:150:1 Tasse:1 cup;mug:250:1 Becher:1 mug
    N414000|cappuccino|cup:180:1 Tasse:1 cup
    N720100|tee;kräutertee;tea|cup:200:1 Tasse:1 cup;mug:300:1 Becher:1 mug
    N110000|wasser;leitungswasser;water|glass:200:1 Glas:1 glass;bottle:500:1 Flasche:1 bottle
    N120000|mineralwasser;sprudel;wasser|glass:200:1 Glas:1 glass;bottle:500:1 Flasche:1 bottle
    N330000|cola;coke;coca cola|glass:200:1 Glas:1 glass;can:330:1 Dose:1 can;bottle:500:1 Flasche:1 bottle
    N331000|cola light;cola zero;diet coke;cola|glass:200:1 Glas:1 glass;can:330:1 Dose:1 can;bottle:500:1 Flasche:1 bottle
    F603600|orangensaft;o saft;orange juice|glass:200:1 Glas:1 glass
    F110600|apfelsaft;apple juice|glass:200:1 Glas:1 glass
    P163000|bier;pils;pilsner;beer|glass:300:1 Glas:1 glass;bottle:500:1 Flasche:1 bottle;can:330:1 Dose:1 can
    P151100|weizenbier;weißbier;hefeweizen;wheat beer|glass:500:1 Glas:1 glass
    P2A3000|rotwein;wein;red wine;wine|glass:150:1 Glas:1 glass
    P210000|weißwein;wein;white wine;wine|glass:150:1 Glas:1 glass
    R141100|ketchup;tomatenketchup|tbsp:17:1 EL:1 tbsp
    Q991000|mayonnaise;mayo|tbsp:15:1 EL:1 tbsp;tsp:5:1 TL:1 tsp
    R132000|senf;mustard|tsp:5:1 TL:1 tsp
    G770432|kichererbsen;kichererbsen gekocht;chickpeas|portion:120:1 Portion:1 serving
    H742132|kidneybohnen;kidney beans|portion:120:1 Portion:1 serving
    H960000|hummus|tbsp:20:1 EL:1 tbsp
    C515000|cornflakes|portion:30:1 Portion:1 serving
    C512300|müsli;muesli|portion:50:1 Portion:1 serving;tbsp:10:1 EL:1 tbsp
    T207100|seelachs|piece:150:1 Filet:1 fillet
    T410100|lachs;lachsfilet;salmon|piece:150:1 Filet:1 fillet
    T121100|thunfisch;tuna|piece:150:1 Steak:1 steak
    F502100|avocado;avocados|piece:150:1 Avocado:1 avocado
    G520100|gurke;gurken;salatgurke;cucumber|piece:400:1 Gurke:1 cucumber;slice:7:1 Scheibe:1 slice
    F606100|mandarine;mandarinen;clementine;tangerine|piece:65:1 Mandarine:1 tangerine
    F514100|kiwi;kiwis|piece:75:1 Kiwi:1 kiwi
    F203100|pfirsich;pfirsiche;peach|piece:130:1 Pfirsich:1 peach
    F220100|pflaume;pflaumen;zwetschge;zwetschgen;plum|piece:35:1 Pflaume:1 plum
    F501100|ananas;pineapple|slice:80:1 Scheibe:1 slice
    F516100|mango|piece:200:1 Mango:1 mango
    F535100|wassermelone;melone;watermelon|slice:250:1 Spalte:1 wedge
    G582100|zucchini;courgette|piece:200:1 Zucchini:1 courgette
    K701100|champignons;champignon;pilze;mushrooms|piece:15:1 Champignon:1 mushroom
    G211100|spinat;spinach|portion:150:1 Portion:1 serving
    G311100|blumenkohl;cauliflower|portion:150:1 Portion:1 serving
    G570902|mais;dosenmais;sweetcorn|tbsp:20:1 EL:1 tbsp
    H730132|linsen;linsen gekocht;lentils|portion:180:1 Portion:1 serving
    M032100|mozzarella|ball:125:1 Kugel:1 ball;slice:20:1 Scheibe:1 slice
    M012200|feta;fetakäse|pack:200:1 Packung:1 pack;portion:50:1 Portion:1 serving
    X654042|pommes;pommes frites;fries;french fries|portion:150:1 Portion:1 serving
    X912033|pizza;pizza margherita|piece:350:1 Pizza:1 pizza
    H861000|tofu|portion:125:1 Portion:1 serving
    """

    static let foods: [Food] = table.split(separator: "\n").compactMap { line in
        let cells = line.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        guard cells.count == 3 else { return nil }
        let portions = cells[2].split(separator: ";").compactMap { text -> Portion? in
            let parts = text.split(separator: ":").map(String.init)
            guard parts.count == 4, let unit = Unit(rawValue: parts[0]), let grams = Double(parts[1]) else { return nil }
            return Portion(unit: unit, grams: grams, de: parts[2], en: parts[3])
        }
        let terms = cells[1].split(separator: ";").map { FoodSearchText.tokens(String($0)).joined(separator: " ") }
        return Food(id: "bls:" + cells[0], terms: terms, portions: portions)
    }
}
