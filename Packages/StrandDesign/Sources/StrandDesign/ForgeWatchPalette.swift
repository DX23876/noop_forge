import SwiftUI

/// The Forge design on the wrist: true black for the OLED, the data in colour, nothing else. Watch views
/// and complications take every colour, size and corner from here, so the two never drift apart and no
/// watch file carries a literal.
///
/// The score colours are the phone's own tokens (`StrandPalette`), so a ring on the wrist matches the
/// ring on the phone; only the chrome is the watch's (pure black canvas, Apple's dark tile grey).
public enum ForgeWatchPalette {
    // MARK: Chrome
    /// True black: lit pixels only where there is data.
    public static let canvas = Color.black
    /// The tile behind grouped content, Apple's dark secondary background.
    public static let tile = Color(hex: "#1C1C1E")
    /// A pressed or selected tile.
    public static let tileRaised = Color(hex: "#2C2C2E")
    /// The empty part of a ring or gauge.
    public static let track = Color(hex: "#FFFFFF26")
    public static let hairline = Color(hex: "#FFFFFF1F")
    public static let primaryText = Color.white
    public static let secondaryText = Color(hex: "#EBEBF5B8")
    public static let tertiaryText = Color(hex: "#EBEBF594")

    // MARK: Data
    public static var charge: Color { StrandPalette.chargeColor }
    public static func charge(_ score: Double) -> Color { StrandPalette.chargeRingColor(score) }
    /// The Forge Effort orange the watch has drawn since the redesign.
    public static let effort = Color(hex: "#FF8A3D")
    /// The Forge Rest violet.
    public static let rest = Color(hex: "#A996FF")
    public static var stress: Color { StrandPalette.stressColor }
    public static let heart = Color(hex: "#FF375F")
    public static let hydration = Color(hex: "#32ADE6")
    public static let caffeine = Color(hex: "#C08A5B")
    public static let mood = Color(hex: "#FFD60A")
    public static let weight = Color(hex: "#64D2FF")
    public static let journal = Color(hex: "#BF5AF2")
    public static let breathe = Color(hex: "#5AC8FA")
    public static let training = Color(hex: "#A3E635")
    public static let positive = Color(hex: "#30D158")
    public static let caution = Color(hex: "#FFD60A")
    public static let negative = Color(hex: "#FF453A")
    public static var sleepAwake: Color { StrandPalette.sleepAwake }
    public static var sleepLight: Color { StrandPalette.sleepLight }
    public static var sleepDeep: Color { StrandPalette.sleepDeep }
    public static var sleepREM: Color { StrandPalette.sleepREM }

    /// The heart-rate zone colour (1...5), the phone's own zone tokens.
    public static func zone(_ index: Int) -> Color {
        switch index {
        case ...1: return StrandPalette.zone1
        case 2: return StrandPalette.zone2
        case 3: return StrandPalette.zone3
        case 4: return StrandPalette.zone4
        default: return StrandPalette.zone5
        }
    }

    /// A sleep stage key ("awake", "light", "deep", "rem") to its colour.
    public static func sleepStage(_ key: String) -> Color {
        switch key {
        case "deep": return sleepDeep
        case "rem": return sleepREM
        case "awake": return sleepAwake
        default: return sleepLight
        }
    }

    // MARK: Metrics
    public enum Metrics {
        public static let tileCorner: CGFloat = 14
        public static let tilePadding: CGFloat = 10
        public static let spacing: CGFloat = 8
        public static let ringLine: CGFloat = 7
        public static let ringLineSmall: CGFloat = 4
        /// Dimmed (Always On) content opacity.
        public static let dimmedOpacity: Double = 0.55
    }

    // MARK: Type (SF Rounded, as Apple's fitness apps)
    public enum Font {
        public static let hero = SwiftUI.Font.system(size: 44, weight: .semibold, design: .rounded).monospacedDigit()
        public static let large = SwiftUI.Font.system(size: 30, weight: .semibold, design: .rounded).monospacedDigit()
        public static let value = SwiftUI.Font.system(.title3, design: .rounded).weight(.semibold).monospacedDigit()
        public static let label = SwiftUI.Font.system(.footnote, design: .rounded).weight(.medium)
        public static let caption = SwiftUI.Font.system(.caption2, design: .rounded)
        /// The tiny marker inside a complication ("cal" under a calibrating score).
        public static let complicationCaption = SwiftUI.Font.system(size: 8, weight: .semibold, design: .rounded)
        public static let unit = SwiftUI.Font.system(.footnote, design: .rounded).weight(.semibold)
    }
}

// MARK: - Components

/// A ring that fills to `fraction` over the watch track; nil draws the empty track only (a score still
/// calibrating is never drawn as a number or a fill).
public struct WatchRing: View {
    public var fraction: Double?
    public var color: Color
    public var lineWidth: CGFloat

    public init(fraction: Double?, color: Color, lineWidth: CGFloat = ForgeWatchPalette.Metrics.ringLine) {
        self.fraction = fraction
        self.color = color
        self.lineWidth = lineWidth
    }

    public var body: some View {
        ZStack {
            Circle().stroke(ForgeWatchPalette.track, lineWidth: lineWidth)
            if let fraction {
                Circle()
                    .trim(from: 0, to: max(0.001, min(1, fraction)))
                    .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
        }
        .accessibilityHidden(true)
    }
}

/// The big number of a detail page: value, unit and a short label, or "needs more data" without a value.
public struct WatchMetricHero: View {
    public var label: String
    public var value: String?
    public var unit: String?
    public var color: Color
    public var placeholder: String

