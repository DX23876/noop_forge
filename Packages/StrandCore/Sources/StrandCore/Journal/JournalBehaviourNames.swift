import Foundation

// JournalBehaviourNames.swift — the journal catalogue's names in every language the app offers.
//
// Held in the core rather than in each platform's string files so iOS, macOS and Android show the same name
// for the same id by construction, and so one test can prove every id has a name in every offered language
// (`AppLanguageCatalog.offered`). Each row lists the names in the order of `AppLanguageCatalog.offered`:
// en, de, es, fr, it, pt-PT, pl, ru, zh (simplified), zh-Hant.
//
// Analysis migration required: no. Display names only.

/// Names of journal behaviours, categories, scale steps, units and amount shortcuts.
public enum JournalBehaviourNames {

    /// The language column for a BCP-47 tag or Apple catalogue code, falling back to English. Traditional
    /// Chinese is chosen for `zh-Hant` and for Taiwan, Hong Kong and Macau, as Apple's resolver does.
    public static func column(forLanguageTag tag: String) -> Int {
        let offered = AppLanguageCatalog.offered
        if let exact = offered.firstIndex(where: { $0.tag == tag || $0.appleCatalogCode == tag }) { return exact }
        let lower = tag.lowercased()
        if lower.hasPrefix("zh") {
            let traditional = ["hant", "-tw", "-hk", "-mo"].contains { lower.contains($0) }
            return offered.firstIndex { $0.tag == (traditional ? "zh-Hant" : "zh") } ?? 0
        }
        if lower.hasPrefix("pt") { return offered.firstIndex { $0.tag == "pt-PT" } ?? 0 }
        let base = String(lower.prefix { $0 != "-" && $0 != "_" })
        return offered.firstIndex { $0.tag == base } ?? 0
    }

    /// The behaviour's name, or nil for an id the catalogue does not know (a custom behaviour carries its
    /// own name).
    public static func name(_ id: String, languageTag: String) -> String? {
        behaviours[id].map { $0[column(forLanguageTag: languageTag)] }
    }

    /// The behaviour a name stands for in any offered language, case and accents ignored (the coach's tool and
    /// older screens answer by name).
    public static func id(forName name: String) -> String? {
        let folded = fold(name)
        guard !folded.isEmpty else { return nil }
        return behaviours.first { $0.value.contains { fold($0) == folded } }?.key
    }

    static func fold(_ s: String) -> String {
        s.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
    }

    public static func categoryName(_ category: JournalBehaviourCategory, languageTag: String) -> String {
        categories[category.rawValue]?[column(forLanguageTag: languageTag)] ?? category.rawValue
    }

    /// The word for step 1...5 of a feeling scale, nil outside the scale or for a non-scale id.
    public static func scaleStep(_ id: String, step: Int, languageTag: String) -> String? {
        guard (1...5).contains(step), let steps = scaleSteps[id] else { return nil }
        return steps[step - 1][column(forLanguageTag: languageTag)]
    }

    /// The emoji for step 1...5 of a feeling scale. The same in every language.
    public static func scaleEmoji(_ id: String, step: Int) -> String? {
        guard (1...5).contains(step) else { return nil }
        return scaleEmojis[id]?[step - 1]
    }

    /// The written unit: a symbol where one exists, otherwise the translated word.
    public static func unitName(_ unit: JournalUnit, languageTag: String) -> String {
        guard !unit.isSymbol else { return unit.symbol }
        return units[unit.rawValue]?[column(forLanguageTag: languageTag)] ?? unit.symbol
    }

