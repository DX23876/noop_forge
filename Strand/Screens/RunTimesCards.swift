import SwiftUI
import StrandDesign
import StrandAnalytics

/// Likely race times with their range, from the wearer's best recent run or their measured VO₂max (`RunAnchor`). On the iPhone's page
/// "Speed and best times" for a wearer whose runs give no outlook, on the Mac's Cardio page for everybody.
///
/// Analysis migration required: no.
struct RunTimesCard: View {
    let anchor: RunAnchor.Anchor

    var body: some View {
        NoopCard {
            VStack(alignment: .leading, spacing: NoopMetrics.space2) {
                ForEach(Array(RunAnchor.predictions(anchor).enumerated()), id: \.offset) { index, p in
                    if index > 0 { Divider().overlay(StrandPalette.hairline) }
                    ForgeTileRow(symbol: "flag.checkered", tint: StrandPalette.cardioColor,
                                 title: RunTimesText.distance(p.distance),
                                 subtitle: p.needsLongRuns ? RunTimesText.marathonNote : nil) {
                        VStack(alignment: .trailing, spacing: 2) {
                            ForgeRowFigure(value: RunTimesText.time(p.seconds))
                            Text(RunTimesText.range(p)).font(StrandFont.caption)
                                .foregroundStyle(StrandPalette.textSecondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
                if anchor.aged {
                    Text(RunTimesText.agedNote).font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

/// Each pace zone with its symbol on its intensity's colour and a band on one shared scale, slow on the left and fast on the right, so
/// the four ranges read as one ladder instead of a table of numbers.
struct PaceZonesCard: View {
    let vdot: Double
    let units: UnitSystem

    var body: some View {
        let zones = RunAnchor.Zone.allCases.map { ($0, RunAnchor.pace($0, vdot: vdot)) }
        let slowest = zones.map(\.1.upperBound).max() ?? 1, fastest = zones.map(\.1.lowerBound).min() ?? 0
        let span = max(1, slowest - fastest)
        NoopCard {
            VStack(alignment: .leading, spacing: NoopMetrics.space3) {
                Text(RunTimesText.pacesTitle).font(StrandFont.headline).foregroundStyle(StrandPalette.textPrimary)
                ForEach(zones, id: \.0) { zone, pace in
                    let look = Self.look(zone)
                    HStack(alignment: .center, spacing: 12) {
                        Image(systemName: look.symbol)
                            .font(StrandFont.subhead.weight(.semibold))
                            .foregroundStyle(StrandPalette.forgeOnAccent)
                            .frame(width: 40, height: 40)
                            .background(look.tint, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(RunTimesText.zone(zone)).font(.system(.subheadline, weight: .semibold))
                                    .foregroundStyle(StrandPalette.textPrimary)
                                Spacer(minLength: 8)
                                Text(RunTimesText.paceRange(fast: Self.number(UnitFormatter.paceFromSecPerKm(pace.lowerBound, system: units)),
                                                            slow: UnitFormatter.paceFromSecPerKm(pace.upperBound, system: units)))
                                    .font(.system(.subheadline, design: .rounded).monospacedDigit())
                                    .foregroundStyle(StrandPalette.textSecondary)
                            }
                            GeometryReader { geo in
                                let w = geo.size.width
                                // Slow on the left: a pace's position is how far it is below the slowest.
                                let left = CGFloat((slowest - pace.upperBound) / span) * w
                                let right = CGFloat((slowest - pace.lowerBound) / span) * w
                                ZStack(alignment: .leading) {
                                    Capsule().fill(StrandPalette.hairline).frame(height: 6)
                                    Capsule().fill(look.tint).frame(width: max(6, right - left), height: 6).offset(x: left)
                                }
                            }
                            .frame(height: 6)
                            .accessibilityHidden(true)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
                Text(RunTimesText.pacesCaption).font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// A pace zone's symbol and the heart-rate zone colour it sits in.
    private static func look(_ zone: RunAnchor.Zone) -> (symbol: String, tint: Color) {
        switch zone {
        case .easy: return ("leaf.fill", StrandPalette.zone2)
        case .marathon: return ("figure.run", StrandPalette.zone3)
        case .threshold: return ("flame.fill", StrandPalette.zone4)
        case .interval: return ("bolt.fill", StrandPalette.zone5)
        }
    }

    /// A formatted pace without its unit ("6:45 /km" to "6:45"), for the first half of a range that names the unit once at its end.
    private static func number(_ pace: String) -> String {
        pace.split(separator: " ").first.map(String.init) ?? pace
    }
}