    public init(label: String, value: String?, unit: String? = nil, color: Color, placeholder: String) {
        self.label = label
        self.value = value
        self.unit = unit
        self.color = color
        self.placeholder = placeholder
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(ForgeWatchPalette.Font.label)
                .foregroundStyle(color)
            if let value {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(value)
                        .font(ForgeWatchPalette.Font.hero)
                        .foregroundStyle(ForgeWatchPalette.primaryText)
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                    if let unit {
                        Text(unit)
                            .font(ForgeWatchPalette.Font.unit)
                            .foregroundStyle(ForgeWatchPalette.secondaryText)
                    }
                }
            } else {
                Text(placeholder)
                    .font(ForgeWatchPalette.Font.value)
                    .foregroundStyle(ForgeWatchPalette.tertiaryText)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// A grouped tile on the black canvas: symbol and title in the data colour, the value below.
public struct WatchTile<Content: View>: View {
    public var title: String
    public var symbol: String
    public var color: Color
    @ViewBuilder public var content: () -> Content

    public init(title: String, symbol: String, color: Color, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.symbol = symbol
        self.color = color
        self.content = content
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: symbol)
                .font(ForgeWatchPalette.Font.label)
                .foregroundStyle(color)
                .lineLimit(1)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(ForgeWatchPalette.Metrics.tilePadding)
        .background(ForgeWatchPalette.tile, in: RoundedRectangle(cornerRadius: ForgeWatchPalette.Metrics.tileCorner,
                                                                 style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// A confirmation card: what was understood, and the two answers. Used for every voice entry before it is
/// stored, and for destructive choices in a workout.
public struct WatchConfirmCard: View {
    public var title: String
    public var detail: String
    public var symbol: String
    public var color: Color
    public var confirmTitle: String
    public var cancelTitle: String
    public var onConfirm: () -> Void
    public var onCancel: () -> Void

    public init(title: String, detail: String, symbol: String, color: Color, confirmTitle: String,
                cancelTitle: String, onConfirm: @escaping () -> Void, onCancel: @escaping () -> Void) {
        self.title = title
        self.detail = detail
        self.symbol = symbol
        self.color = color
        self.confirmTitle = confirmTitle
        self.cancelTitle = cancelTitle
        self.onConfirm = onConfirm
        self.onCancel = onCancel
    }

    public var body: some View {
        VStack(spacing: ForgeWatchPalette.Metrics.spacing) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(color)
            Text(title)
                .font(ForgeWatchPalette.Font.value)
                .foregroundStyle(ForgeWatchPalette.primaryText)
                .multilineTextAlignment(.center)
            Text(detail)
                .font(ForgeWatchPalette.Font.caption)
                .foregroundStyle(ForgeWatchPalette.secondaryText)
                .multilineTextAlignment(.center)
            Button(action: onConfirm) {
                Text(confirmTitle).frame(maxWidth: .infinity)
            }
            .tint(color)
            Button(role: .cancel, action: onCancel) {
                Text(cancelTitle).frame(maxWidth: .infinity)
            }
        }
    }
}

/// A value picked with the Digital Crown: a large number, minus and plus, and a step. The view owns no
/// state; the caller keeps the value. On platforms without a crown it is a plain stepper.
public struct WatchCrownStepper: View {
    @Binding public var value: Double
    public var range: ClosedRange<Double>
    public var step: Double
    public var format: (Double) -> String
    public var color: Color

    public init(value: Binding<Double>, range: ClosedRange<Double>, step: Double, color: Color,
                format: @escaping (Double) -> String) {
        self._value = value
        self.range = range
        self.step = step
        self.color = color
        self.format = format
    }

    public var body: some View {
        HStack {
            Button { value = max(range.lowerBound, value - step) } label: { Image(systemName: "minus") }
                .buttonStyle(.plain)
                .foregroundStyle(color)
                .accessibilityLabel(Text("-"))
            Text(format(value))
                .font(ForgeWatchPalette.Font.large)
                .foregroundStyle(ForgeWatchPalette.primaryText)
                .frame(maxWidth: .infinity)
                .minimumScaleFactor(0.5)
                .lineLimit(1)
            Button { value = min(range.upperBound, value + step) } label: { Image(systemName: "plus") }
                .buttonStyle(.plain)
                .foregroundStyle(color)
                .accessibilityLabel(Text("+"))
        }
        #if os(watchOS)
        .focusable()
        .digitalCrownRotation($value, from: range.lowerBound, through: range.upperBound, by: step,
                              sensitivity: .medium, isContinuous: false, isHapticFeedbackEnabled: true)
        #endif
        .accessibilityElement(children: .ignore)
        .accessibilityValue(Text(format(value)))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: value = min(range.upperBound, value + step)
            case .decrement: value = max(range.lowerBound, value - step)
            @unknown default: break
            }
        }
    }
}

/// Always On: the wrist is down, so the view dims and drops its secondary parts. Apply to anything that
/// is not the core number.
public struct WatchDimmable: ViewModifier {
    #if os(watchOS)
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced
    #else
    private let isLuminanceReduced = false
    #endif
    public var hidesWhenDimmed: Bool

    public init(hidesWhenDimmed: Bool) { self.hidesWhenDimmed = hidesWhenDimmed }

    public func body(content: Content) -> some View {
        content
            .opacity(isLuminanceReduced ? (hidesWhenDimmed ? 0 : ForgeWatchPalette.Metrics.dimmedOpacity) : 1)
    }
}

public extension View {
    /// Dims under Always On; `hides: true` blanks secondary parts entirely.
    func watchDimmable(hides: Bool = false) -> some View { modifier(WatchDimmable(hidesWhenDimmed: hides)) }

    /// The watch canvas: true black edge to edge.
    func watchCanvas() -> some View { background(ForgeWatchPalette.canvas.ignoresSafeArea()) }
}
