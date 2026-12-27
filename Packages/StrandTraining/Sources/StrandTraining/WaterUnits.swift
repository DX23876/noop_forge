import Foundation

// Analysis migration required: no. Presentation: amounts stay stored in millilitres.

/// How an amount of water is shown and entered, in the wearer's own unit: millilitres and litres, or US fluid ounces
/// where body measurements are imperial. The one place that decides unit, rounding, the quick amounts and the steps,
/// for the iPhone, the Mac, the watch, the widgets and Android. It lives in this package because every one of them
/// reaches it.
///
/// The raw values are the ones stored under `units.system`.
public enum WaterUnits: String, Codable, Sendable, CaseIterable {
    case metric, imperial

    /// Unset and unknown are metric, as for every other body unit.
    public init(stored: String?) { self = stored.flatMap(WaterUnits.init(rawValue:)) ?? .metric }

    public static let mlPerFluidOunce = 29.5735295625

    public enum Measure: String, Codable, Sendable {
        case millilitres = "ml", litres = "L", fluidOunces = "fl oz"
    }

    /// An amount as it is written: already rounded, with its decimals and its unit.
    public struct Figure: Equatable, Sendable {
        public let number: Double
        public let decimals: Int
        public let measure: Measure

        public init(number: Double, decimals: Int, measure: Measure) {
            self.number = number
            self.decimals = decimals
            self.measure = measure
        }

        /// The number with the reader's decimal mark, without the unit.
        public func text(mark: String = ".") -> String {
            guard decimals > 0 else { return String(Int(number.rounded())) }
            let plain = String(format: "%.\(decimals)f", number)
            return mark == "." ? plain : plain.replacingOccurrences(of: ".", with: mark)
        }

        /// The same unit and decimals for a number on its way to this one (a figure that counts up).
        public func with(number: Double) -> Figure { Figure(number: number, decimals: decimals, measure: measure) }
    }

    // MARK: Showing

    /// One drink: whole millilitres or whole fluid ounces. `nearest` rounds millilitres coarser, for a planned amount.
    public func drink(_ ml: Double, nearest: Int = 1) -> Figure {
        let step = Double(max(1, nearest))
        switch self {
        case .metric: return Figure(number: (ml / step).rounded() * step, decimals: 0, measure: .millilitres)
        case .imperial: return Figure(number: ounces(ml), decimals: 0, measure: .fluidOunces)
        }
    }

    /// A day's water, its goal or an average: litres to one decimal, or whole fluid ounces.
    public func total(_ ml: Double) -> Figure {
        switch self {
        case .metric: return Figure(number: (ml / 100).rounded() / 10, decimals: 1, measure: .litres)
        case .imperial: return Figure(number: ounces(ml), decimals: 0, measure: .fluidOunces)
        }
    }

    /// The day's water beside its goal: it reads as the goal only once that is reached, just below it as the step before.
    public func total(_ ml: Double, of goal: Double?) -> Figure { below(goal, ml, total) }

    /// The same in the unit of a drink, as the watch writes the day.
    public func drink(_ ml: Double, of goal: Double?) -> Figure { below(goal, ml) { drink($0) } }

    private func below(_ goal: Double?, _ ml: Double, _ figure: (Double) -> Figure) -> Figure {
        let shown = figure(ml)
        guard let goal, goal > 0, ml < goal else { return shown }
        let steps = shown.decimals == 1 ? 10.0 : 1
        let last = ((figure(goal).number * steps).rounded() - 1) / steps
        return shown.number > last ? shown.with(number: max(0, last)) : shown
    }

    /// The share of the goal in percent, for every page of both phones: cut off, so 100 stands only once the goal is
    /// reached, and past 100 above it, as the amounts beside it say. A ring or bar is then simply full.
    public static func percent(_ ml: Double, of goal: Double) -> Int { goal > 0 ? Int(ml * 100 / goal) : 0 }

    private func ounces(_ ml: Double) -> Double { (ml / Self.mlPerFluidOunce).rounded() }

    // MARK: Entering

    /// The millilitres to store for an amount in the wearer's unit of a drink.
    public func millilitres(_ amount: Double) -> Int {
        switch self {
        case .metric: return Int(amount.rounded())
        case .imperial: return Int((amount * Self.mlPerFluidOunce).rounded())
        }
    }

    public enum Vessel: String, Codable, Sendable { case sip, cup, glass, bottle }

    public struct QuickAmount: Equatable, Sendable, Identifiable {
        public let vessel: Vessel
        public let ml: Int
        public var id: String { vessel.rawValue }
    }

    /// The amounts one tap logs: round in the wearer's unit, never one converted from the other. 8, 12 and 16 fl oz
    /// are the sizes drinks are sold in where ounces are used.
    public var quickAmounts: [QuickAmount] {
        switch self {
        case .metric: return [.init(vessel: .sip, ml: 30), .init(vessel: .cup, ml: 250), .init(vessel: .bottle, ml: 500)]
        case .imperial: return [.init(vessel: .sip, ml: millilitres(1)), .init(vessel: .cup, ml: millilitres(8)),
                                .init(vessel: .glass, ml: millilitres(12)), .init(vessel: .bottle, ml: millilitres(16))]
        }
    }

    public var cupMl: Int { self == .metric ? 250 : millilitres(8) }
    public var bottleMl: Int { self == .metric ? 500 : millilitres(16) }

    /// The amounts the watch offers beside the wearer's own container, smallest first. In fluid ounces without the sip,
    /// so the three sizes fit the wrist; a sip is set with the crown there. A container that reads like one of them (240 ml
    /// and a cup are both 8 fl oz) is no button of its own.
    public func wristAmounts(custom: Int?) -> [Int] {
        let own = quickAmounts.filter { self == .metric || $0.vessel != .sip }.map(\.ml)
        let shown = Set(own.map { drink(Double($0)).number })
        return (own + [custom].compactMap { $0 }.filter { $0 > 0 && !shown.contains(drink(Double($0)).number) }).sorted()
    }

    /// The largest single drink an amount can be entered as, in the wearer's unit.
    public var largestDrink: Int { self == .metric ? 3_000 : 100 }

    /// An amount typed in the wearer's unit as millilitres: nil unless it is above zero, never more than a jug.
    public func typed(_ amount: Int) -> Int? {
        amount > 0 ? millilitres(Double(min(amount, largestDrink))) : nil
    }

    /// The next amount of a stepper from a stored one: 10 ml, or the next whole fluid ounce. A larger one than can be
    /// entered here (the watch takes more) goes down in steps too, and no further up.
    public func stepped(_ ml: Int, up: Bool) -> Int {
        switch self {
        case .metric: return min(max(ml, largestDrink), max(10, ml + (up ? 10 : -10)))
        case .imperial:
            let now = ounces(Double(ml))
            if up, now >= Double(largestDrink) { return max(ml, millilitres(Double(largestDrink))) }
            return millilitres(max(1, now + (up ? 1 : -1)))
        }
    }

    /// The watch's crown, in the wearer's unit.
    public struct Crown: Equatable, Sendable {
        public let range: ClosedRange<Double>
        public let step: Double
        public let start: Double
    }

    public var crown: Crown {
        self == .metric ? Crown(range: 50...2_000, step: 50, start: 250) : Crown(range: 1...64, step: 1, start: 8)
    }
}