    /// The written unit for a counted amount, in the grammatical number that amount takes ("1 drink",
    /// "2 drinks"; Polish and Russian also have their form for five and more). Symbols stay as they are.
    public static func unitName(_ unit: JournalUnit, count: Double, languageTag: String) -> String {
        guard !unit.isSymbol else { return unit.symbol }
        let col = column(forLanguageTag: languageTag)
        let other = unitName(unit, languageTag: languageTag)
        let tag = AppLanguageCatalog.offered.indices.contains(col) ? AppLanguageCatalog.offered[col].tag : "en"
        let slavic = tag == "pl" || tag == "ru"
        guard count == count.rounded(), abs(count) < 1_000_000 else {
            return tag == "pl" ? (unitsMany[unit.rawValue]?[col] ?? other) : other
        }
        let n = Int(abs(count))
        if slavic {
            if tag == "ru" ? (n % 10 == 1 && n % 100 != 11) : n == 1 { return unitsOne[unit.rawValue]?[col] ?? other }
            if (2...4).contains(n % 10) && !(12...14).contains(n % 100) { return other }
            return unitsMany[unit.rawValue]?[col] ?? other
        }
        return n == 1 ? (unitsOne[unit.rawValue]?[col] ?? other) : other
    }

    /// A named amount shortcut ("Cup of coffee"), or nil for a shortcut that is just its amount.
    public static func presetName(_ id: String, languageTag: String) -> String? {
        presets[id].map { $0[column(forLanguageTag: languageTag)] }
    }

    // MARK: - Tables (en, de, es, fr, it, pt-PT, pl, ru, zh, zh-Hant)

