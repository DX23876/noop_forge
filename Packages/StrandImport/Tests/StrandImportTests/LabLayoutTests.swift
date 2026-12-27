import XCTest
@testable import StrandImport

/// One invented sheet in every layout: each order of the columns, each way to separate them, with a header line and without,
/// in every language. What is measured is the recognition of columns, not of single sheets. Handing a line back is allowed,
/// a wrong value is not.
final class LabLayoutTests: XCTestCase {
    struct Row { var key: String, value: String, unit: String, low: String, high: String, flag: String, previous: String }
    static let rows: [Row] = [
        Row(key: "haemoglobin", value: "11,8", unit: "g/dL", low: "12,0", high: "16,0", flag: "L", previous: "12,4"),
        Row(key: "ferritin", value: "212", unit: "ng/mL", low: "15", high: "150", flag: "H", previous: "187"),
        Row(key: "tsh", value: "2,41", unit: "mIU/L", low: "0,27", high: "4,20", flag: "", previous: "1,96"),
        Row(key: "fasting_glucose", value: "104", unit: "mg/dL", low: "74", high: "99", flag: "H", previous: "93"),
        Row(key: "ldl", value: "141", unit: "mg/dL", low: "", high: "116", flag: "H", previous: "128"),
        Row(key: "potassium", value: "4,3", unit: "mmol/L", low: "3,5", high: "5,1", flag: "", previous: "4,6"),
        Row(key: "vitamin_d", value: "31,6", unit: "ng/mL", low: "30,0", high: "100,0", flag: "", previous: "22,9"),
    ]
    /// Names in the order of the rows, then the header words: test, result, unit, reference, flag, previous, method, material, low, high.
    static let words: [String: (names: [String], header: [String], method: String, material: String)] = [
        "en": (["Hemoglobin", "Ferritin", "TSH", "Glucose", "LDL Cholesterol", "Potassium", "Vitamin D"], ["Test", "Result", "Units", "Reference Range", "Flag", "Previous", "Method", "Specimen", "Low", "High"], "CLIA", "Serum"),
        "de": (["Hämoglobin", "Ferritin", "TSH", "Glukose", "LDL-Cholesterin", "Kalium", "Vitamin D"], ["Untersuchung", "Ergebnis", "Einheit", "Referenzbereich", "Bew.", "Vorwert", "Methode", "Material", "von", "bis"], "CLIA", "Serum"),
        "es": (["Hemoglobina", "Ferritina", "TSH", "Glucosa", "Colesterol LDL", "Potasio", "Vitamina D"], ["Prueba", "Resultado", "Unidades", "Valores de referencia", "Ind.", "Anterior", "Método", "Muestra", "Mín", "Máx"], "Quimioluminiscencia", "Suero"),
        "fr": (["Hémoglobine", "Ferritine", "TSH", "Glucose", "LDL-cholestérol", "Potassium", "Vitamine D"], ["Analyse", "Résultat", "Unité", "Valeurs de référence", "Ind.", "Antériorité", "Méthode", "Prélèvement", "Min", "Max"], "Chimiluminescence", "Sérum"),
        "it": (["Emoglobina", "Ferritina", "TSH", "Glucosio", "Colesterolo LDL", "Potassio", "Vitamina D"], ["Esame", "Risultato", "Unità", "Intervallo di riferimento", "Segn.", "Precedente", "Metodo", "Materiale", "Min", "Max"], "Chemiluminescenza", "Siero"),
        "pt": (["Hemoglobina", "Ferritina", "TSH", "Glicose", "Colesterol LDL", "Potássio", "Vitamina D"], ["Análise", "Resultado", "Unidade", "Valores de referência", "Ind.", "Anterior", "Método", "Produto", "Mín", "Máx"], "Quimioluminescência", "Soro"),
        "pl": (["Hemoglobina", "Ferrytyna", "TSH", "Glukoza", "Cholesterol LDL", "Potas", "Witamina D"], ["Badanie", "Wynik", "Jednostka", "Zakres referencyjny", "Flaga", "Poprzedni", "Metoda", "Materiał", "Dolna", "Górna"], "chemiluminescencja", "surowica"),
        "ru": (["Гемоглобин", "Ферритин", "ТТГ", "Глюкоза", "Холестерин ЛПНП", "Калий", "Витамин D"], ["Исследование", "Результат", "Ед. изм.", "Референсные значения", "Флаг", "Предыдущий", "Метод", "Материал", "Мин", "Макс"], "ИХЛА", "сыворотка"),
        "zh": (["血红蛋白", "铁蛋白", "促甲状腺激素", "葡萄糖", "低密度脂蛋白胆固醇", "钾", "维生素D"], ["项目", "结果", "单位", "参考区间", "提示", "上次结果", "方法", "标本", "下限", "上限"], "化学发光法", "血清"),
        "hant": (["血紅素", "鐵蛋白", "促甲狀腺激素", "葡萄糖", "低密度脂蛋白膽固醇", "鉀", "維生素D"], ["檢驗項目", "檢驗結果", "單位", "參考值", "註記", "前次結果", "方法", "檢體", "下限", "上限"], "化學發光法", "血清"),
    ]
    /// n name, v value, u unit, r range, f flag, p previous, m method, s specimen, l low, h high, c code, i running number, d and e two dated results.
    static let orders = ["nvur", "nvurf", "nvfur", "nfvur", "nvru", "nruv", "nrvu", "nurv", "nurvf", "nuvr", "nvuf r", "invur", "cnvur", "nsvur", "nvurm", "nmvur", "nvurp", "nvpur", "nuvrp", "nvulh", "nulhv", "nvlhu",
                         "nurde", "ndeur", "nude", "nudr e", "fnvur", "nvu", "nuv", "rnvu", "vurn"]
    static let separators = ["wide": "    ", "single": " ", "tab": "\t", "bar": " | "]

