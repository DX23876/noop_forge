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
/// The amounts are typical household weights of the edible part, rounded. `docs/fork/food-data/household-weights.tsv`
/// names for each one the USDA measure it was checked against, or says that none exists; change both together
/// (`Tools/test_household_weights.py`). They are a start for the amount, never a measurement: the grams stand beside
/// every one and the wearer can type their own.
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
        /// "1 Scheibe", in the language the app speaks. German and English name the food ("1 Ei"), the others the
        /// measure ("1 rebanada").
        public func label(language: String) -> String {
            language == "de" ? de : FoodEverydayWords.label(unit, language: language) ?? en
        }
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

    /// How strongly `words` (normalised) mean each listed food: 1 for the whole term, less for its beginning. German and
    /// English words always count, another language's only while the app speaks it, since the same letters mean
    /// something else elsewhere (Spanish "pan" would answer a German "Pan...").
    static func hits(_ words: [String], language: String = FoodCatalog.nameLanguage) -> [String: Double] {
        let query = words.joined(separator: " ")
        guard !query.isEmpty else { return [:] }
        var out: [String: Double] = [:]
        var same = 0
        let foreign = FoodEverydayWords.terms(language)
        for food in foods {
            let own = foreign[food.id] ?? []
            for (index, term) in (own + food.terms).enumerated() {
                var strength: Double
                // Among rows meant by the same word the table's order decides, clearly enough that a shorter name
                // cannot turn it round.
                if term == query { strength = max(0.4, 1 - Double(same) * 0.15); same += 1 }
                else if query.count >= 2, term.hasPrefix(query) { strength = 0.5 * Double(query.count) / Double(term.count) }
                else { continue }
                // A word of the app's own language is meant before the same word of German or English.
                if !foreign.isEmpty, index >= own.count { strength *= 0.7 }
                out[food.id] = max(out[food.id] ?? 0, strength)
            }
        }
        return out
    }

    /// Whether the text is one of the listed names, whole.
    static func isTerm(_ text: String, language: String = FoodCatalog.nameLanguage) -> Bool {
        let query = FoodSearchText.tokens(text).joined(separator: " ")
        return foods.contains { $0.terms.contains(query) } || FoodEverydayWords.terms(language).values.contains { $0.contains(query) }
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
    Q611000|butter|tsp:5:1 TL:1 tsp;portion:10:1 Portion (Brot):1 serving (bread);tbsp:14:1 EL:1 tbsp
    M141300|joghurt;naturjoghurt;yogurt;yoghurt|cup:150:1 Becher:1 cup;tbsp:15:1 EL:1 tbsp
    M141200|joghurt;fettarmer joghurt;joghurt fettarm|cup:150:1 Becher:1 cup;tbsp:15:1 EL:1 tbsp
    M710100|skyr|cup:150:1 Portion:1 serving;tbsp:25:1 EL:1 tbsp
    M713100|magerquark;quark|pack:250:1 Becher:1 tub;tbsp:30:1 EL:1 tbsp
    M713300|quark;speisequark|pack:250:1 Becher:1 tub;tbsp:30:1 EL:1 tbsp
    M711100|körniger frischkäse;hüttenkäse;cottage cheese|cup:200:1 Becher:1 tub;tbsp:15:1 EL:1 tbsp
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
    Q120000|olivenöl;öl;olive oil;oil|tbsp:13:1 EL:1 tbsp;tsp:4:1 TL:1 tsp
    Q180000|rapsöl;öl;rapeseed oil|tbsp:13:1 EL:1 tbsp;tsp:4:1 TL:1 tsp
    Q320000|sonnenblumenöl;öl;sunflower oil|tbsp:13:1 EL:1 tbsp;tsp:4:1 TL:1 tsp
    H120100|walnüsse;walnuss;walnut;walnuts|handful:30:1 Handvoll:1 handful;piece:4:1 Walnuss:1 walnut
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
    H960000|hummus|tbsp:15:1 EL:1 tbsp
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
    F516100|mango|piece:280:1 Mango:1 mango
    F535100|wassermelone;melone;watermelon|slice:250:1 Spalte:1 wedge
    G582100|zucchini;courgette|piece:200:1 Zucchini:1 courgette
    K701100|champignons;champignon;pilze;mushrooms|piece:15:1 Champignon:1 mushroom
    G211100|spinat;spinach|portion:150:1 Portion:1 serving
    G311100|blumenkohl;cauliflower|portion:150:1 Portion:1 serving
    G570902|mais;dosenmais;sweetcorn|tbsp:10:1 EL:1 tbsp
    H730132|linsen;linsen gekocht;lentils|portion:180:1 Portion:1 serving
    M032100|mozzarella|ball:125:1 Kugel:1 ball;slice:20:1 Scheibe:1 slice
    M012200|feta;fetakäse|pack:200:1 Packung:1 pack;portion:50:1 Portion:1 serving
    X654042|pommes;pommes frites;fries;french fries|portion:150:1 Portion:1 serving
    X912033|pizza;pizza margherita|piece:350:1 Pizza:1 pizza
    H861000|tofu|portion:125:1 Portion:1 serving
    F201100|aprikosen;aprikose;marille;marillen;apricot;apricots|piece:35:1 Aprikose:1 apricot
    F202100|nektarine;nektarinen;nectarine|piece:130:1 Nektarine:1 nectarine
    F211100|kirschen;kirsche;süßkirschen;cherries;cherry|handful:80:1 Handvoll:1 handful;piece:8:1 Kirsche:1 cherry
    F601100|zitrone;zitronen;lemon|piece:60:1 Zitrone:1 lemon;slice:7:1 Scheibe:1 slice
    F602100|limette;limetten;lime|piece:65:1 Limette:1 lime
    F604100|grapefruit;pampelmuse|piece:250:1 Grapefruit:1 grapefruit
    F505100|feige;feigen;fig;figs|piece:50:1 Feige:1 fig
    F533100|honigmelone;melone;honeydew|slice:150:1 Spalte:1 wedge
    F532100|cantaloupe;cantaloupemelone|slice:100:1 Spalte:1 wedge
    F506100|granatapfel;granatapfelkerne;pomegranate|piece:150:1 Granatapfel (Kerne):1 pomegranate (seeds);tbsp:12:1 EL:1 tbsp
    F517100|papaya|piece:300:1 Papaya:1 papaya
    F507100|kaki;kakis;sharon;persimmon|piece:170:1 Kaki:1 persimmon
    F515100|litschi;litschis;lychee;lychees|piece:10:1 Litschi:1 lychee
    F508100|maracuja;passionsfrucht;passion fruit|piece:18:1 Maracuja:1 passion fruit
    F321100|johannisbeeren;rote johannisbeeren;red currants;currants|handful:60:1 Handvoll:1 handful
    F303100|brombeeren;brombeere;blackberries|handful:60:1 Handvoll:1 handful
    F305100|stachelbeeren;gooseberries|handful:60:1 Handvoll:1 handful
    F414400|cranberries;getrocknete cranberries;dried cranberries|handful:30:1 Handvoll:1 handful;tbsp:10:1 EL:1 tbsp
    F840100|rosinen;sultaninen;raisins|handful:30:1 Handvoll:1 handful;tbsp:10:1 EL:1 tbsp
    F504400|datteln;dattel;dates;date|piece:7:1 Dattel:1 date
    F201400|getrocknete aprikosen;trockenaprikosen;dried apricots|piece:8:1 Aprikose:1 apricot
    F505400|getrocknete feigen;trockenfeigen;dried figs|piece:15:1 Feige:1 fig
    F220400|backpflaumen;trockenpflaumen;dörrpflaumen;getrocknete pflaumen;prunes|piece:9:1 Backpflaume:1 prune
    Y843143|apfelmus;apfelkompott;apple sauce;applesauce|bowl:150:1 Schale:1 bowl;tbsp:15:1 EL:1 tbsp
    G691100|radieschen;radish;radishes|piece:10:1 Radieschen:1 radish
    G220100|staudensellerie;stangensellerie;celery|piece:40:1 Stange:1 stalk
    G103100|eisbergsalat;iceberg lettuce|portion:80:1 Portion:1 serving
    G105100|salat;kopfsalat;grüner salat;lettuce;salad|portion:50:1 Portion:1 serving
    G107100|römersalat;romana salat;romaine|portion:80:1 Portion:1 serving
    G104100|feldsalat;rapunzel;vogerlsalat;lambs lettuce|portion:50:1 Portion:1 serving
    G130100|rucola;rauke;rocket;arugula|handful:20:1 Handvoll:1 handful
    G450100|spargel;asparagus|piece:40:1 Stange:1 spear;portion:250:1 Portion:1 serving
    G613100|rote bete;rote beete;rote rübe;beetroot;beets|piece:120:1 Knolle:1 beetroot
    G510100|aubergine;auberginen;melanzani;eggplant|piece:300:1 Aubergine:1 aubergine
    G482100|frühlingszwiebel;frühlingszwiebeln;lauchzwiebel;spring onion|piece:15:1 Frühlingszwiebel:1 spring onion
    G470100|lauch;porree;leek|piece:150:1 Stange:1 leek
    G485100|schalotte;schalotten;shallot|piece:25:1 Schalotte:1 shallot
    G570132|maiskolben;zuckermais;corn on the cob|piece:120:1 Kolben (Körner):1 cob (kernels)
    G342100|weißkohl;weißkraut;kohl;cabbage|portion:150:1 Portion:1 serving
    G341100|rotkohl;rotkraut;blaukraut;red cabbage|portion:150:1 Portion:1 serving
    G343100|wirsing;savoy cabbage|portion:150:1 Portion:1 serving
    G322100|grünkohl;kale|portion:150:1 Portion:1 serving
    G321100|chinakohl;chinese cabbage|portion:150:1 Portion:1 serving
    G324100|pak choi;pak choy;bok choy|portion:150:1 Portion:1 serving
    G331100|kohlrabi|piece:200:1 Kohlrabi:1 kohlrabi
    G332100|rosenkohl;brussels sprouts|piece:19:1 Röschen:1 sprout;portion:150:1 Portion:1 serving
    G430100|fenchel;fennel|piece:230:1 Knolle:1 bulb
    G760132|erbsen;erbse;peas|portion:150:1 Portion:1 serving;tbsp:10:1 EL:1 tbsp
    G710132|grüne bohnen;bohnen grün;fisolen;buschbohnen;green beans;bohnen|portion:150:1 Portion:1 serving
    G581000|kürbis;hokkaido;hokkaidokürbis;pumpkin|portion:200:1 Portion:1 serving
    R211200|ingwer;ingwer frisch;ginger|slice:2:1 Scheibe:1 slice
    G520802|gewürzgurke;gewürzgurken;essiggurke;saure gurke;gherkin;pickle|piece:35:1 Gewürzgurke:1 gherkin
    H520800|oliven;schwarze oliven;olives;black olives|piece:4:1 Olive:1 olive
    H510802|grüne oliven;oliven grün;green olives|piece:3:1 Olive:1 olive
    G568900|dosentomaten;geschälte tomaten;tomaten dose;canned tomatoes|can:400:1 Dose:1 can
    G567702|getrocknete tomaten;tomaten getrocknet;sun dried tomatoes|piece:3:1 Tomate:1 tomato
    R160000|tomatenmark;tomato paste|tbsp:16:1 EL:1 tbsp;tsp:5:1 TL:1 tsp
    H740132|weiße bohnen;white beans|portion:120:1 Portion:1 serving
    H900900|baked beans;gebackene bohnen|portion:200:1 Portion:1 serving
    M111200|fettarme milch;milch fettarm;low fat milk;milch|glass:200:1 Glas:1 glass;cup:150:1 Tasse:1 cup;tbsp:15:1 EL:1 tbsp
    M150000|buttermilch;buttermilk|glass:200:1 Glas:1 glass
    M130300|kefir|glass:200:1 Glas:1 glass
    M2S8300|ayran|glass:200:1 Glas:1 glass;cup:250:1 Becher:1 cup
    M206200|kakao;kakaogetränk;schokomilch;chocolate milk;hot chocolate|cup:200:1 Tasse:1 cup;glass:200:1 Glas:1 glass
    M241300|fruchtjoghurt;joghurt mit früchten;fruit yogurt|cup:150:1 Becher:1 cup
    M2R8300|vanillejoghurt;vanilla yogurt|cup:150:1 Becher:1 cup
    M141500|griechischer joghurt;sahnejoghurt;joghurt 10;greek yogurt|cup:150:1 Becher:1 cup;tbsp:15:1 EL:1 tbsp
    M173800|sahne;schlagsahne;schlagobers;süße sahne;cream;whipping cream|tbsp:15:1 EL:1 tbsp;pack:200:1 Becher:1 tub
    M171500|kaffeesahne;kaffeeobers;coffee cream|tsp:5:1 TL:1 tsp
    M182400|kondensmilch;dosenmilch;condensed milk|tsp:6:1 TL:1 tsp
    M172500|saure sahne;sauerrahm;sour cream|tbsp:15:1 EL:1 tbsp;pack:200:1 Becher:1 tub
    M172700|schmand|tbsp:15:1 EL:1 tbsp;pack:200:1 Becher:1 tub
    M176800|creme fraiche;crème fraîche|tbsp:15:1 EL:1 tbsp;pack:150:1 Becher:1 tub
    M7A6800|mascarpone|tbsp:15:1 EL:1 tbsp;pack:250:1 Becher:1 tub
    M710800|frischkäse;philadelphia;cream cheese|tbsp:15:1 EL:1 tbsp;portion:30:1 Portion (Brot):1 serving (bread)
    M741600|ricotta|tbsp:15:1 EL:1 tbsp;pack:250:1 Becher:1 tub
    M306400|parmesan;grana padano|tbsp:5:1 EL (gerieben):1 tbsp (grated)
    M602600|camembert|portion:30:1 Portion:1 serving;piece:250:1 Camembert:1 camembert
    M601700|brie|portion:30:1 Portion:1 serving
    M302600|bergkäse;gruyere|slice:25:1 Scheibe:1 slice
    M501700|butterkäse|slice:25:1 Scheibe:1 slice
    M403600|tilsiter|slice:25:1 Scheibe:1 slice
    M303700|cheddar|slice:25:1 Scheibe:1 slice
    M5B1600|gorgonzola|portion:30:1 Portion:1 serving
    M502700|blauschimmelkäse;edelpilzkäse;blue cheese|portion:30:1 Portion:1 serving
    M730100|harzer;harzer käse;handkäse|piece:30:1 Käschen:1 piece
    M771600|schmelzkäse;scheiblette;scheibletten;processed cheese|slice:20:1 Scheibe:1 slice
    M524500|halloumi;grillkäse|slice:25:1 Scheibe:1 slice;pack:225:1 Packung:1 pack
    Y710142|spiegelei;spiegeleier;fried eggs|piece:50:1 Spiegelei:1 fried egg
    Y720143|rührei;rühreier;scrambled eggs|portion:120:1 Portion (2 Eier):1 serving (2 eggs)
    Y730163|omelett;omelette|piece:150:1 Omelett:1 omelette
    W424000|kochschinken;gekochter schinken;schinken;ham;cooked ham|slice:25:1 Scheibe:1 slice
    W441000|parmaschinken;prosciutto;serrano;rohschinken;schinken;parma ham|slice:15:1 Scheibe:1 slice
    U642700|speck;speckwürfel;bacon;bauchspeck;frühstücksspeck|slice:10:1 Scheibe:1 slice;portion:30:1 Portion:1 serving
    W231100|lyoner|slice:20:1 Scheibe:1 slice
    W234000|fleischwurst|slice:20:1 Scheibe:1 slice;portion:100:1 Portion:1 serving
    W231200|mortadella|slice:15:1 Scheibe:1 slice
    W254000|jagdwurst|slice:20:1 Scheibe:1 slice
    W327000|leberwurst;liver sausage;liverwurst|portion:30:1 Portion (Brot):1 serving (bread);tbsp:20:1 EL:1 tbsp
    W121100|teewurst|portion:30:1 Portion (Brot):1 serving (bread)
    W256100|leberkäse;fleischkäse;leberkas|slice:100:1 Scheibe:1 slice
    W211100|bockwurst;bockwürste|piece:100:1 Bockwurst:1 sausage
    W222172|bratwurst;bratwürste;grillwurst;rostbratwurst|piece:100:1 Bratwurst:1 sausage
    W520000|corned beef|slice:25:1 Scheibe:1 slice
    U131182|steak;rindersteak;rumpsteak;beef steak|piece:180:1 Steak:1 steak
    U131100|steak roh;rindersteak roh;raw steak|piece:220:1 Steak:1 steak
    U541082|schweineschnitzel;schnitzel natur;pork cutlet|piece:130:1 Schnitzel:1 cutlet
    U522182|kotelett;schweinekotelett;pork chop|piece:150:1 Kotelett:1 chop
    U642162|schweinebauch;pork belly|portion:150:1 Portion:1 serving
    V4B5172|hähnchenschenkel;hähnchenkeule;hähnchen unterschenkel;chicken drumstick|piece:100:1 Unterschenkel:1 drumstick
    Y560312|grillhähnchen;brathähnchen;broiler;roast chicken|portion:250:1 halbes Hähnchen:half a chicken
    Y231322|schnitzel;wiener schnitzel|piece:180:1 Schnitzel:1 schnitzel
    Y036122|frikadelle;frikadellen;bulette;buletten;fleischpflanzerl;meatball;meatballs|piece:100:1 Frikadelle:1 patty
    Y182912|gulasch;goulash|portion:300:1 Portion:1 serving
    X469743|chili con carne;chili|portion:350:1 Portion:1 serving
    Y038213|bolognese;bolognese sauce;hackfleischsoße;bolognese sosse|portion:200:1 Portion:1 serving
    X740433|spaghetti bolognese;nudeln bolognese;nudeln mit bolognese|portion:400:1 Portion:1 serving
    X740733|spaghetti carbonara;nudeln carbonara;carbonara|portion:400:1 Portion:1 serving
    X730033|lasagne;lasagna;lasagne bolognese|portion:350:1 Portion:1 serving
    E609232|tortellini|portion:250:1 Portion:1 serving
    E603032|ravioli|portion:250:1 Portion:1 serving
    K270032|gnocchi|portion:250:1 Portion:1 serving
    X711412|käsespätzle|portion:300:1 Portion:1 serving
    X711512|spätzle;spaetzle|portion:200:1 Portion:1 serving
    Y911060|hamburger;burger|piece:110:1 Hamburger:1 hamburger
    Y911160|cheeseburger|piece:120:1 Cheeseburger:1 cheeseburger
    Y921062|döner;döner kebab;kebab;kebap;dürüm|piece:350:1 Döner:1 kebab
    Y9A1040|vegetarischer döner;döner vegetarisch|piece:350:1 Döner:1 kebab
    Y384112|gyros|portion:150:1 Portion:1 serving
    Y599112|wrap;hähnchen wrap;chicken wrap|piece:220:1 Wrap:1 wrap
    X9A4000|burrito|piece:250:1 Burrito:1 burrito
    Y021512|hot dog;hotdog|piece:120:1 Hot Dog:1 hot dog
    X914133|pizza salami;salamipizza|piece:350:1 Pizza:1 pizza
    X912412|pizza prosciutto;pizza schinken|piece:350:1 Pizza:1 pizza
    X915233|pizza tonno;pizza thunfisch|piece:400:1 Pizza:1 pizza
    X9A5010|pizza hawaii|piece:400:1 Pizza:1 pizza
    Y627112|sushi;lachs sushi|piece:30:1 Stück:1 piece
    Y9A1050|falafel|piece:20:1 Falafel:1 falafel
    Y695112|fischstäbchen;fish fingers;fish sticks|piece:30:1 Fischstäbchen:1 fish finger
    T121902|thunfisch dose;dosenthunfisch;thunfisch im eigenen saft;canned tuna;thunfisch;tuna|can:130:1 Dose (abgetropft):1 can (drained)
    T410600|räucherlachs;lachs geräuchert;smoked salmon|slice:25:1 Scheibe:1 slice
    T103100|matjes;matjesfilet|piece:80:1 Filet:1 fillet
    T422100|forelle;trout|piece:80:1 Filet:1 fillet
    T204100|kabeljau;dorsch;cod|piece:150:1 Filet:1 fillet
    T753132|garnelen;garnele;shrimps;krabben;prawns;shrimp|piece:8:1 Garnele:1 prawn;portion:100:1 Portion:1 serving
    X640053|kartoffelgratin;gratin|portion:250:1 Portion:1 serving
    X634012|kartoffelpüree;kartoffelbrei;stampfkartoffeln;mashed potatoes|portion:200:1 Portion:1 serving
    X651063|bratkartoffeln;fried potatoes|portion:200:1 Portion:1 serving
    X655022|kartoffelpuffer;reibekuchen;reiberdatschi;potato pancake|piece:70:1 Puffer:1 potato pancake
    X1A2010|kartoffelsalat;potato salad|portion:200:1 Portion:1 serving
    X208312|caprese;tomate mozzarella|portion:200:1 Portion:1 serving
    X203850|griechischer salat;bauernsalat;greek salad|portion:250:1 Portion:1 serving
    X929212|pfannkuchen;eierkuchen;palatschinken;pancake;pancakes;crepe|piece:80:1 Pfannkuchen:1 pancake
    Y890342|kaiserschmarrn;kaiserschmarren|portion:250:1 Portion:1 serving
    X810033|milchreis;rice pudding|portion:250:1 Portion:1 serving
    X446643|tomatensuppe;tomatencremesuppe;tomato soup|bowl:250:1 Teller:1 bowl
    X4A1020|hühnersuppe;hühnerbrühe;chicken soup|bowl:250:1 Teller:1 bowl
    X416713|gemüsesuppe;vegetable soup|bowl:250:1 Teller:1 bowl
    X462513|linsensuppe;linseneintopf;lentil soup|bowl:350:1 Teller:1 bowl
    X449023|kartoffelsuppe;potato soup|bowl:300:1 Teller:1 bowl
    X445863|kürbissuppe;pumpkin soup|bowl:250:1 Teller:1 bowl
    X476512|tzatziki;zaziki|tbsp:20:1 EL:1 tbsp
    X372012|pesto;pesto genovese|tbsp:15:1 EL:1 tbsp
    X389000|guacamole|tbsp:15:1 EL:1 tbsp
    Y771510|kräuterquark|tbsp:30:1 EL:1 tbsp
    Q656000|kräuterbutter;knoblauchbutter;herb butter|slice:10:1 Scheibe:1 slice
    Q999000|remoulade;remouladensoße|tbsp:15:1 EL:1 tbsp
    R143000|sojasoße;sojasauce;soy sauce|tbsp:16:1 EL:1 tbsp;tsp:5:1 TL:1 tsp
    R121000|weinessig;essig;wine vinegar;vinegar|tbsp:15:1 EL:1 tbsp
    R123100|apfelessig;essig;apple cider vinegar;cider vinegar|tbsp:15:1 EL:1 tbsp
    R125000|balsamico;balsamicoessig;balsamic vinegar|tbsp:16:1 EL:1 tbsp
    R111000|salz;speisesalz;salt|tsp:6:1 TL:1 tsp
    R258100|pfeffer;schwarzer pfeffer;black pepper|tsp:2:1 TL:1 tsp
    R421100|backpulver;baking powder|tsp:4:1 TL:1 tsp;pack:15:1 Päckchen:1 sachet
    S114000|vanillezucker;vanillinzucker;vanilla sugar|pack:8:1 Päckchen:1 sachet;tsp:4:1 TL:1 tsp
    S111100|puderzucker;staubzucker;powdered sugar;icing sugar|tbsp:8:1 EL:1 tbsp
    S151100|ahornsirup;maple syrup|tbsp:20:1 EL:1 tbsp;tsp:7:1 TL:1 tsp
    S161000|pflaumenmus;powidl;plum jam|tsp:10:1 TL:1 tsp;tbsp:20:1 EL:1 tbsp
    S711000|kakaopulver;backkakao;cocoa powder|tbsp:5:1 EL:1 tbsp;tsp:2:1 TL:1 tsp
    C214100|mehl;weizenmehl;flour|tbsp:10:1 EL:1 tbsp;cup:125:1 Tasse:1 cup
    C234000|dinkelmehl;spelt flour|tbsp:10:1 EL:1 tbsp;cup:125:1 Tasse:1 cup
    C446000|speisestärke;stärke;maisstärke;cornstarch;corn starch|tbsp:8:1 EL:1 tbsp;tsp:3:1 TL:1 tsp
    C138000|haferkleie;oat bran|tbsp:6:1 EL:1 tbsp
    C118032|quinoa;quinoa gekocht|portion:180:1 Portion:1 serving
    C119132|bulgur;bulgur gekocht|portion:180:1 Portion:1 serving
    C334032|hirse;hirse gekocht;millet|portion:180:1 Portion:1 serving
    H310100|kürbiskerne;pumpkin seeds|tbsp:8:1 EL:1 tbsp;handful:30:1 Handvoll:1 handful
    H430100|sonnenblumenkerne;sunflower seeds|tbsp:9:1 EL:1 tbsp;handful:30:1 Handvoll:1 handful
    H420100|sesam;sesame|tbsp:9:1 EL:1 tbsp;tsp:3:1 TL:1 tsp
    H480100|chiasamen;chia;chia seeds|tbsp:12:1 EL:1 tbsp;tsp:4:1 TL:1 tsp
    H320100|pinienkerne;pine nuts|tbsp:8:1 EL:1 tbsp
    H410100|leinsamen;leinsaat;flaxseed;linseed|tbsp:10:1 EL:1 tbsp;tsp:3:1 TL:1 tsp
    Q901000|tahini;tahin;sesammus;sesampaste|tbsp:15:1 EL:1 tbsp;tsp:5:1 TL:1 tsp
    H110600|erdnüsse;erdnuss;peanuts;peanut|handful:30:1 Handvoll:1 handful
    H110700|gesalzene erdnüsse;erdnüsse geröstet;salted peanuts|handful:30:1 Handvoll:1 handful
    H810000|studentenfutter;nussmischung;trail mix|handful:30:1 Handvoll:1 handful
    H160100|pekannüsse;pekannuss;pecans|handful:30:1 Handvoll:1 handful
    H180100|paranüsse;paranuss;brazil nut;brazil nuts|piece:5:1 Paranuss:1 Brazil nut;handful:30:1 Handvoll:1 handful
    H190100|macadamia;macadamianüsse;macadamias|handful:30:1 Handvoll:1 handful
    H154000|kokosmilch;coconut milk|tbsp:15:1 EL:1 tbsp;can:400:1 Dose:1 can
    H150400|kokosraspel;kokosflocken;desiccated coconut|tbsp:6:1 EL:1 tbsp
    Q160000|leinöl;linseed oil;flaxseed oil|tbsp:13:1 EL:1 tbsp;tsp:4:1 TL:1 tsp
    Q550000|kokosöl;kokosfett;coconut oil|tbsp:13:1 EL:1 tbsp;tsp:4:1 TL:1 tsp
    Q683000|butterschmalz;ghee|tbsp:13:1 EL:1 tbsp;tsp:4:1 TL:1 tsp
    C558000|seitan|portion:125:1 Portion:1 serving
    H910400|veganes schnitzel;vegetarisches schnitzel;vegan schnitzel|piece:100:1 Schnitzel:1 schnitzel
    B781200|baguette;stangenbrot|slice:20:1 Scheibe:1 slice;piece:250:1 Baguette:1 baguette
    B723000|brezel;breze;brezn;laugenbrezel;laugenstange;pretzel|piece:80:1 Brezel:1 pretzel
    B780500|pumpernickel|slice:40:1 Scheibe:1 slice
    B6A2000|knäckebrot;knäcke;crispbread|slice:10:1 Scheibe:1 slice
    B881100|eiweißbrot;proteinbrot;protein bread|slice:45:1 Scheibe:1 slice
    B783012|tortilla;weizentortilla;wrap fladen;tortillas|piece:50:1 Tortilla:1 tortilla
    B782100|fladenbrot;pita;pitabrot;flatbread|piece:60:1 Pita:1 pita
    D036000|zwieback;rusk|slice:10:1 Zwieback:1 rusk
    C532700|reiswaffeln;reiswaffel;rice cakes;rice cake|piece:8:1 Reiswaffel:1 rice cake
    C518000|popcorn|handful:8:1 Handvoll:1 handful;bowl:30:1 Schale:1 bowl
    C546000|nachos;tortillachips;tortilla chips|handful:25:1 Handvoll:1 handful
    D050000|cracker;crackers;kräcker|piece:4:1 Cracker:1 cracker
    D064000|salzstangen;salzbrezeln;pretzel sticks|handful:15:1 Handvoll:1 handful;piece:2:1 Salzstange:1 stick
    D041000|erdnussflips;flips;peanut puffs|handful:15:1 Handvoll:1 handful
    S830000|müsliriegel;granola bar;cereal bar|bar:25:1 Riegel:1 bar
    D630400|butterkeks;butterkekse;kekse;keks;biscuit;biscuits;cookie;cookies|piece:5:1 Keks:1 biscuit
    D4A2000|brownie;brownies|piece:55:1 Brownie:1 brownie
    D741600|donut;donuts;doughnut|piece:60:1 Donut:1 doughnut
    D7A6000|berliner;krapfen;pfannkuchen berliner|piece:70:1 Berliner:1 doughnut
    D400400|muffin;muffins|piece:80:1 Muffin:1 muffin
    D7A5300|zimtschnecke;zimtschnecken;cinnamon roll|piece:80:1 Zimtschnecke:1 cinnamon roll
    D131200|apfelkuchen;kuchen;apple cake;cake|piece:120:1 Stück:1 piece
    D431100|marmorkuchen;rührkuchen;kuchen;marble cake|piece:70:1 Stück:1 piece
    D480200|käsekuchen;quarkkuchen;cheesecake|piece:120:1 Stück:1 piece
    D540200|apfelstrudel;strudel;apple strudel|piece:150:1 Stück:1 piece
    S241000|eis;eiscreme;speiseeis;ice cream|ball:50:1 Kugel:1 scoop;portion:100:1 Portion:1 serving
    S220000|fruchteis;sorbet|ball:50:1 Kugel:1 scoop
    R481132|vanillepudding;pudding|bowl:150:1 Schale:1 bowl
    R481232|schokoladenpudding;schokopudding;pudding;chocolate pudding|bowl:150:1 Schale:1 bowl
    S580000|weiße schokolade;white chocolate|piece:4:1 Stück:1 square;bar:100:1 Tafel:1 bar
    S610000|pralinen;praline;chocolates|piece:12:1 Praline:1 chocolate
    S420000|marzipan|piece:12:1 Stück:1 piece
    S410000|lakritz;lakritze;liquorice|handful:30:1 Handvoll:1 handful
    S311000|bonbon;bonbons;candy;hard candy|piece:5:1 Bonbon:1 sweet
    N411100|espresso|cup:30:1 Tasse:1 cup
    N418000|latte macchiato;latte|glass:250:1 Glas:1 glass
    N491000|milchkaffee;kaffee mit milch;cafe latte;coffee with milk|cup:200:1 Tasse:1 cup;mug:300:1 Becher:1 mug
    N415000|entkoffeinierter kaffee;kaffee entkoffeiniert;decaf;decaf coffee|cup:150:1 Tasse:1 cup;mug:250:1 Becher:1 mug
    N630000|schwarzer tee;schwarztee;black tea|cup:200:1 Tasse:1 cup;mug:300:1 Becher:1 mug
    N610100|grüner tee;grüntee;green tea|cup:200:1 Tasse:1 cup;mug:300:1 Becher:1 mug
    N611000|mate;mate tee|glass:200:1 Glas:1 glass;bottle:500:1 Flasche:1 bottle
    N019000|eistee;ice tea;iced tea|glass:200:1 Glas:1 glass;bottle:500:1 Flasche:1 bottle
    N312000|limonade;limo;fanta;lemonade;soda|glass:200:1 Glas:1 glass;can:330:1 Dose:1 can;bottle:500:1 Flasche:1 bottle
    N256000|apfelschorle;apfelsaftschorle|glass:200:1 Glas:1 glass;bottle:500:1 Flasche:1 bottle
    P163100|alkoholfreies bier;bier alkoholfrei;alcohol free beer|glass:300:1 Glas:1 glass;bottle:500:1 Flasche:1 bottle
    P192000|radler;alster;shandy|glass:300:1 Glas:1 glass;bottle:500:1 Flasche:1 bottle
    P2A6110|sekt;prosecco;champagner;sparkling wine|glass:100:1 Glas:1 glass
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