    static let behaviours: [String: [String]] = [
        // Drinks
        "caffeine": ["Caffeine", "Koffein", "Cafeína", "Caféine", "Caffeina", "Cafeína", "Kofeina", "Кофеин", "咖啡因", "咖啡因"],
        "caffeine_late": ["Late caffeine", "Spätes Koffein", "Cafeína tardía", "Caféine tardive", "Caffeina tardiva", "Cafeína ao fim do dia", "Późna kofeina", "Поздний кофеин", "晚间咖啡因", "晚間咖啡因"],
        "alcohol": ["Alcohol", "Alkohol", "Alcohol", "Alcool", "Alcol", "Álcool", "Alkohol", "Алкоголь", "酒精", "酒精"],
        "enough_water": ["Enough water", "Genug Wasser getrunken", "Suficiente agua", "Assez d'eau", "Acqua a sufficienza", "Água suficiente", "Wystarczająco wody", "Достаточно воды", "喝水充足", "喝水充足"],
        // Food
        "breakfast": ["Breakfast", "Frühstück", "Desayuno", "Petit-déjeuner", "Colazione", "Pequeno-almoço", "Śniadanie", "Завтрак", "早餐", "早餐"],
        "lunch": ["Lunch", "Mittagessen", "Almuerzo", "Déjeuner", "Pranzo", "Almoço", "Obiad", "Обед", "午餐", "午餐"],
        "dinner": ["Dinner", "Abendessen", "Cena", "Dîner", "Cena", "Jantar", "Kolacja", "Ужин", "晚餐", "晚餐"],
        "late_meal": ["Ate close to bedtime", "Spät gegessen", "Comida tarde", "Repas tardif", "Pasto tardivo", "Refeição tardia", "Późny posiłek", "Поздний приём пищи", "睡前进食", "睡前進食"],
        "meals_daytime": ["All meals during the day", "Alle Mahlzeiten tagsüber", "Todas las comidas de día", "Tous les repas en journée", "Tutti i pasti di giorno", "Todas as refeições de dia", "Wszystkie posiłki w ciągu dnia", "Все приёмы пищи днём", "全部餐食在白天", "全部餐食在白天"],
        "snacks": ["Snacks between meals", "Snacks zwischendurch", "Picoteo entre comidas", "Grignotage", "Spuntini tra i pasti", "Petiscos entre refeições", "Przekąski między posiłkami", "Перекусы", "两餐之间吃零食", "兩餐之間吃零食"],
        "cravings": ["Cravings", "Heißhunger", "Antojos", "Fringales", "Voglie di cibo", "Desejos de comida", "Napady głodu", "Тяга к еде", "强烈食欲", "強烈食慾"],
        "intermittent_fasting": ["Intermittent fasting", "Intervallfasten", "Ayuno intermitente", "Jeûne intermittent", "Digiuno intermittente", "Jejum intermitente", "Post przerywany", "Интервальное голодание", "间歇性断食", "間歇性斷食"],
        "keto": ["Keto diet", "Ketogene Ernährung", "Dieta cetogénica", "Régime cétogène", "Dieta chetogenica", "Dieta cetogénica", "Dieta ketogeniczna", "Кетодиета", "生酮饮食", "生酮飲食"],
        "fruit_veg": ["Fruit and vegetables", "Obst und Gemüse", "Fruta y verdura", "Fruits et légumes", "Frutta e verdura", "Fruta e legumes", "Owoce i warzywa", "Фрукты и овощи", "水果和蔬菜", "水果和蔬菜"],
        "fibre": ["Fibre", "Ballaststoffe", "Fibra", "Fibres", "Fibre", "Fibra", "Błonnik", "Клетчатка", "膳食纤维", "膳食纖維"],
        "dairy": ["Dairy", "Milchprodukte", "Lácteos", "Produits laitiers", "Latticini", "Laticínios", "Nabiał", "Молочные продукты", "乳制品", "乳製品"],
        "meat": ["Meat", "Fleisch", "Carne", "Viande", "Carne", "Carne", "Mięso", "Мясо", "肉类", "肉類"],
        "added_sugar": ["Added sugar", "Zugesetzter Zucker", "Azúcar añadido", "Sucre ajouté", "Zucchero aggiunto", "Açúcar adicionado", "Dodany cukier", "Добавленный сахар", "添加糖", "添加糖"],
        "avoided_processed": ["Avoided processed food", "Verarbeitete Lebensmittel gemieden", "Sin alimentos procesados", "Aliments transformés évités", "Evitati cibi processati", "Evitei alimentos processados", "Bez przetworzonej żywności", "Без обработанной еды", "避免加工食品", "避免加工食品"],
        "counted_calories": ["Counted calories", "Kalorien gezählt", "Calorías contadas", "Calories comptées", "Calorie contate", "Calorias contadas", "Liczenie kalorii", "Подсчёт калорий", "计算卡路里", "計算卡路里"],
        "protein": ["Protein", "Eiweiß", "Proteína", "Protéines", "Proteine", "Proteína", "Białko", "Белок", "蛋白质", "蛋白質"],
        "fat": ["Fat", "Fett", "Grasa", "Lipides", "Grassi", "Gordura", "Tłuszcz", "Жиры", "脂肪", "脂肪"],
        "carbs": ["Carbohydrates", "Kohlenhydrate", "Carbohidratos", "Glucides", "Carboidrati", "Hidratos de carbono", "Węglowodany", "Углеводы", "碳水化合物", "碳水化合物"],
        "takeout": ["Takeaway food", "Essen zum Mitnehmen", "Comida para llevar", "Plats à emporter", "Cibo da asporto", "Comida take-away", "Jedzenie na wynos", "Еда навынос", "外卖", "外賣"],
        // Supplements
        "magnesium": ["Magnesium", "Magnesium", "Magnesio", "Magnésium", "Magnesio", "Magnésio", "Magnez", "Магний", "镁", "鎂"],
        "zinc": ["Zinc", "Zink", "Zinc", "Zinc", "Zinco", "Zinco", "Cynk", "Цинк", "锌", "鋅"],
        "vitamin_d": ["Vitamin D", "Vitamin D", "Vitamina D", "Vitamine D", "Vitamina D", "Vitamina D", "Witamina D", "Витамин D", "维生素D", "維生素D"],
        "multivitamin": ["Multivitamin", "Multivitamin", "Multivitamínico", "Multivitamines", "Multivitaminico", "Multivitamínico", "Multiwitamina", "Мультивитамины", "复合维生素", "綜合維生素"],
        "fish_oil": ["Fish oil (omega-3)", "Fischöl (Omega-3)", "Aceite de pescado (omega-3)", "Huile de poisson (oméga-3)", "Olio di pesce (omega-3)", "Óleo de peixe (ómega-3)", "Olej rybi (omega-3)", "Рыбий жир (омега-3)", "鱼油（Omega-3）", "魚油（Omega-3）"],
        "creatine": ["Creatine", "Kreatin", "Creatina", "Créatine", "Creatina", "Creatina", "Kreatyna", "Креатин", "肌酸", "肌酸"],
        "probiotic": ["Probiotic", "Probiotikum", "Probiótico", "Probiotique", "Probiotico", "Probiótico", "Probiotyk", "Пробиотик", "益生菌", "益生菌"],
        "melatonin": ["Melatonin", "Melatonin", "Melatonina", "Mélatonine", "Melatonina", "Melatonina", "Melatonina", "Мелатонин", "褪黑素", "褪黑激素"],
        "ashwagandha": ["Ashwagandha", "Ashwagandha", "Ashwagandha", "Ashwagandha", "Ashwagandha", "Ashwagandha", "Ashwagandha", "Ашваганда", "南非醉茄", "南非醉茄"],
        "rhodiola": ["Rhodiola", "Rhodiola", "Rhodiola", "Rhodiola", "Rodiola", "Rhodiola", "Różeniec górski", "Родиола", "红景天", "紅景天"],
        "cbd": ["CBD", "CBD", "CBD", "CBD", "CBD", "CBD", "CBD", "CBD", "CBD", "CBD"],
        // Medication
        "adhd_medication": ["ADHD medication", "ADHS-Medikament", "Medicación para el TDAH", "Médicament TDAH", "Farmaco per l'ADHD", "Medicação para a PHDA", "Lek na ADHD", "Препарат от СДВГ", "ADHD药物", "ADHD藥物"],
        "pain_relief": ["Painkiller or anti-inflammatory", "Schmerz- oder Entzündungsmittel", "Analgésico o antiinflamatorio", "Antidouleur ou anti-inflammatoire", "Antidolorifico o antinfiammatorio", "Analgésico ou anti-inflamatório", "Lek przeciwbólowy lub przeciwzapalny", "Обезболивающее или противовоспалительное", "止痛药或消炎药", "止痛藥或消炎藥"],
        // Sleep and evening
        "screen_in_bed": ["Screen in bed", "Bildschirm im Bett", "Pantalla en la cama", "Écran au lit", "Schermo a letto", "Ecrã na cama", "Ekran w łóżku", "Экран в постели", "在床上看屏幕", "在床上看螢幕"],
        "read_in_bed": ["Read in bed (no screen)", "Im Bett gelesen (ohne Bildschirm)", "Leer en la cama (sin pantalla)", "Lecture au lit (sans écran)", "Lettura a letto (senza schermo)", "Ler na cama (sem ecrã)", "Czytanie w łóżku (bez ekranu)", "Чтение в постели (без экрана)", "在床上阅读（无屏幕）", "在床上閱讀（無螢幕）"],
        "sleep_sounds": ["Sounds while sleeping", "Geräusche beim Schlafen", "Sonidos al dormir", "Sons pendant le sommeil", "Suoni durante il sonno", "Sons durante o sono", "Dźwięki podczas snu", "Звуки во время сна", "睡觉时听声音", "睡覺時聽聲音"],
        "earplugs": ["Earplugs", "Ohrstöpsel", "Tapones para los oídos", "Bouchons d'oreilles", "Tappi per le orecchie", "Tampões para os ouvidos", "Zatyczki do uszu", "Беруши", "耳塞", "耳塞"],
        "shared_bed": ["Shared bed", "Bett geteilt", "Cama compartida", "Lit partagé", "Letto condiviso", "Cama partilhada", "Wspólne łóżko", "Общая постель", "与人同床", "與人同床"],
        "sexual_activity": ["Sex or masturbation", "Sex oder Selbstbefriedigung", "Sexo o masturbación", "Sexe ou masturbation", "Sesso o masturbazione", "Sexo ou masturbação", "Seks lub masturbacja", "Секс или мастурбация", "性生活或自慰", "性生活或自慰"],
        // Movement and recovery
        "zone2": ["Zone 2 training", "Zone-2-Training", "Entrenamiento en zona 2", "Entraînement en zone 2", "Allenamento in zona 2", "Treino na zona 2", "Trening w strefie 2", "Тренировка в зоне 2", "二区训练", "二區訓練"],
        "stretching": ["Stretching", "Dehnen", "Estiramientos", "Étirements", "Stretching", "Alongamentos", "Rozciąganie", "Растяжка", "拉伸", "伸展"],
        "sauna": ["Sauna", "Sauna", "Sauna", "Sauna", "Sauna", "Sauna", "Sauna", "Сауна", "桑拿", "桑拿"],
        "cold_exposure": ["Cold shower or ice bath", "Kalte Dusche oder Eisbad", "Ducha fría o baño de hielo", "Douche froide ou bain glacé", "Doccia fredda o bagno nel ghiaccio", "Duche frio ou banho de gelo", "Zimny prysznic lub kąpiel lodowa", "Холодный душ или ледяная ванна", "冷水澡或冰浴", "冷水澡或冰浴"],
        "hyperbaric": ["Hyperbaric chamber", "Überdruckkammer", "Cámara hiperbárica", "Caisson hyperbare", "Camera iperbarica", "Câmara hiperbárica", "Komora hiperbaryczna", "Барокамера", "高压氧舱", "高壓氧艙"],
        "meditation": ["Meditation", "Meditation", "Meditación", "Méditation", "Meditazione", "Meditação", "Medytacja", "Медитация", "冥想", "冥想"],
        "breathing": ["Breathing exercise", "Atemübung", "Ejercicio de respiración", "Exercice de respiration", "Esercizio di respirazione", "Exercício de respiração", "Ćwiczenie oddechowe", "Дыхательное упражнение", "呼吸练习", "呼吸練習"],
        "outdoors": ["Time outdoors", "Zeit im Freien", "Tiempo al aire libre", "Temps dehors", "Tempo all'aperto", "Tempo ao ar livre", "Czas na zewnątrz", "Время на улице", "户外时间", "戶外時間"],
        "morning_light": ["Morning sunlight", "Morgenlicht", "Luz solar matutina", "Lumière du matin", "Luce del mattino", "Luz da manhã", "Poranne światło", "Утренний свет", "晨光", "晨光"],
        "nap": ["Nap", "Nickerchen", "Siesta", "Sieste", "Pisolino", "Sesta", "Drzemka", "Дневной сон", "小睡", "小睡"],
        // Body and health
        "sick": ["Sick", "Krank", "Enfermedad", "Maladie", "Malattia", "Doença", "Choroba", "Болезнь", "生病", "生病"],
        "bloating": ["Bloating", "Blähungen", "Hinchazón", "Ballonnements", "Gonfiore", "Inchaço", "Wzdęcia", "Вздутие", "腹胀", "腹脹"],
        "palpitations": ["Palpitations", "Herzklopfen", "Palpitaciones", "Palpitations", "Palpitazioni", "Palpitações", "Kołatanie serca", "Сердцебиение", "心悸", "心悸"],
        "headache": ["Headache", "Kopfschmerzen", "Dolor de cabeza", "Mal de tête", "Mal di testa", "Dor de cabeça", "Ból głowy", "Головная боль", "头痛", "頭痛"],
        "migraine": ["Migraine", "Migräne", "Migraña", "Migraine", "Emicrania", "Enxaqueca", "Migrena", "Мигрень", "偏头痛", "偏頭痛"],
        // Mind and mood
        "mood": ["Mood", "Stimmung", "Estado de ánimo", "Humeur", "Umore", "Humor", "Nastrój", "Настроение", "心情", "心情"],
        "tension": ["Tension", "Anspannung", "Tensión", "Tension", "Tensione", "Tensão", "Napięcie", "Напряжение", "紧张感", "緊張感"],
        "energy": ["Energy", "Energie", "Energía", "Énergie", "Energia", "Energia", "Energia", "Энергия", "精力", "精力"],
        "emotionally_stable": ["Emotionally stable", "Emotional stabil", "Estabilidad emocional", "Stabilité émotionnelle", "Stabilità emotiva", "Estabilidade emocional", "Stabilność emocjonalna", "Эмоциональная стабильность", "情绪稳定", "情緒穩定"],
        "motivated": ["Motivated", "Motiviert", "Motivación", "Motivation", "Motivazione", "Motivação", "Motywacja", "Мотивация", "有动力", "有動力"],
        "goal_progress": ["Progress on a goal", "Fortschritt bei einem Ziel", "Progreso en un objetivo", "Progrès sur un objectif", "Progressi su un obiettivo", "Progresso num objetivo", "Postęp w realizacji celu", "Прогресс в цели", "目标有进展", "目標有進展"],
        "challenges": ["Challenges", "Herausforderungen", "Retos", "Défis", "Sfide", "Desafios", "Wyzwania", "Трудности", "遇到挑战", "遇到挑戰"],
        "learned_something": ["Learned something", "Etwas gelernt", "Aprendizaje", "Apprentissage", "Apprendimento", "Aprendizagem", "Nauka czegoś nowego", "Новые знания", "学到新东西", "學到新東西"],
        "gratitude": ["Gratitude", "Dankbarkeit", "Gratitud", "Gratitude", "Gratitudine", "Gratidão", "Wdzięczność", "Благодарность", "感恩", "感恩"],
        "wrote_thoughts": ["Wrote down thoughts", "Gedanken aufgeschrieben", "Escribir pensamientos", "Pensées écrites", "Pensieri scritti", "Pensamentos escritos", "Zapisane myśli", "Записи мыслей", "写下想法", "寫下想法"],
        "therapy": ["Therapy session", "Therapie-Sitzung", "Sesión de terapia", "Séance de thérapie", "Seduta di terapia", "Sessão de terapia", "Sesja terapii", "Сеанс терапии", "心理咨询", "心理諮詢"],
        "life_in_control": ["Life in control", "Leben im Griff", "Vida bajo control", "Vie sous contrôle", "Vita sotto controllo", "Vida sob controlo", "Kontrola nad życiem", "Жизнь под контролем", "生活在掌控中", "生活在掌控中"],
        "optimism": ["Optimism", "Zuversicht", "Optimismo", "Optimisme", "Ottimismo", "Otimismo", "Optymizm", "Оптимизм", "乐观", "樂觀"],
        "enough_resources": ["Enough resources for my goals", "Genug Ressourcen für meine Ziele", "Recursos suficientes para mis objetivos", "Ressources suffisantes pour mes objectifs", "Risorse sufficienti per i miei obiettivi", "Recursos suficientes para os meus objetivos", "Wystarczające zasoby na moje cele", "Достаточно ресурсов для целей", "有足够资源实现目标", "有足夠資源實現目標"],
        // Life and surroundings
        "social_contact": ["Contact with family or friends", "Kontakt mit Familie oder Freunden", "Contacto con familia o amigos", "Contact avec famille ou amis", "Contatto con famiglia o amici", "Contacto com família ou amigos", "Kontakt z rodziną lub przyjaciółmi", "Общение с семьёй или друзьями", "与家人或朋友联系", "與家人或朋友聯繫"],
        "social_life": ["Fulfilling social life", "Erfülltes Sozialleben", "Vida social plena", "Vie sociale épanouie", "Vita sociale appagante", "Vida social preenchida", "Satysfakcjonujące życie towarzyskie", "Насыщенная социальная жизнь", "社交生活充实", "社交生活充實"],
        "home_office": ["Worked from home", "Homeoffice", "Teletrabajo", "Télétravail", "Lavoro da casa", "Teletrabalho", "Praca zdalna", "Работа из дома", "居家办公", "居家辦公"],
        "travel": ["Travel", "Reise", "Viaje", "Voyage", "Viaggio", "Viagem", "Podróż", "Поездка", "出行", "出行"],
        "single": ["Single", "Single", "Sin pareja", "Célibataire", "Single", "Sem parceiro", "Singiel", "Без пары", "单身", "單身"],
    ]

