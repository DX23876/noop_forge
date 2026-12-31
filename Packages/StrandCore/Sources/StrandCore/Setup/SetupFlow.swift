import Foundation

/// The pages of the first setup. Both phones and the Mac walk them in the order written here; which of them a wearer
/// sees is `SetupFlow`'s answer. The raw value is what an interrupted setup remembers, so a page is never renamed.
public enum SetupStep: String, CaseIterable, Sendable {
    case welcome
    /// Who stands on Today and speaks in the setup from here on.
    case figure
    /// Mac only: what the app does and what to expect, as pages of their own.
    case what, expectations
    case device, watch, ring, bluetooth
    /// Mac only: the strap worn, as a page of its own.
    case wear
    case scan, bonded, profile, goal, experience, trainingDays, equipment, design, values, importData, notifications
    /// Mac only: light, dark and the look.
    case appearance
    case done
}

public extension SetupStep {
    /// What the figure does while it says the page's line. No two pages in a row bring the same.
    var gesture: Figure.Gesture {
        switch self {
        case .welcome, .figure: return .wave
        case .device, .what, .equipment, .appearance: return .idea
        case .bluetooth, .wear, .ring, .watch, .expectations: return .listen
        case .scan: return .stretch
        case .bonded, .done: return .cheer
        case .profile, .values: return .proud
        case .goal: return .playful
        case .experience: return .warmUp
        case .trainingDays: return .stretch
        case .design: return .funny
        case .importData: return .idea
        case .notifications: return .listen
        }
    }
}

/// What the wearer sets up with.
public enum SetupDevice: String, CaseIterable, Codable, Sendable {
    case strap, appleWatch, oura
}

/// The one order of the first setup, for iPhone, Android and Mac: which pages there are, where Back and Continue lead,
/// what "Set up later" and "Skip setup" jump to and where an interrupted setup goes on.
///
/// Analysis migration required: no. Presentation only.
public struct SetupFlow: Equatable, Sendable {
    public enum Host: Sendable { case phone, mac }

    /// How a page can be left without answering it.
    public enum Skip: Sendable, Equatable {
        /// Nothing on the page asks for anything.
        case none
        /// The page connects something: "Set up later" passes everything that belongs to the connection.
        case later
        /// The page asks something: "Skip for now" goes to the next page.
        case page
    }

    public let host: Host
    public let device: SetupDevice
    /// The wearer trains or wants to. Without training there is no question about days and equipment.
    public let trains: Bool
    /// Setup opened again from Help: the device, imports and permissions stay as they are and are not asked again.
    public let again: Bool

    public init(host: Host = .phone, device: SetupDevice = .strap, trains: Bool = true, again: Bool = false) {
        self.host = host
        self.device = device
        self.trains = trains
        self.again = again
    }

    private static let macOnly: Set<SetupStep> = [.what, .expectations, .wear, .appearance]
    private static let phoneOnly: Set<SetupStep> = [.figure, .device, .watch, .ring, .goal, .experience, .trainingDays, .equipment,
                                                    .design, .values]
    /// Everything that connects the strap itself.
    private static let strapOnly: Set<SetupStep> = [.bluetooth, .scan, .bonded]
    private static let firstTimeOnly: Set<SetupStep> = [.welcome, .device, .watch, .ring, .bluetooth, .scan, .bonded, .importData,
                                                        .notifications]

    public var pages: [SetupStep] {
        SetupStep.allCases.filter { step in
            if host == .mac { return !Self.phoneOnly.contains(step) }
            if Self.macOnly.contains(step) { return false }
            if again, Self.firstTimeOnly.contains(step) { return false }
            if !trains, step == .trainingDays || step == .equipment { return false }
            if step == .watch { return device == .appleWatch }
            if step == .ring { return device == .oura }
            if Self.strapOnly.contains(step) { return device == .strap }
            return true
        }
    }

    public var first: SetupStep { pages.first ?? .welcome }

    /// The page after `step`, nil on the last one. "You're connected" is passed over while no strap is.
    public func next(after step: SetupStep, bonded: Bool) -> SetupStep? { move(from: step, by: 1, bonded: bonded) }

    public func previous(before step: SetupStep, bonded: Bool) -> SetupStep? { move(from: step, by: -1, bonded: bonded) }

    private func move(from step: SetupStep, by direction: Int, bonded: Bool) -> SetupStep? {
        let all = pages
        guard var index = all.firstIndex(of: step) else { return first }
        index += direction
        if all.indices.contains(index), all[index] == .bonded, !bonded { index += direction }
        return all.indices.contains(index) ? all[index] : nil
    }

    /// Where "Set up later" leads: past everything that belongs to the connection.
    public var afterConnecting: SetupStep { .profile }

    /// Whether "Skip setup" stands at the top. It leads to the last page, which says what comes next.
    public func offersSkipAll(_ step: SetupStep) -> Bool { host == .phone && step != .done && step != first }

    public func skip(_ step: SetupStep) -> Skip {
        switch step {
        case .bluetooth, .scan, .watch, .ring: return .later
        case .figure, .profile, .goal, .experience, .trainingDays, .equipment, .design, .notifications: return .page
        default: return .none
        }
    }

    /// 0 on the first page, 1 on the last: the line at the bottom and the day in the picture behind the pages.
    public func progress(_ step: SetupStep) -> Double {
        let all = pages
        guard all.count > 1, let index = all.firstIndex(of: step) else { return 0 }
        return Double(index) / Double(all.count - 1)
    }

    /// Where an interrupted setup goes on. "You're connected" is only true with a strap at hand, so it goes back to the
    /// search. The pages of an older version lead to the one that took their place; an unknown name starts from the front.
    public func resume(_ name: String?) -> SetupStep {
        guard let name else { return first }
        let renamed = ["priorities": SetupStep.goal, "what": host == .phone ? .values : .what][name]
        guard let step = renamed ?? SetupStep(rawValue: name), pages.contains(step) else { return first }
        return step == .bonded ? .scan : step
    }
}
