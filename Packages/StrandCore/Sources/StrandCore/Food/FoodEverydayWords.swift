import Foundation

// i18n: table search words and measure names in the app languages the BLS food names do not cover

/// The everyday words of `FoodEveryday` in the app languages the bundled BLS table has no names in, and what a household
/// measure is called there. The table names its foods in German and English, so without these a Spanish wearer who
/// types "huevo" finds nothing at all.
enum FoodEverydayWords {
    /// "1 rebanada"; nil where the food itself is named (German, English).
    static func label(_ unit: FoodEveryday.Unit, language: String) -> String? {
        guard let column = columns.firstIndex(of: language), let names = labels[unit] else { return nil }
        return "1 " + names[column]
    }

    /// Normalised words per food of one language, empty for German and English.
    static func terms(_ language: String) -> [String: [String]] { byLanguage[language] ?? [:] }

    private static let columns = ["es", "fr", "it", "pl", "pt", "ru", "zh"]

    private static let labels: [FoodEveryday.Unit: [String]] = [
        .piece: ["unidad", "pièce", "pezzo", "sztuka", "unidade", "штука", "个"],
        .slice: ["rebanada", "tranche", "fetta", "plaster", "fatia", "ломтик", "片"],
        .glass: ["vaso", "verre", "bicchiere", "szklanka", "copo", "стакан", "玻璃杯"],
        .cup: ["taza", "tasse", "tazza", "filiżanka", "chávena", "чашка", "杯"],
        .mug: ["tazón", "mug", "tazza grande", "kubek", "caneca", "кружка", "大杯"],
        .bowl: ["bol", "bol", "ciotola", "miska", "tigela", "миска", "碗"],
        .tbsp: ["cda.", "c. à s.", "cucchiaio", "łyżka", "c. de sopa", "ст. л.", "汤匙"],
        .tsp: ["cdta.", "c. à c.", "cucchiaino", "łyżeczka", "c. de chá", "ч. л.", "茶匙"],
        .handful: ["puñado", "poignée", "manciata", "garść", "punhado", "горсть", "把"],
        .bottle: ["botella", "bouteille", "bottiglia", "butelka", "garrafa", "бутылка", "瓶"],
        .can: ["lata", "boîte", "lattina", "puszka", "lata", "банка", "罐"],
        .portion: ["porción", "portion", "porzione", "porcja", "porção", "порция", "份"],
        .pack: ["paquete", "paquet", "confezione", "opakowanie", "embalagem", "упаковка", "包"],
        .ball: ["bola", "boule", "pallina", "kulka", "bola", "шарик", "球"],
        .clove: ["diente", "gousse", "spicchio", "ząbek", "dente", "зубчик", "瓣"],
        .bar: ["barra", "barre", "barretta", "baton", "barra", "батончик", "条"],
        .scoop: ["medida", "mesure", "misurino", "miarka", "medida", "мерная ложка", "勺"],
    ]