    static let categories: [String: [String]] = [
        "drinks": ["Drinks", "Getränke", "Bebidas", "Boissons", "Bevande", "Bebidas", "Napoje", "Напитки", "饮品", "飲品"],
        "food": ["Food", "Essen", "Comida", "Alimentation", "Cibo", "Alimentação", "Jedzenie", "Еда", "饮食", "飲食"],
        "supplements": ["Supplements", "Nahrungsergänzung", "Suplementos", "Compléments", "Integratori", "Suplementos", "Suplementy", "Добавки", "补充剂", "補充劑"],
        "medication": ["Medication", "Medikamente", "Medicación", "Médicaments", "Farmaci", "Medicação", "Leki", "Лекарства", "药物", "藥物"],
        "sleepEvening": ["Sleep and evening", "Schlaf und Abend", "Sueño y noche", "Sommeil et soirée", "Sonno e sera", "Sono e noite", "Sen i wieczór", "Сон и вечер", "睡眠与晚间", "睡眠與晚間"],
        "movement": ["Movement and recovery", "Bewegung und Erholung", "Movimiento y recuperación", "Mouvement et récupération", "Movimento e recupero", "Movimento e recuperação", "Ruch i regeneracja", "Движение и восстановление", "运动与恢复", "運動與恢復"],
        "body": ["Body and health", "Körper und Gesundheit", "Cuerpo y salud", "Corps et santé", "Corpo e salute", "Corpo e saúde", "Ciało i zdrowie", "Тело и здоровье", "身体与健康", "身體與健康"],
        "mind": ["Mind and mood", "Kopf und Stimmung", "Mente y ánimo", "Esprit et humeur", "Mente e umore", "Mente e humor", "Umysł i nastrój", "Разум и настроение", "心理与情绪", "心理與情緒"],
        "life": ["Life and surroundings", "Alltag und Umfeld", "Vida y entorno", "Vie et entourage", "Vita e ambiente", "Vida e ambiente", "Życie i otoczenie", "Жизнь и окружение", "生活与环境", "生活與環境"],
        "cycle": ["Cycle", "Zyklus", "Ciclo", "Cycle", "Ciclo", "Ciclo", "Cykl", "Цикл", "周期", "週期"],
        "other": ["Other", "Sonstiges", "Otros", "Autres", "Altro", "Outros", "Inne", "Другое", "其他", "其他"],
    ]