    enum Form: String, CaseIterable { case line, noHeader, cells, columns }

    static func sheet(_ language: String, _ order: String, _ separator: String, _ form: Form, without gone: Character? = nil) -> String {
        let w = words[language]!, columns = Array(order.filter { $0 != " " })
        let dot = ["en", "zh", "hant"].contains(language)
        func head(_ c: Character) -> String {
            switch c { case "n": return w.header[0]; case "v": return w.header[1]; case "u": return w.header[2]; case "r": return w.header[3]; case "f": return w.header[4]
            case "p": return w.header[5]; case "m": return w.header[6]; case "s": return w.header[7]; case "l": return w.header[8]; case "h": return w.header[9]
            case "c": return "Code"; case "i": return "#"; case "d": return dot ? "2026-11-20" : "20.11.2026"; default: return dot ? "2026-05-14" : "14.05.2026" } }
        func cell(_ c: Character, _ k: Int) -> String {
            let row = rows[k]
            var out: String
            if c == gone, k % 2 == 1 { return "" }
            switch c { case "n": out = w.names[k]; case "v", "d": out = row.value; case "u": out = row.unit; case "r": out = row.low.isEmpty ? "< " + row.high : row.low + " - " + row.high
            case "f": out = row.flag; case "p", "e": out = row.previous; case "m": out = w.method; case "s": out = w.material; case "l": out = row.low; case "h": out = row.high
            case "c": out = ["HGB", "FERR", "TSH3", "GLUC", "LDLC", "K", "VITD"][k]; default: out = String(k + 1) }
            if dot, "vdreplh".contains(c) { out = out.replacingOccurrences(of: ",", with: ".") }
            return out
        }
        var lines: [String] = []
        switch form {
        case .line, .noHeader:
            if form == .line || order.contains("d") { lines.append(columns.map(head).joined(separator: separator)) }
            for k in rows.indices { lines.append(columns.map { cell($0, k) }.filter { !$0.isEmpty || separator == " | " || separator == "\t" }.joined(separator: separator)) }
        case .cells:
            lines += columns.map(head)
            for k in rows.indices { lines += columns.map { cell($0, k) }.filter { !$0.isEmpty } }
        case .columns:
            for c in columns { lines.append(head(c)); lines += rows.indices.map { cell(c, $0) }.filter { !$0.isEmpty } }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    struct Count { var right = 0, back = 0, missing = 0, wrong = 0; var notes: [String] = [] }

    static func judge(_ language: String, _ order: String, _ text: String, gone: Character? = nil) -> Count {
        let answer = LabReport.read(text, language: "en")
        var out = Count()
        if ProcessInfo.processInfo.environment["LAB_ORDER"] == order { print("LAYSHEET \(language)\n\(text)\nLAYREAD \(answer.findings.map { $0.markerKey + " " + $0.printedValue }) \(answer.unassigned)") }
        for row in rows {
            let value = Double(row.value.replacingOccurrences(of: ",", with: "."))!, previous = Double(row.previous.replacingOccurrences(of: ",", with: "."))!
            let hits = answer.findings.filter { $0.markerKey.replacingOccurrences(of: "custom_", with: "") == row.key }
            var ok = false
            for hit in hits {
                let printed = Double(hit.printedValue.replacingOccurrences(of: ",", with: ".")) ?? hit.value
                let isOld = printed == previous && hit.day == "2026-05-14"
                if gone == "v" || gone == "d", rows.firstIndex(where: { $0.key == row.key })! % 2 == 1 {
                    // Today's result is missing: whatever is offered must be asked or carry the earlier day.
                    if !isOld, hit.doubts.isEmpty { out.wrong += 1; out.notes.append("\(row.key) \(hit.printedValue) \(hit.day ?? "")") }
                    continue
                }
                if printed == value, hit.day == nil || hit.day == "2026-11-20" { ok = true } else if isOld { continue } else { out.wrong += 1; out.notes.append("\(row.key) \(hit.printedValue) \(hit.day ?? "")") }
            }
            if ok { out.right += 1 } else if hits.isEmpty { if answer.unassigned.contains(where: { $0.markerKey?.replacingOccurrences(of: "custom_", with: "") == row.key }) { out.back += 1 } else { out.missing += 1 } }
        }
        out.wrong += answer.findings.filter { f in !rows.contains { $0.key == f.markerKey.replacingOccurrences(of: "custom_", with: "") } }.count
        return out
    }

    func testEveryLayout() throws {
        var byOrder: [String: Count] = [:], byForm: [String: Count] = [:], byLanguage: [String: Count] = [:], notes: [String] = []
        func add(_ c: Count, _ table: inout [String: Count], _ key: String) { var t = table[key] ?? Count(); t.right += c.right; t.back += c.back; t.missing += c.missing; t.wrong += c.wrong; table[key] = t }
        for language in Self.words.keys.sorted() { for order in Self.orders { for form in Form.allCases {
            for (name, separator) in Self.separators.sorted(by: { $0.key < $1.key }) {
                if form == .cells || form == .columns, name != "wide" { continue }
                let text = Self.sheet(language, order, separator, form), c = Self.judge(language, order, text)
                add(c, &byOrder, order); add(c, &byForm, form.rawValue + " " + (form == .cells || form == .columns ? "" : name)); add(c, &byLanguage, language)
                if c.wrong > 0 { notes.append("\(language) \(order) \(form) \(name): \(c.notes.joined(separator: ", "))") }
            }
        } } }
        for (title, table) in [("order", byOrder), ("form", byForm), ("language", byLanguage)] {
            for (key, c) in table.sorted(by: { $0.key < $1.key }) { print("LAYOUT \(title) \(key): right \(c.right) back \(c.back) missing \(c.missing) wrong \(c.wrong)") }
        }
        XCTAssertEqual(notes, [])
        // 2,170 values per language. What is missing cannot be told without a header (two numbers and no word on which is today's).
        for (language, c) in byLanguage { XCTAssertGreaterThanOrEqual(c.right, 1975, language) }
    }

    /// Text recognition drops a cell of every second row. Fewer values are read then, but none wrongly.
    func testNoLayoutIsReadWronglyWithACellMissing() {
        var notes: [String] = [], sum = Count(), sheets = 0
        // Each order in two of the languages, in turn: all of them take four minutes and find nothing more (`LAB_ALL=1` runs them).
        let languages = Self.words.keys.sorted(), isAll = ProcessInfo.processInfo.environment["LAB_ALL"] != nil
        for (l, language) in languages.enumerated() { for (o, order) in Self.orders.enumerated() where isAll || (o + l) % 5 == 0 { for gone in Set(order).intersection("vdeurplhf") { for form in Form.allCases {
            for (name, separator) in Self.separators.sorted(by: { $0.key < $1.key }) {
                if form == .cells || form == .columns, name != "wide" { continue }
                let c = Self.judge(language, order, Self.sheet(language, order, separator, form, without: gone), gone: gone)
                sum.right += c.right; sum.back += c.back; sum.missing += c.missing; sum.wrong += c.wrong; sheets += 1
                if c.wrong > 0 { notes.append("\(language) \(order) without \(gone) \(form) \(name): \(c.notes.joined(separator: ", "))") }
            }
        } } } }
        print("LAYOUT with gaps, \(sheets) sheets: right \(sum.right) back \(sum.back) missing \(sum.missing) wrong \(sum.wrong)")
        if ProcessInfo.processInfo.environment["LAB_SHOW"] != nil { for note in notes { print("WRONG \(note)") } }
        XCTAssertEqual(notes.count, 0, notes.prefix(5).joined(separator: "\n"))
    }
}
