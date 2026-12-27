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
    /// so the three sizes fit the wrist; a sip is set with the crown there.
    public func wristAmounts(custom: Int?) -> [Int] {
        let own = quickAmounts.filter { self == .metric || $0.vessel != .sip }.map(\.ml)
        return Set(own + [custom].compactMap { $0 }).filter { $0 > 0 }.sorted()
    }

    /// The largest single drink an amount can be entered as, in the wearer's unit.
    public var largestDrink: Int { self == .metric ? 3_000 : 100 }

    /// An amount typed in the wearer's unit as millilitres: nil unless it is above zero, never more than a jug.
    public func typed(_ amount: Int) -> Int? {
        amount > 0 ? millilitres(Double(min(amount, largestDrink))) : nil
    }

    /// The next amount of a stepper from a stored one: 10 ml, or the next whole fluid ounce.
    public func stepped(_ ml: Int, up: Bool) -> Int {
        switch self {
        case .metric: return min(largestDrink, max(10, ml + (up ? 10 : -10)))
        case .imperial: return millilitres(min(Double(largestDrink), max(1, ounces(Double(ml)) + (up ? 1 : -1))))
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