    /// Steps 1...5 of each feeling scale; step 1 is the low end.
    static let scaleSteps: [String: [[String]]] = [
        "mood": [
            ["Very low", "Niedergeschlagen", "Muy decaído", "Très bas", "Molto giù", "Muito em baixo", "Bardzo źle", "Очень плохо", "很低落", "很低落"],
            ["Low", "Gedrückt", "Decaído", "Bas", "Giù", "Em baixo", "Słabo", "Плохо", "低落", "低落"],
            ["Okay", "Neutral", "Normal", "Neutre", "Normale", "Normal", "Neutralnie", "Нормально", "一般", "一般"],
            ["Good", "Gut", "Bien", "Bien", "Bene", "Bem", "Dobrze", "Хорошо", "不错", "不錯"],
            ["Very good", "Sehr gut", "Muy bien", "Très bien", "Molto bene", "Muito bem", "Bardzo dobrze", "Отлично", "很好", "很好"],
        ],
        "tension": [
            ["Very calm", "Ganz ruhig", "Muy tranquilo", "Très calme", "Molto calmo", "Muito calmo", "Pełny spokój", "Очень спокойно", "非常平静", "非常平靜"],
            ["Calm", "Ruhig", "Tranquilo", "Calme", "Calmo", "Calmo", "Spokój", "Спокойно", "平静", "平靜"],
            ["Somewhat tense", "Etwas angespannt", "Algo tenso", "Un peu tendu", "Un po' teso", "Algo tenso", "Lekkie napięcie", "Немного напряжённо", "有点紧张", "有點緊張"],
            ["Tense", "Angespannt", "Tenso", "Tendu", "Teso", "Tenso", "Napięcie", "Напряжённо", "紧张", "緊張"],
            ["Very tense", "Stark angespannt", "Muy tenso", "Très tendu", "Molto teso", "Muito tenso", "Silne napięcie", "Очень напряжённо", "非常紧张", "非常緊張"],
        ],
        "energy": [
            ["Exhausted", "Erschöpft", "Agotado", "Épuisé", "Esausto", "Exausto", "Wyczerpanie", "Без сил", "筋疲力尽", "筋疲力盡"],
            ["Tired", "Müde", "Cansado", "Fatigué", "Stanco", "Cansado", "Zmęczenie", "Усталость", "疲惫", "疲憊"],
            ["Okay", "Normal", "Normal", "Normal", "Normale", "Normal", "Normalnie", "Нормально", "一般", "一般"],
            ["Energetic", "Fit", "Con energía", "En forme", "In forma", "Com energia", "Energia", "Бодро", "有精神", "有精神"],
            ["Full of energy", "Voller Energie", "Lleno de energía", "Plein d'énergie", "Pieno di energia", "Cheio de energia", "Pełnia energii", "Много энергии", "精力充沛", "精力充沛"],
        ],
    ]