    /// `id | es | fr | it | pl | pt | ru | zh`, words separated by `;`, best first, with the forms that stand after a
    /// number or "of" where they differ.
    private static let table = """
    E111100|huevo;huevos|œuf;œufs;oeuf;oeufs|uovo;uova|jajko;jajka;jajek;jajo;jajkiem;jajkami|ovo;ovos|яйцо;яйца;яиц;яйцом;яйцами|鸡蛋;蛋
    E111132|huevo cocido;huevo duro;huevos cocidos|œuf dur;oeuf dur;œufs durs|uovo sodo;uova sode|jajko gotowane;jajko na twardo|ovo cozido;ovos cozidos|вареное яйцо;яйцо вареное|煮鸡蛋;水煮蛋
    E111182|||||||煎蛋;荷包蛋
    Y710142|huevo frito;huevos fritos|œuf au plat;oeuf au plat|uovo al tegamino;uovo fritto|jajko sadzone;jajka sadzone|ovo estrelado;ovo frito|яичница;глазунья|
    Y720143|huevos revueltos|œufs brouillés;oeufs brouillés|uova strapazzate|jajecznica;jajecznicy|ovos mexidos|болтунья;яичница болтунья|炒鸡蛋;炒蛋
    Y730163|tortilla francesa|omelette|frittata;omelette|omlet|omelete|омлет|煎蛋卷
    E113100|clara;claras;clara de huevo|blanc d œuf;blancs d œufs|albume;albumi|białko jajka;białka|clara de ovo;claras|яичный белок;белок|蛋白;蛋清
    E112100|yema;yemas;yema de huevo|jaune d œuf;jaunes d œufs|tuorlo;tuorli|żółtko;żółtka|gema;gemas|желток;желтка|蛋黄
    F503100|plátano;plátanos;banana|banane;bananes|banana;banane|banan;banany;bananów;banana;bananem|banana;bananas|банан;банана;бананы;бананов;бананом|香蕉
    F110100|manzana;manzanas|pomme;pommes|mela;mele|jabłko;jabłka;jabłek|maçã;maçãs|яблоко;яблока;яблоки;яблок|苹果
    F130100|pera;peras|poire;poires|pera;pere|gruszka;gruszki;gruszek|pera;peras|груша;груши;груш|梨
    F603100|naranja;naranjas|orange;oranges|arancia;arance|pomarańcza;pomarańcze;pomarańczy|laranja;laranjas|апельсин;апельсина;апельсины|橙子;橙
    F606100|mandarina;mandarinas|mandarine;mandarines;clémentine;clémentines|mandarino;mandarini;clementina|mandarynka;mandarynki;mandarynek|tangerina;tangerinas;mandarina|мандарин;мандарина;мандарины|橘子;桔子
    F301100|fresas;fresa|fraises;fraise|fragole;fragola|truskawki;truskawka;truskawek|morangos;morango|клубника;клубники|草莓
    F302100|frambuesas;frambuesa|framboises;framboise|lamponi;lampone|maliny;malina;malin|framboesas;framboesa|малина;малины|树莓;覆盆子
    F304100|arándanos;arándano|myrtilles;myrtille|mirtilli;mirtillo|borówki;borówka;borówek;jagody|mirtilos;mirtilo|черника;черники;голубика|蓝莓
    F303100|moras;mora|mûres;mûre|more;mora|jeżyny;jeżyn|amoras;amora|ежевика;ежевики|黑莓
    F310100|uvas;uva|raisins;raisin;raisin frais|uva|winogrona;winogron|uvas;uva|виноград;винограда|葡萄
    F203100|melocotón;melocotones;durazno|pêche;pêches|pesca;pesche|brzoskwinia;brzoskwinie;brzoskwini|pêssego;pêssegos|персик;персика;персики|桃子;桃
    F202100|nectarina;nectarinas|nectarine;nectarines|pesca noce;nettarina;nettarine|nektarynka;nektarynki|nectarina;nectarinas|нектарин;нектарина|油桃
    F201100|albaricoque;albaricoques;damasco|abricot;abricots|albicocca;albicocche|morela;morele;moreli|alperce;alperces;damasco|абрикос;абрикоса;абрикосы|杏
    F220100|ciruela;ciruelas|prune;prunes|prugna;prugne;susina|śliwka;śliwki;śliwek|ameixa;ameixas|слива;сливы;слив|李子
    F211100|cerezas;cereza|cerises;cerise|ciliegie;ciliegia|czereśnie;czereśni;wiśnie|cerejas;cereja|черешня;черешни;вишня;вишни|樱桃;车厘子
    F514100|kiwi;kiwis|kiwi;kiwis|kiwi|kiwi|kiwi;kiwis|киви|猕猴桃;奇异果
    F501100|piña;ananás|ananas|ananas|ananas;ananasa|ananás;abacaxi|ананас;ананаса|菠萝;凤梨
    F516100|mango;mangos|mangue;mangues|mango|mango|manga;mangas|манго|芒果
    F535100|sandía|pastèque|anguria;cocomero|arbuz;arbuza|melancia|арбуз;арбуза|西瓜
    F533100|melón|melon|melone|melon;melona|melão|дыня;дыни|哈密瓜;甜瓜
    F601100|limón;limones|citron;citrons|limone;limoni|cytryna;cytryny|limão;limões|лимон;лимона;лимоном|柠檬
    F602100|lima;limas|citron vert|lime|limonka;limonki|lima;limas|лайм;лайма|青柠
    F604100|pomelo;toronja|pamplemousse|pompelmo|grejpfrut;grejpfruta|toranja|грейпфрут;грейпфрута|西柚;葡萄柚
    F502100|aguacate;aguacates;palta|avocat;avocats|avocado|awokado|abacate;abacates|авокадо|牛油果;鳄梨
    F506100|granada;granadas|grenade;grenades|melagrana;melograno|granat;granatu|romã;romãs|гранат;граната|石榴
    F505100|higo;higos|figue;figues|fico;fichi|figa;figi|figo;figos|инжир|无花果
    F507100|caqui;caquis|kaki;kakis|cachi;caco|kaki|dióspiro;dióspiros;caqui|хурма;хурмы|柿子
    F840100|pasas;uvas pasas|raisins secs|uvetta;uva passa|rodzynki;rodzynek|passas;uvas passas|изюм;изюма|葡萄干
    F504400|dátiles;dátil|dattes;datte|datteri;dattero|daktyle;daktyl;daktyli|tâmaras;tâmara|финики;финик;фиников|椰枣;枣
    F220400|ciruelas pasas|pruneaux;pruneau|prugne secche|suszone śliwki;śliwki suszone|ameixas secas|чернослив;чернослива|西梅干;西梅
    Y843143|compota de manzana;puré de manzana|compote de pommes;compote|purea di mele;composta di mele|mus jabłkowy|puré de maçã;compota de maçã|яблочное пюре|苹果泥
    G561100|tomate;tomates|tomate;tomates|pomodoro;pomodori|pomidor;pomidory;pomidora;pomidorów;pomidorem;pomidorami|tomate;tomates|помидор;помидоры;помидора;помидоров;томат;помидором;помидорами|番茄;西红柿
    G620100|zanahoria;zanahorias|carotte;carottes|carota;carote|marchew;marchewka;marchewki;marchwi|cenoura;cenouras|морковь;моркови;морковка|胡萝卜
    G543100|pimiento;pimientos;pimiento rojo|poivron;poivrons;poivron rouge|peperone;peperoni|papryka;papryki;czerwona papryka|pimento;pimentos;pimento vermelho|болгарский перец;сладкий перец;перец красный|彩椒;红椒;甜椒
    G541100|pimiento verde|poivron vert|peperone verde|zielona papryka|pimento verde|зеленый перец|青椒
    G480100|cebolla;cebollas|oignon;oignons|cipolla;cipolle|cebula;cebule;cebuli|cebola;cebolas|лук;лука;луковица|洋葱
    G490100|ajo;ajos|ail|aglio|czosnek;czosnku|alho|чеснок;чеснока|大蒜;蒜
    G312132|brócoli;brócoli cocido|brocoli;brocolis;brocoli cuit|broccoli;broccoli cotti|brokuły;brokuł;brokułów;brokuły gotowane|brócolos;brócolis|брокколи;брокколи вареная|西兰花
    G312100|brócoli crudo;brócoli|brocoli cru;brocoli|broccoli crudi;broccoli|brokuły surowe;brokuły|brócolos crus;brócolos|брокколи сырая;брокколи|生西兰花;西兰花
    G311100|coliflor|chou fleur|cavolfiore|kalafior;kalafiora|couve flor|цветная капуста;цветной капусты|花菜;菜花
    G342100|repollo;col|chou;chou blanc|cavolo cappuccio;cavolo;verza|kapusta;kapusty|couve;repolho|капуста;капусты;белокочанная капуста|卷心菜;圆白菜;包菜
    G321100|col china|chou chinois|cavolo cinese|kapusta pekińska|couve chinesa|пекинская капуста|大白菜;白菜
    G324100|pak choi|pak choï;pak choi|pak choi|pak choi|pak choi|пак чой|小白菜;青菜;上海青
    G211100|espinacas;espinaca|épinards;épinard|spinaci|szpinak;szpinaku|espinafres;espinafre|шпинат;шпината|菠菜
    G105100|lechuga;ensalada|laitue;salade|lattuga;insalata|sałata;sałaty;sałatą|alface;salada|салат;салат листовой|生菜
    G130100|rúcula|roquette|rucola|rukola;rukoli|rúcula|руккола;рукколы|芝麻菜
    G520100|pepino;pepinos|concombre;concombres|cetriolo;cetrioli|ogórek;ogórki;ogórka;ogórków;ogórkiem|pepino;pepinos|огурец;огурцы;огурца;огурцов;огурцом;огурцами|黄瓜
    G520802|pepinillo;pepinillos|cornichon;cornichons|cetriolino;cetriolini|ogórek kiszony;ogórki kiszone;ogórek konserwowy|pickle;pickles|соленый огурец;соленые огурцы|酸黄瓜
    G582100|calabacín;calabacines|courgette;courgettes|zucchina;zucchine|cukinia;cukinii|curgete;curgetes;abobrinha|кабачок;кабачка;цукини|西葫芦
    G510100|berenjena;berenjenas|aubergine;aubergines|melanzana;melanzane|bakłażan;bakłażana|beringela;beringelas|баклажан;баклажана|茄子
    G581000|calabaza|potiron;courge;potimarron|zucca|dynia;dyni|abóbora|тыква;тыквы|南瓜
    G450100|espárragos;espárrago|asperges;asperge|asparagi;asparago|szparagi;szparagów|espargos;espargo|спаржа;спаржи|芦笋
    G470100|puerro;puerros|poireau;poireaux|porro;porri|por;pora|alho francês;alho poró|лук порей;порей|韭葱
    G220100|apio|céleri;céleri branche|sedano|seler naciowy;selera naciowego|aipo|сельдерей;сельдерея|芹菜
    G613100|remolacha|betterave;betteraves|barbabietola;barbabietole|burak;buraki;buraka;buraków|beterraba;beterrabas|свекла;свеклы|甜菜根
    G691100|rábano;rábanos|radis|ravanello;ravanelli|rzodkiewka;rzodkiewki;rzodkiewek|rabanete;rabanetes|редис;редиса|樱桃萝卜
    G430100|hinojo|fenouil|finocchio;finocchi|fenkuł;koper włoski|funcho|фенхель|茴香
    G760132|guisantes;arvejas|petits pois;pois|piselli|groszek;groszku;groszek zielony|ervilhas|зеленый горошек;горошек;горошка|豌豆;青豆
    G710132|judías verdes|haricots verts|fagiolini|fasolka szparagowa;fasolki szparagowej|feijão verde|стручковая фасоль;стручковой фасоли|四季豆
    G570902|maíz|maïs|mais|kukurydza;kukurydzy|milho|кукуруза;кукурузы|玉米
    K701100|champiñones;champiñón;setas|champignons;champignon|funghi;champignon|pieczarki;pieczarka;pieczarek|cogumelos;cogumelo|шампиньоны;шампиньонов;грибы;грибов|蘑菇
    K110132|patatas;patata;papas;patatas cocidas|pommes de terre;pomme de terre;patates|patate;patata;patate lesse|ziemniaki;ziemniak;ziemniaków;ziemniaka;ziemniakami|batatas;batata;batatas cozidas|картофель;картофеля;картошка;картошки;картошкой;картофелем|土豆;马铃薯
    K110100|patatas crudas;patatas;patata|pommes de terre crues;pommes de terre|patate crude;patate|ziemniaki surowe;ziemniaki|batatas cruas;batatas|картофель сырой;картофель|生土豆;土豆
    K420100|batata;boniato|patate douce;patates douces|patata dolce;patate dolci|batat;bataty;batata;słodki ziemniak|batata doce|батат;батата|红薯;地瓜
    X634012|puré de patatas|purée;purée de pommes de terre|purè;purè di patate|puree ziemniaczane;ziemniaki puree|puré de batata|картофельное пюре|土豆泥
    X654042|patatas fritas;papas fritas|frites|patatine fritte;patate fritte|frytki;frytek|batatas fritas|картофель фри;картошка фри|薯条
    H520800|aceitunas;aceituna;aceitunas negras|olives;olive;olives noires|olive;oliva;olive nere|oliwki;oliwek;czarne oliwki|azeitonas;azeitona|маслины;маслин;оливки|橄榄
    R160000|concentrado de tomate|concentré de tomate|concentrato di pomodoro|koncentrat pomidorowy;koncentratu pomidorowego|concentrado de tomate|томатная паста;томатной пасты|番茄膏
    M111300|leche;leche entera|lait;lait entier|latte;latte intero|mleko;mleka;mlekiem|leite;leite gordo|молоко;молока;молоком|牛奶;全脂牛奶
    M111200|leche semidesnatada;leche desnatada|lait demi écrémé|latte parzialmente scremato|mleko półtłuste;mleko 1.5|leite meio gordo|молоко нежирное|低脂牛奶
    C660000|bebida de avena;leche de avena|lait d avoine;boisson à l avoine|latte d avena;bevanda d avena|mleko owsiane;napój owsiany|bebida de aveia;leite de aveia|овсяное молоко|燕麦奶
    H841100|bebida de soja;leche de soja|lait de soja|latte di soia|mleko sojowe;napój sojowy|bebida de soja;leite de soja|соевое молоко|豆浆;豆奶
    H800000|bebida de almendra;leche de almendra|lait d amande|latte di mandorla|mleko migdałowe;napój migdałowy|bebida de amêndoa;leite de amêndoa|миндальное молоко|杏仁奶
    Q611000|mantequilla|beurre|burro|masło;masła;masłem|manteiga|масло сливочное;сливочное масло;сливочного масла;масло;маслом;сливочным маслом|黄油
    M141300|yogur;yogur natural|yaourt;yaourt nature|yogurt;yogurt bianco|jogurt;jogurt naturalny;jogurtu;jogurtem|iogurte;iogurte natural|йогурт;йогурта;йогуртом|酸奶
    M141500|yogur griego|yaourt grec;yaourt à la grecque|yogurt greco|jogurt grecki|iogurte grego|греческий йогурт|希腊酸奶
    M130300|kéfir|kéfir|kefir|kefir;kefiru|kefir|кефир;кефира|开菲尔
    M713100|queso fresco batido|fromage blanc|quark|twaróg chudy;twaróg;twarogu;twarogiem|queijo quark|творог обезжиренный;творог;творога;творогом|
    M711100|requesón|cottage;fromage cottage|fiocchi di latte|serek wiejski;serka wiejskiego|queijo cottage|творог зерненый|茅屋奶酪
    M173800|nata;nata para montar;crema de leche|crème liquide;crème;crème entière|panna;panna fresca|śmietanka;śmietanki;śmietana kremówka|natas;creme de leite|сливки;сливок|淡奶油;奶油
    M172500|crema agria;nata agria|crème aigre|panna acida|śmietana;śmietany;kwaśna śmietana;śmietaną|natas azedas|сметана;сметаны;сметаной|酸奶油
    M176800|crème fraîche|crème fraîche;crème épaisse|crème fraîche|crème fraîche|crème fraîche||
    M400600|queso|fromage|formaggio|ser;sera;ser żółty;sera żółtego;serem;serem żółtym|queijo|сыр;сыра;сыром|奶酪;芝士
    M402600|queso gouda|gouda|gouda|gouda|queijo gouda|гауда|高达奶酪
    M304600|queso emmental|emmental|emmental;emmentaler|ementaler|queijo emental|эмменталь|
    M306400|parmesano;queso parmesano|parmesan|parmigiano;grana|parmezan;parmezanu|parmesão;queijo parmesão|пармезан;пармезана|帕玛森芝士
    M710800|queso crema;queso de untar|fromage frais;fromage à tartiner|formaggio spalmabile|serek śmietankowy;serek|queijo creme|сливочный сыр;творожный сыр|奶油奶酪
    M032100|mozzarella|mozzarella|mozzarella|mozzarella;mozzarelli|mozarela|моцарелла;моцареллы|马苏里拉
    M012200|queso feta|feta|feta|feta;fety|queijo feta|фета;феты;брынза|羊奶酪
    V416182|pechuga de pollo;pollo|blanc de poulet;poulet;filet de poulet|petto di pollo;pollo|pierś z kurczaka;kurczak;kurczaka;piersi z kurczaka;kurczakiem|peito de frango;frango|куриная грудка;курица;курицы;куриное филе;курицей|鸡胸肉;鸡肉
    V416100|pechuga de pollo cruda;pechuga de pollo;pollo|blanc de poulet cru;blanc de poulet;poulet|petto di pollo crudo;petto di pollo;pollo|surowa pierś z kurczaka;pierś z kurczaka|peito de frango cru;peito de frango|сырая куриная грудка;куриная грудка|生鸡胸肉;鸡胸肉
    V486100|pavo;pechuga de pavo|dinde;escalope de dinde|tacchino;petto di tacchino|indyk;indyka;pierś z indyka|peru;peito de peru|индейка;индейки|火鸡;火鸡胸
    U010100|carne picada;carne picada de ternera;carne molida|viande hachée;bœuf haché;boeuf haché;steak haché|carne macinata;macinato;manzo macinato|mielona wołowina;wołowina mielona;mięso mielone;mięsa mielonego|carne picada;carne moída|говяжий фарш;фарш;фарша|牛肉末;肉末
    U131182|bistec;filete de ternera;entrecot|steak;entrecôte;bifteck|bistecca|stek;steki;steka|bife|стейк;стейка|牛排
    U522182|chuleta;chuleta de cerdo|côte de porc;côtelette|braciola|kotlet schabowy;schab|costeleta;costeleta de porco|свиная отбивная;отбивная|猪排
    W424000|jamón;jamón cocido;jamón york|jambon;jambon blanc;jambon cuit|prosciutto cotto;prosciutto|szynka;szynki;szynka gotowana;szynką|fiambre;presunto cozido|ветчина;ветчины;ветчиной|火腿
    W441000|jamón serrano;jamón ibérico|jambon cru;jambon de parme|prosciutto crudo|szynka parmeńska|presunto|прошутто;хамон|帕尔玛火腿
    W140000|salami;salchichón|saucisson;salami|salame|salami|salame|салями;сервелат;колбасой;колбаса|萨拉米
    U642700|bacon;panceta;beicon|lardons;bacon;lard|pancetta;bacon;speck|boczek;boczku;bekon|bacon;toucinho|бекон;бекона;сало|培根
    W211200|salchicha;salchichas|saucisse;saucisses;knack|würstel|parówka;parówki;parówek|salsicha;salsichas|сосиска;сосиски;сосисок|香肠
    W222172|salchicha a la parrilla|saucisse grillée;chipolata|salsiccia;salsicce|kiełbasa;kiełbasy;kiełbaski|salsicha grelhada;linguiça|жареная колбаска;купаты|烤肠
    T410100|salmón|saumon;pavé de saumon|salmone|łosoś;łososia;łososiem|salmão|лосось;лосося;семга;семги;лососем|三文鱼;鲑鱼
    T410600|salmón ahumado|saumon fumé|salmone affumicato|łosoś wędzony|salmão fumado|копченый лосось;копченая семга|烟熏三文鱼
    T121902|atún;atún en lata;atún al natural|thon;thon en boîte|tonno;tonno in scatola;tonno al naturale|tuńczyk;tuńczyka;tuńczyk w puszce;tuńczykiem|atum;atum em lata|тунец;тунца;тунцом|金枪鱼;金枪鱼罐头
    T204100|bacalao|cabillaud;morue|merluzzo|dorsz;dorsza|bacalhau|треска;трески|鳕鱼
    T753132|gambas;langostinos;camarones|crevettes;crevette|gamberetti;gamberi;gambero|krewetki;krewetek|camarões;camarão;gambas|креветки;креветок|虾;虾仁
    X820162|arroz;arroz cocido;arroz blanco|riz;riz cuit|riso;riso cotto;riso bollito|ryż;ryż gotowany;ryżu;ryżem|arroz;arroz cozido|рис;рис вареный;риса;рисом|米饭;白米饭;饭
    C352000|arroz crudo;arroz|riz cru;riz|riso crudo;riso|ryż suchy;ryż surowy;ryż|arroz cru;arroz|рис сухой;рис|大米;生米
    E401032|pasta;macarrones;espaguetis;pasta cocida|pâtes;pâtes cuites;spaghettis|pasta;spaghetti;penne;pasta cotta|makaron;makaron gotowany;makaronu;spaghetti;makaronem|massa;esparguete;macarrão;massa cozida|макароны;макароны вареные;макарон;спагетти;макаронами|意大利面;意面
    E401000|pasta seca;pasta cruda;pasta;macarrones;espaguetis|pâtes crues;pâtes sèches;pâtes|pasta cruda;pasta secca;pasta;spaghetti|makaron suchy;makaron surowy;makaron|massa crua;massa;esparguete|макароны сухие;макароны;спагетти|生意大利面;意大利面
    C133000|avena;copos de avena|flocons d avoine;avoine|fiocchi d avena;avena|płatki owsiane;płatków owsianych;owsianka|flocos de aveia;aveia|овсяные хлопья;овсянка;овсянки;геркулес|燕麦片;燕麦
    C119232|cuscús|couscous;semoule|cous cous;couscous|kuskus|cuscuz|кускус|库斯库斯
    C118032|quinoa;quinoa cocida|quinoa;quinoa cuit|quinoa;quinoa cotta|komosa ryżowa;quinoa|quinoa;quinoa cozida|киноа|藜麦
    B311000|pan;pan blanco|pain;pain blanc|pane;pane bianco|chleb;chleb pszenny;biały chleb;chleba;chlebem|pão;pão branco|хлеб;белый хлеб;хлеба;хлебом|面包;白面包
    B101000|pan integral|pain complet|pane integrale|chleb razowy;chleb pełnoziarnisty|pão integral|цельнозерновой хлеб|全麦面包
    B271000|pan de centeno|pain de seigle|pane di segale|chleb żytni;chleb mieszany;chleba żytniego|pão de centeio|ржаной хлеб;черный хлеб|黑麦面包
    B314000|pan de molde;tostada;tostadas|pain de mie;toast;toasts|pancarrè;pane in cassetta;toast|chleb tostowy;tost;tosty|pão de forma;torrada;torradas|тостовый хлеб;тост;тосты|吐司
    B511000|panecillo;bollo|petit pain;petits pains|panino;rosetta|bułka;bułki;bułek;bułkę;bułką|pãozinho;pão de trigo;carcaça|булочка;булочки;булка|小面包;餐包
    B781200|baguette;barra de pan|baguette|baguette|bagietka;bagietki|baguete;baguette|багет;багета|法棍
    B783012|tortilla de trigo|tortilla de blé|tortilla;piadina|tortilla pszenna;tortilla|tortilha de trigo|тортилья|墨西哥薄饼
    D771600|cruasán;cruasanes;croissant|croissant;croissants|cornetto;croissant;brioche|croissant;rogalik|croissant;croissants|круассан;круассана|羊角包;可颂
    C515000|cereales;copos de maíz|corn flakes;céréales|cereali;corn flakes|płatki kukurydziane|flocos de milho;cereais|кукурузные хлопья|玉米片
    C512300|muesli|muesli|muesli|musli|muesli|мюсли|什锦麦片;麦片
    C214100|harina;harina de trigo|farine;farine de blé|farina;farina di grano;farina 00|mąka;mąki;mąka pszenna;mąki pszennej|farinha;farinha de trigo|мука;муки;пшеничная мука;пшеничной муки|面粉
    C446000|maicena;almidón de maíz;fécula de maíz|maïzena;fécule de maïs|amido di mais;maizena|skrobia kukurydziana;mąka ziemniaczana|amido de milho;maizena|крахмал;крахмала;кукурузный крахмал|玉米淀粉;淀粉
    Q120000|aceite de oliva;aceite|huile d olive;huile|olio d oliva;olio;olio extravergine|oliwa;oliwa z oliwek;oliwy;oliwy z oliwek|azeite;óleo|оливковое масло;оливкового масла|橄榄油;油
    Q180000|aceite de colza|huile de colza|olio di colza|olej rzepakowy;olej;oleju;oleju rzepakowego|óleo de colza|рапсовое масло|菜籽油
    Q320000|aceite de girasol|huile de tournesol|olio di girasole;olio di semi|olej słonecznikowy;oleju słonecznikowego|óleo de girassol|подсолнечное масло;подсолнечного масла;растительное масло;растительного масла|葵花籽油
    H120100|nueces;nuez|noix|noci;noce|orzechy włoskie;orzech włoski;orzechów włoskich|nozes;noz|грецкие орехи;грецкий орех;грецких орехов|核桃
    H210100|almendras;almendra|amandes;amande|mandorle;mandorla|migdały;migdałów;migdał|amêndoas;amêndoa|миндаль;миндаля|杏仁;巴旦木
    H130100|avellanas;avellana|noisettes;noisette|nocciole;nocciola|orzechy laskowe;orzechów laskowych|avelãs;avelã|фундук;фундука|榛子
    H170100|anacardos;anacardo|noix de cajou;cajou|anacardi;anacardo|orzechy nerkowca;nerkowce;nerkowców|cajus;castanha de caju|кешью|腰果
    H250100|pistachos;pistacho|pistaches;pistache|pistacchi;pistacchio|pistacje;pistacji|pistácios;pistácio|фисташки;фисташек|开心果
    H110600|cacahuetes;cacahuete;maní|cacahuètes;cacahuète|arachidi;arachide|orzeszki ziemne;orzeszków ziemnych;fistaszki|amendoins;amendoim|арахис;арахиса|花生
    H880200|crema de cacahuete;mantequilla de cacahuete;mantequilla de maní|beurre de cacahuète|burro di arachidi;burro d arachidi|masło orzechowe;masła orzechowego|manteiga de amendoim|арахисовая паста;арахисовой пасты;арахисовое масло|花生酱
    S145000|crema de cacao;nocilla|pâte à tartiner|crema di nocciole;crema spalmabile|krem czekoladowy;krem orzechowy|creme de avelã|шоколадная паста;шоколадно ореховая паста|榛子酱;巧克力酱
    S120000|miel|miel|miele|miód;miodu;miodem|mel|мед;меда;медом|蜂蜜
    S132000|mermelada|confiture|marmellata;confettura|dżem;dżemu;konfitura;dżemem|doce de fruta;compota;geleia|варенье;варенья;джем;джема;вареньем;джемом|果酱
    S111000|azúcar|sucre|zucchero|cukier;cukru;cukrem|açúcar|сахар;сахара;сахаром|糖;白糖
    S530000|chocolate;chocolate con leche|chocolat;chocolat au lait|cioccolato;cioccolato al latte;cioccolata|czekolada;czekolada mleczna;czekolady|chocolate;chocolate de leite|шоколад;молочный шоколад;шоколада|巧克力;牛奶巧克力
    S560000|chocolate negro;chocolate amargo|chocolat noir|cioccolato fondente|gorzka czekolada;czekolada gorzka;gorzkiej czekolady|chocolate negro;chocolate preto|темный шоколад;горький шоколад|黑巧克力
    S361000|gominolas;ositos de goma|bonbons gélifiés;oursons|caramelle gommose;orsetti gommosi|żelki;żelków|gomas|мармелад;жевательный мармелад|软糖
    K280100|patatas chips;chips|chips|patatine;chips|chipsy;czipsy;chipsów|batatas fritas de pacote|чипсы;чипсов|薯片
    S241000|helado|glace;crème glacée|gelato|lody;lodów|gelado;sorvete|мороженое;мороженого|冰淇淋
    D630400|galletas;galleta|biscuits;biscuit;petit beurre|biscotti;biscotto|herbatniki;herbatnik;ciastka;ciastko|bolachas;bolacha;biscoito|печенье;печенья|饼干
    D131200|tarta de manzana;tarta;pastel;bizcocho|gâteau aux pommes;gâteau|torta di mele;torta|szarlotka;ciasto;jabłecznik|bolo de maçã;bolo|яблочный пирог;пирог;торт|苹果蛋糕;蛋糕
    N410100|café;café solo|café;café noir|caffè;caffè americano|kawa;kawa czarna;kawy|café|кофе;черный кофе|咖啡;黑咖啡
    N411100|café espresso;espresso|expresso;espresso|caffè espresso;espresso;caffè|espresso|café expresso;expresso;bica|эспрессо|浓缩咖啡;意式浓缩
    N414000|capuchino|cappuccino|cappuccino|cappuccino|cappuccino|капучино|卡布奇诺
    N491000|café con leche|café au lait|caffellatte;caffè latte|kawa z mlekiem|café com leite;galão;meia de leite|кофе с молоком|拿铁;牛奶咖啡
    N630000|té negro;té|thé noir;thé|tè nero;tè|czarna herbata;herbata;herbaty|chá preto;chá|черный чай;чай;чая|红茶;茶
    N610100|té verde|thé vert|tè verde|zielona herbata;zielonej herbaty|chá verde|зеленый чай;зеленого чая|绿茶
    N720100|infusión|tisane;infusion|tisana|herbata ziołowa|tisana;infusão|травяной чай|花草茶
    N110000|agua|eau|acqua|woda;wody|água|вода;воды|水
    N120000|agua mineral;agua con gas|eau minérale;eau gazeuse|acqua minerale;acqua frizzante|woda mineralna;wody mineralnej|água mineral;água com gás|минеральная вода|矿泉水
    N330000|coca;refresco de cola|coca|coca|coca;kola|coca|кола;колы;кока кола|可乐
    F603600|zumo de naranja;jugo de naranja|jus d orange|succo d arancia;spremuta d arancia|sok pomarańczowy;soku pomarańczowego|sumo de laranja;suco de laranja|апельсиновый сок;апельсинового сока|橙汁
    F110600|zumo de manzana;jugo de manzana|jus de pomme|succo di mela|sok jabłkowy;soku jabłkowego|sumo de maçã;suco de maçã|яблочный сок;яблочного сока|苹果汁
    P163000|cerveza;caña|bière|birra|piwo;piwa|cerveja|пиво;пива|啤酒
    P2A3000|vino tinto;vino|vin rouge;vin|vino rosso;vino|wino czerwone;wino;wina;czerwonego wina|vinho tinto;vinho|красное вино;вино;вина|红酒;葡萄酒
    P210000|vino blanco|vin blanc|vino bianco|wino białe;białego wina|vinho branco|белое вино|白葡萄酒
    R141100|kétchup|ketchup|ketchup|ketchup;keczup;ketchupem|ketchup|кетчуп;кетчупа;кетчупом|番茄酱;番茄沙司
    Q991000|mayonesa|mayonnaise|maionese|majonez;majonezu;majonezem|maionese|майонез;майонеза;майонезом|蛋黄酱;沙拉酱
    R132000|mostaza|moutarde|senape|musztarda;musztardy|mostarda|горчица;горчицы|芥末酱
    R143000|salsa de soja|sauce soja|salsa di soia|sos sojowy;sosu sojowego|molho de soja|соевый соус;соевого соуса|酱油;生抽
    R121000|vinagre|vinaigre|aceto|ocet;octu|vinagre|уксус;уксуса|醋
    R111000|sal|sel|sale|sól;soli|sal|соль;соли|盐
    R258100|pimienta;pimienta negra|poivre;poivre noir|pepe;pepe nero|pieprz;pieprzu;czarny pieprz|pimenta;pimenta preta|черный перец;перец молотый;перец|胡椒;黑胡椒
    R421100|levadura química;polvo de hornear|levure chimique|lievito per dolci;lievito in polvere|proszek do pieczenia;proszku do pieczenia|fermento em pó|разрыхлитель;разрыхлителя|泡打粉
    S114000|azúcar vainillado|sucre vanillé|zucchero vanigliato|cukier waniliowy;cukru waniliowego|açúcar baunilhado|ванильный сахар;ванильного сахара|香草糖
    S711000|cacao en polvo;cacao|cacao en poudre;cacao|cacao in polvere;cacao;cacao amaro|kakao;kakao w proszku|cacau em pó;cacau|какао порошок;какао|可可粉
    G770432|garbanzos;garbanzos cocidos|pois chiches|ceci|ciecierzyca;ciecierzycy|grão de bico|нут;нута|鹰嘴豆
    H742132|alubias rojas;frijoles;judías rojas|haricots rouges|fagioli rossi;fagioli borlotti|czerwona fasola;fasola czerwona|feijão vermelho;feijão|красная фасоль;фасоль;фасоли|红腰豆
    H740132|alubias;judías blancas;alubias blancas|haricots blancs|fagioli;fagioli cannellini;fagioli bianchi|biała fasola;fasola;fasoli|feijão branco|белая фасоль|白豆;白芸豆
    H730132|lentejas;lentejas cocidas|lentilles;lentilles cuites|lenticchie|soczewica;soczewicy|lentilhas|чечевица;чечевицы|扁豆
    H960000|humus|houmous|hummus|hummus;hummusu|húmus|хумус;хумуса|鹰嘴豆泥
    H861000|tofu|tofu|tofu|tofu|tofu|тофу|豆腐
    X912033|pizza;pizza margarita|pizza;pizza margherita|pizza;pizza margherita|pizza;pizzy|pizza;pizza margherita|пицца;пиццы|披萨;比萨
    Y911060|hamburguesa|hamburger;burger|hamburger|hamburger;burger|hambúrguer|гамбургер;бургер|汉堡;汉堡包
    Y921062|kebab|kebab;döner|kebab|kebab;kebaba|kebab;kebap|шаурма;шаурмы;кебаб;донер|土耳其烤肉
    Y627112|sushi|sushi;sushis|sushi|sushi|sushi|суши|寿司
    X730033|lasaña|lasagnes;lasagne|lasagne;lasagna|lasagne;lazania|lasanha|лазанья;лазаньи|千层面
    X740433|espaguetis a la boloñesa|spaghettis bolognaise;pâtes bolognaise|spaghetti al ragù;pasta al ragù|spaghetti bolognese|esparguete à bolonhesa|спагетти болоньезе|肉酱面;肉酱意面
    Y695112|palitos de pescado|bâtonnets de poisson;poisson pané|bastoncini di pesce|paluszki rybne;paluszków rybnych|douradinhos|рыбные палочки;рыбных палочек|鱼条
    """

    private static let byLanguage: [String: [String: [String]]] = {
        var out: [String: [String: [String]]] = [:]
        for line in table.split(separator: "\n") {
            let cells = line.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            guard cells.count == columns.count + 1 else { assertionFailure("\(line)"); continue }
            for (language, cell) in zip(columns, cells.dropFirst()) where !cell.isEmpty {
                out[language, default: [:]]["bls:" + cells[0]] = cell.split(separator: ";").map {
                    FoodSearchText.tokens(String($0)).joined(separator: " ")
                }
            }
        }
        return out
    }()
}