    static let scaleEmojis: [String: [String]] = [
        "mood": ["😞", "😕", "😐", "🙂", "😄"],
        "tension": ["😌", "🙂", "😐", "😬", "😣"],
        "energy": ["🪫", "😴", "😐", "🙂", "⚡️"],
    ]

    static let units: [String: [String]] = [
        "drinks": ["drinks", "Getränke", "bebidas", "verres", "drink", "bebidas", "porcje", "порции", "杯", "杯"],
    ]

    /// The unit for exactly one (Russian: 1, 21, 31 …).
    static let unitsOne: [String: [String]] = [
        "drinks": ["drink", "Getränk", "bebida", "verre", "drink", "bebida", "porcja", "порция", "杯", "杯"],
    ]

    /// The Polish and Russian form for five and more (and Polish fractions); the other columns repeat `units`.
    static let unitsMany: [String: [String]] = [
        "drinks": ["drinks", "Getränke", "bebidas", "verres", "drink", "bebidas", "porcji", "порций", "杯", "杯"],
    ]

    static let presets: [String: [String]] = [
        "coffee_cup": ["Cup of coffee", "Tasse Kaffee", "Taza de café", "Tasse de café", "Tazza di caffè", "Chávena de café", "Filiżanka kawy", "Чашка кофе", "一杯咖啡", "一杯咖啡"],
        "espresso": ["Espresso", "Espresso", "Espresso", "Expresso", "Espresso", "Expresso", "Espresso", "Эспрессо", "意式浓缩", "義式濃縮"],
        "tea_cup": ["Cup of tea", "Tasse Tee", "Taza de té", "Tasse de thé", "Tazza di tè", "Chávena de chá", "Filiżanka herbaty", "Чашка чая", "一杯茶", "一杯茶"],
        "cola": ["Cola", "Cola", "Refresco de cola", "Cola", "Cola", "Cola", "Cola", "Кола", "可乐", "可樂"],
        "energy_drink": ["Energy drink", "Energy-Drink", "Bebida energética", "Boisson énergisante", "Energy drink", "Bebida energética", "Napój energetyczny", "Энергетик", "能量饮料", "能量飲料"],
        "beer_large": ["Large beer", "Großes Bier", "Cerveza grande", "Grande bière", "Birra grande", "Cerveja grande", "Duże piwo", "Большое пиво", "大杯啤酒", "大杯啤酒"],
        "beer_small": ["Small beer", "Kleines Bier", "Cerveza pequeña", "Petite bière", "Birra piccola", "Cerveja pequena", "Małe piwo", "Маленькое пиво", "小杯啤酒", "小杯啤酒"],
        "wine_glass": ["Glass of wine", "Glas Wein", "Copa de vino", "Verre de vin", "Bicchiere di vino", "Copo de vinho", "Kieliszek wina", "Бокал вина", "一杯葡萄酒", "一杯葡萄酒"],
        "spirit_shot": ["Shot of spirits", "Schnaps", "Chupito", "Petit verre d'alcool fort", "Bicchierino di superalcolico", "Shot de destilado", "Kieliszek wódki", "Рюмка крепкого", "一小杯烈酒", "一小杯烈酒"],
    ]
}
