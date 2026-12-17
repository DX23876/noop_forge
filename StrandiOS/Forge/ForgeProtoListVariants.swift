#if os(iOS)
import SwiftUI
import StrandDesign
import StrandAnalytics
import StrandCore

/// Design prototypes E and F (feature/nav-prototype), not for release.
/// E (`--proto-today e`): the page built in the structure of WHOOP's 2025 home screen, with Forge's own data and no
/// WHOOP mark or asset: a near-black page, three thin dials, a day outlook, today's activities and the key figures
/// as a list with an arrow against the 30-day average.
/// F (`--proto-today f`): Forge's own page with that list on the ring card, a sentence only where a figure stands out.

/// A figure against its own last 30 days.
struct ProtoTrend {
    let average: Double?
    let arrow: String?

    init(value: Double?, history: [Double]?) {
        let h = Array((history ?? []).suffix(30))
        guard let value, h.count >= 5 else { average = nil; arrow = nil; return }
        let avg = h.reduce(0, +) / Double(h.count)
        average = avg
        let rel = avg == 0 ? 0 : (value - avg) / abs(avg)
        arrow = abs(rel) < 0.02 ? nil : (rel > 0 ? "arrowtriangle.up.fill" : "arrowtriangle.down.fill")
    }
}

// MARK: - E

struct ProtoTodayWhoopLike: View {
    let input: ProtoTodayInput
    @EnvironmentObject private var repo: Repository
    @ObservedObject private var vitals = ForgeVitalsReadout.shared

    private let card = Color(white: 0.11)
    private let grey = Color(white: 0.62)
    private let sleepBlue = Color(red: 0.49, green: 0.62, blue: 0.85)
    private let strainBlue = Color(red: 0.0, green: 0.58, blue: 0.91)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                dials
                if let t = input.adviceTitle { outlook(t) }
                activities
                keyFigures
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 120)
        }
        .scrollIndicators(.hidden)
        .forgeDemoScrollAnchor()
        .background(LinearGradient(colors: [Color(red: 0.10, green: 0.14, blue: 0.19), .black],
                                   startPoint: .top, endPoint: .center).ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .task(id: repo.refreshSeq) { await vitals.resolve(repo: repo) }
    }

    private var header: some View {
        ZStack {
            HStack {
                Button(action: input.onProfile) {
                    Image(systemName: "person.crop.circle.fill").font(.system(size: 30)).foregroundStyle(grey)
                }
                .buttonStyle(.plain)
                Spacer()
                input.add
            }
            HStack(spacing: 14) {
                Image(systemName: "chevron.left").font(.system(size: 13, weight: .bold)).foregroundStyle(grey)
                Text("TODAY").font(.system(size: 15, weight: .bold)).tracking(1.2).foregroundStyle(.white)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(grey.opacity(0.4))
            }
        }
        .padding(.top, 6)
    }

    private var dials: some View {
        HStack(spacing: 0) {
            dial(String(localized: "SLEEP"), value: input.rest, text: input.rest.map { "\(Int($0.rounded()))%" }, tint: sleepBlue)
            dial(String(localized: "RECOVERY"), value: input.charge, text: input.charge.map { "\(Int($0.rounded()))%" },
                 tint: recoveryTint(input.charge))
            dial(String(localized: "STRAIN"), value: input.effort, text: input.effort.map { String(format: "%.0f", $0) }, tint: strainBlue)
        }
        .padding(.vertical, 6)
    }

    private func recoveryTint(_ c: Double?) -> Color {
        guard let c else { return grey }
        if c < 34 { return Color(red: 1.0, green: 0.0, blue: 0.15) }
        if c < 67 { return Color(red: 1.0, green: 0.87, blue: 0.0) }
        return Color(red: 0.09, green: 0.93, blue: 0.02)
    }

    private func dial(_ label: String, value: Double?, text: String?, tint: Color) -> some View {
        VStack(spacing: 10) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.10), lineWidth: 7)
                Circle().trim(from: 0, to: CGFloat((value ?? 0) / 100))
                    .stroke(tint, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(text ?? "–").font(.system(size: 24, weight: .bold)).monospacedDigit().foregroundStyle(.white)
            }
            .frame(width: 96, height: 96)
            Text(label).font(.system(size: 12, weight: .bold)).tracking(1).foregroundStyle(grey)
        }
        .frame(maxWidth: .infinity)
    }

    private func outlook(_ title: String) -> some View {
        Button(action: input.onCoach) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("DAILY OUTLOOK").font(.system(size: 12, weight: .bold)).tracking(1).foregroundStyle(grey)
                    Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(grey)
                }
                Text(title).font(.system(size: 17, weight: .bold)).foregroundStyle(.white)
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                if let r = input.adviceReason {
                    Text(r).font(.system(size: 15)).foregroundStyle(grey).multilineTextAlignment(.leading).lineLimit(3)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func section(_ title: String, trailing: String? = nil) -> some View {
        HStack {
            Text(title).font(.system(size: 13, weight: .bold)).tracking(1).foregroundStyle(.white)
            Spacer()
            if let trailing { Text(trailing).font(.system(size: 12, weight: .semibold)).tracking(0.5).foregroundStyle(grey) }
        }
    }

    private var activities: some View {
        VStack(alignment: .leading, spacing: 8) {
            section(String(localized: "TODAY'S ACTIVITIES"))
            if let s = input.sleeps.last {
                activity(tag: s.minutesAsleep.map { Self.hm($0) } ?? "–", tint: sleepBlue,
                         title: String(localized: "SLEEP"), start: s.start, end: s.end)
            }
            ForEach(input.workouts.suffix(3), id: \.id) { w in
                activity(tag: w.effort.map { String(format: "%.0f", $0) } ?? "–", tint: strainBlue,
                         title: w.sport.uppercased(), start: w.start, end: w.end)
            }
            if input.sleeps.isEmpty && input.workouts.isEmpty {
                Text("Nothing yet today").font(.system(size: 15)).foregroundStyle(grey)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(16)
                    .background(card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
    }

    private func activity(tag: String, tint: Color, title: String, start: Date, end: Date) -> some View {
        HStack(spacing: 14) {
            Text(tag).font(.system(size: 15, weight: .bold)).monospacedDigit().foregroundStyle(.black)
                .frame(width: 58, height: 40)
                .background(tint, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            Text(title).font(.system(size: 15, weight: .bold)).tracking(0.6).foregroundStyle(.white).lineLimit(1)
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(start.formatted(date: .omitted, time: .shortened)).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                Text(end.formatted(date: .omitted, time: .shortened)).font(.system(size: 13)).foregroundStyle(grey)
            }
        }
        .padding(12)
        .background(card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private static func hm(_ minutes: Double) -> String {
        let m = Int(minutes.rounded())
        return String(format: "%d:%02d", m / 60, m % 60)
    }

    private var keyFigures: some View {
        let rows = ProtoTodayData.readings(vitals).filter { $0.value != nil }
        let steps = repo.days.last?.steps.map(Double.init)
        let stepsHistory = repo.days.suffix(31).dropLast().compactMap { $0.steps.map(Double.init) }
        return VStack(alignment: .leading, spacing: 8) {
            section(String(localized: "KEY METRICS"), trailing: String(localized: "VS. 30-DAY AVG"))
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.key) { i, r in
                    if i > 0 { Rectangle().fill(Color.white.opacity(0.08)).frame(height: 0.5) }
                    NavigationLink(value: TabRoute.metric(r.key)) {
                        figure(r.label.uppercased(), value: r.value.map(r.format) ?? "–", unit: r.unit,
                               trend: ProtoTrend(value: r.value, history: r.sparkline), format: r.format)
                    }
                    .buttonStyle(.plain)
                }
                if let steps {
                    Rectangle().fill(Color.white.opacity(0.08)).frame(height: 0.5)
                    figure(String(localized: "STEPS"), value: steps.formatted(.number.precision(.fractionLength(0))), unit: "",
                           trend: ProtoTrend(value: steps, history: Array(stepsHistory)),
                           format: { $0.formatted(.number.precision(.fractionLength(0))) })
                }
            }
            .padding(.horizontal, 16)
            .background(card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    private func figure(_ label: String, value: String, unit: String, trend: ProtoTrend, format: (Double) -> String) -> some View {
        HStack {
            Text(label).font(.system(size: 13, weight: .bold)).tracking(0.8).foregroundStyle(grey)
            Spacer()
            if let a = trend.arrow { Image(systemName: a).font(.system(size: 9)).foregroundStyle(.white) }
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value).font(.system(size: 20, weight: .bold)).monospacedDigit().foregroundStyle(.white)
                if !unit.isEmpty { Text(unit).font(.system(size: 12, weight: .semibold)).foregroundStyle(grey) }
            }
            Text(trend.average.map(format) ?? "–").font(.system(size: 15, weight: .semibold)).monospacedDigit()
                .foregroundStyle(grey).frame(width: 64, alignment: .trailing)
        }
        .padding(.vertical, 14)
        .contentShape(Rectangle())
    }
}

// MARK: - F

/// Forge's ring card with the key figures as a list: value, an arrow against the last 30 days and that average;
/// a plain sentence only under a figure that stands out.
struct ProtoCardValuesMixed: View {
    @EnvironmentObject private var repo: Repository
    @ObservedObject private var vitals = ForgeVitalsReadout.shared

    var body: some View {
        let rows = ProtoTodayData.readings(vitals).filter { $0.value != nil }
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Text("Ø 30 days").font(.system(.caption, design: .rounded, weight: .medium)).foregroundStyle(ForgeColor.secondary)
                    .frame(width: 70, alignment: .trailing)
            }
            .padding(.bottom, 2)
            ForEach(Array(rows.enumerated()), id: \.element.key) { i, r in
                if i > 0 { Rectangle().fill(ForgeColor.separator).frame(height: 0.5).padding(.leading, 18) }
                NavigationLink(value: TabRoute.metric(r.key)) { row(r) }.buttonStyle(.plain)
            }
            if let steps = repo.days.last?.steps {
                Rectangle().fill(ForgeColor.separator).frame(height: 0.5).padding(.leading, 18)
                let history = repo.days.suffix(31).dropLast().compactMap { $0.steps.map(Double.init) }
                line(label: String(localized: "Steps"), color: ForgeColor.effort, value: Double(steps).formatted(.number.precision(.fractionLength(0))),
                     unit: "", trend: ProtoTrend(value: Double(steps), history: Array(history)),
                     format: { $0.formatted(.number.precision(.fractionLength(0))) }, sentence: nil)
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .task(id: vitals.key(repo: repo, now: Date())) { await vitals.resolve(repo: repo) }
    }

    private func row(_ r: BodyVitalReading) -> some View {
        line(label: r.label, color: r.metricColor, value: r.value.map(r.format) ?? "–", unit: r.unit,
             trend: ProtoTrend(value: r.value, history: r.sparkline), format: r.format,
             sentence: r.banding.band == .outOfRange ? ProtoCardValues.sentence(r) : nil)
    }

    private func line(label: String, color: Color, value: String, unit: String, trend: ProtoTrend,
                      format: (Double) -> String, sentence: String?) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 10) {
                Circle().fill(color).frame(width: 8, height: 8).accessibilityHidden(true)
                Text(label).font(.system(.subheadline, design: .rounded, weight: .semibold)).foregroundStyle(ForgeColor.text)
                Spacer(minLength: 6)
                if let a = trend.arrow {
                    Image(systemName: a).font(.system(size: 8)).foregroundStyle(sentence == nil ? ForgeColor.secondary : ForgeColor.effortInk)
                }
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(value).font(.system(size: 22, weight: .semibold, design: .rounded)).monospacedDigit().foregroundStyle(ForgeColor.text)
                    if !unit.isEmpty { Text(unit).font(.system(.caption, design: .rounded)).foregroundStyle(ForgeColor.secondary) }
                }
                Text(trend.average.map(format) ?? "–").font(.system(.subheadline, design: .rounded)).monospacedDigit()
                    .foregroundStyle(ForgeColor.secondary).frame(width: 70, alignment: .trailing)
            }
            if let sentence {
                Text(sentence).font(.system(.footnote, design: .rounded)).foregroundStyle(ForgeColor.effortInk)
                    .padding(.leading, 18).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
#endif

#if os(iOS)
// MARK: - G

/// Design prototype G (`--proto-today g`): E's order (rings, the day's advice, today's activities, the figures
/// against 30 days) in Forge's own clothes: Charge, Effort and Rest, Forge's colours with the rings' glow,
/// SF Rounded in sentence case and a dark ground with Forge's ink tone.
/// The colours a G page is dressed in: Forge's own, or OLED black with one quiet tone (sand or white).
struct ProtoPalette {
    var background: AnyView
    var card: Color
    var text: Color
    var secondary: Color
    var label: Color
    var alert: Color
    var charge: (Double?) -> Color
    var effort: Color
    var rest: Color
    var glow: Bool
    var dot: (Color) -> Color
    var scheme: ColorScheme = .dark

    static let forge = ProtoPalette(
        background: AnyView(LinearGradient(colors: [Color(red: 0.11, green: 0.12, blue: 0.19), Color(red: 0.05, green: 0.06, blue: 0.09)],
                                           startPoint: .top, endPoint: .center)),
        card: Color.white.opacity(0.07), text: ForgeColor.text, secondary: ForgeColor.secondary, label: ForgeColor.chargeInk,
        alert: ForgeColor.effortInk, charge: { $0.map { StrandPalette.recoveryColor($0) } ?? ForgeColor.charge },
        effort: ForgeColor.effort, rest: ForgeColor.rest, glow: true, dot: { $0 })

    static func oled(_ tone: Color) -> ProtoPalette {
        ProtoPalette(background: AnyView(Color.black), card: Color(white: 0.075), text: .white, secondary: Color(white: 0.56),
                     label: tone, alert: tone, charge: { _ in tone }, effort: tone, rest: tone, glow: false,
                     dot: { _ in Color(white: 0.35) })
    }

    /// Forge's colours kept, only the ground changed.
    static func ground(_ background: AnyView, card: Color, scheme: ColorScheme) -> ProtoPalette {
        var p = forge
        p.background = background
        p.card = card
        p.scheme = scheme
        return p
    }

    static let onBlack = ground(AnyView(Color.black), card: Color(white: 0.085), scheme: .dark)
    static let onNavy = ground(AnyView(LinearGradient(colors: [Color(red: 0.06, green: 0.13, blue: 0.27), Color(red: 0.03, green: 0.07, blue: 0.15)],
                                                      startPoint: .top, endPoint: .bottom)),
                               card: Color.white.opacity(0.08), scheme: .dark)
    static let onSand = ground(AnyView(LinearGradient(colors: [Color(red: 0.95, green: 0.91, blue: 0.84), Color(red: 0.91, green: 0.86, blue: 0.77)],
                                                      startPoint: .top, endPoint: .bottom)),
                               card: Color.white.opacity(0.6), scheme: .light)

    static let sand = oled(Color(red: 0.89, green: 0.83, blue: 0.71))
    static let white = oled(Color(white: 0.94))
}

struct ProtoTodayForgeList: View {
    /// The figure list's column widths, shared by its header and its rows.
    private enum Col {
        static let arrow: CGFloat = 16
        static let value: CGFloat = 62
        static let unit: CGFloat = 40
        static let usual: CGFloat = 44
    }
    let input: ProtoTodayInput
    var pal: ProtoPalette = .forge
    @EnvironmentObject private var repo: Repository
    @ObservedObject private var vitals = ForgeVitalsReadout.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header
                rings
                if let t = input.adviceTitle { day(t) }
                activities
                figures
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 120)
        }
        .scrollIndicators(.hidden)
        .forgeDemoScrollAnchor()
        .background(pal.background.ignoresSafeArea())
        .environment(\.colorScheme, pal.scheme)
        .task(id: repo.refreshSeq) { await vitals.resolve(repo: repo) }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Today").font(.system(size: 28, weight: .bold, design: .rounded)).foregroundStyle(pal.text)
                HStack(spacing: 10) {
                    Image(systemName: "chevron.left").font(.system(size: 12, weight: .semibold))
                    Text(Date().formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(AppLanguage.activeLocale)))
                        .font(.system(.subheadline, design: .rounded, weight: .medium))
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).opacity(0.35)
                }
                .foregroundStyle(pal.secondary)
            }
            Spacer()
            input.add
            Button(action: input.onProfile) { ProtoGlassIcon(symbol: "gearshape", light: pal.scheme == .dark) }.buttonStyle(.plain)
        }
        .padding(.top, 6)
    }

    private var rings: some View {
        HStack(spacing: 0) {
            ring(String(localized: "Charge"), value: input.charge, text: input.charge.map { "\(Int($0.rounded()))" },
                 tint: pal.charge(input.charge))
            ring(String(localized: "Effort"), value: input.effort, text: input.effort.map { String(format: "%.0f", $0) },
                 tint: pal.effort)
            ring(String(localized: "Rest"), value: input.rest, text: input.rest.map { "\(Int($0.rounded()))" },
                 tint: pal.rest)
        }
    }

    private func ring(_ label: String, value: Double?, text: String?, tint: Color) -> some View {
        Group {
            VStack(spacing: 10) {
                ZStack {
                    Circle().stroke(tint.opacity(0.16), lineWidth: 8)
                    Circle().trim(from: 0, to: CGFloat((value ?? 0) / 100))
                        .stroke(tint, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .shadow(color: tint.opacity(pal.glow ? 0.7 : 0), radius: 8)
                    Text(text ?? "–").font(.system(size: 28, weight: .semibold, design: .rounded)).monospacedDigit()
                        .foregroundStyle(pal.text)
                }
                .frame(width: 92, height: 92)
                Text(label).font(.system(.subheadline, design: .rounded, weight: .semibold)).foregroundStyle(pal.secondary)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func title(_ text: String, trailing: String? = nil) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text).font(.system(.title3, design: .rounded, weight: .semibold)).foregroundStyle(pal.text)
            Spacer()
            if let trailing { Text(trailing).font(.system(.footnote, design: .rounded)).foregroundStyle(pal.secondary) }
        }
    }

    private func day(_ advice: String) -> some View {
        Button(action: input.onCoach) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Your day").font(.system(.footnote, design: .rounded, weight: .semibold)).foregroundStyle(pal.label)
                    Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(pal.secondary)
                }
                Text(advice).font(.system(size: 19, weight: .semibold, design: .rounded)).foregroundStyle(pal.text)
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                if let r = input.adviceReason {
                    Text(r).font(.system(.subheadline, design: .rounded)).foregroundStyle(pal.secondary)
                        .multilineTextAlignment(.leading).lineLimit(3)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .background(pal.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var activities: some View {
        VStack(alignment: .leading, spacing: 10) {
            title(String(localized: "Today"))
            VStack(spacing: 0) {
                if let s = input.sleeps.last {
                    activity(symbol: "moon.fill", tint: pal.rest, tag: s.minutesAsleep.map { Self.hm($0) } ?? "–",
                             title: String(localized: "Night"), start: s.start, end: s.end)
                }
                ForEach(input.workouts.suffix(3), id: \.id) { w in
                    Rectangle().fill(pal.text.opacity(0.1)).frame(height: 0.5).padding(.leading, 52)
                    activity(symbol: "figure.run", tint: pal.effort, tag: w.effort.map { String(format: "%.0f", $0) } ?? "–",
                             title: w.sport, start: w.start, end: w.end)
                }
                if input.sleeps.isEmpty && input.workouts.isEmpty {
                    Text("Nothing yet today").font(.system(.subheadline, design: .rounded)).foregroundStyle(pal.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 14)
                }
            }
            .padding(.horizontal, 16)
            .background(pal.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }

    private func activity(symbol: String, tint: Color, tag: String, title: String, start: Date, end: Date) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 15, weight: .semibold)).foregroundStyle(tint).frame(width: 40, height: 40)
                .background(tint.opacity(0.16), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(.body, design: .rounded, weight: .semibold)).foregroundStyle(pal.text).lineLimit(1)
                Text("\(start.formatted(date: .omitted, time: .shortened)) – \(end.formatted(date: .omitted, time: .shortened))")
                    .font(.system(.footnote, design: .rounded)).foregroundStyle(pal.secondary)
            }
            Spacer()
            Text(tag).font(.system(size: 20, weight: .semibold, design: .rounded)).monospacedDigit().foregroundStyle(tint)
        }
        .padding(.vertical, 12)
    }

    private static func hm(_ minutes: Double) -> String {
        let m = Int(minutes.rounded())
        return "\(m / 60) h \(m % 60)"
    }

    private var figures: some View {
        let rows = ProtoTodayData.readings(vitals).filter { $0.value != nil }
        let steps = repo.days.last?.steps.map(Double.init)
        let stepsHistory = Array(repo.days.suffix(31).dropLast().compactMap { $0.steps.map(Double.init) })
        let count: (Double) -> String = { $0.formatted(.number.precision(.fractionLength(0))) }
        return VStack(alignment: .leading, spacing: 10) {
            title(String(localized: "Your values"))
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    Spacer()
                    Text("Today").frame(width: Col.arrow + Col.value, alignment: .trailing)
                    Color.clear.frame(width: Col.unit, height: 1)
                    Text(verbatim: "Ø").frame(width: Col.usual, alignment: .trailing)
                }
                .font(.system(.caption, design: .rounded, weight: .medium))
                .foregroundStyle(pal.secondary)
                .padding(.top, 12)
                ForEach(Array(rows.enumerated()), id: \.element.key) { i, r in
                    if i > 0 { Rectangle().fill(pal.text.opacity(0.1)).frame(height: 0.5) }
                    NavigationLink(value: TabRoute.metric(r.key)) {
                        figure(r.label, color: r.metricColor, value: r.value.map(r.format) ?? "–", unit: r.unit,
                               trend: ProtoTrend(value: r.value, history: r.sparkline), format: r.format,
                               sentence: r.banding.band == .outOfRange ? ProtoCardValues.sentence(r) : nil)
                    }
                    .buttonStyle(.plain)
                }
                if let steps {
                    Rectangle().fill(pal.text.opacity(0.1)).frame(height: 0.5)
                    figure(String(localized: "Steps"), color: pal.effort, value: count(steps), unit: "",
                           trend: ProtoTrend(value: steps, history: stepsHistory), format: count, sentence: nil)
                }
            }
            .padding(.horizontal, 16)
            .background(pal.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }

    private func figure(_ label: String, color: Color, value: String, unit: String, trend: ProtoTrend,
                        format: (Double) -> String, sentence: String?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            // Fixed columns, so every figure, unit and usual value stands on one line down the list whatever the
            // unit's width or whether an arrow shows.
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                HStack(spacing: 10) {
                    Circle().fill(pal.dot(color)).frame(width: 8, height: 8).accessibilityHidden(true)
                    Text(label).font(.system(.body, design: .rounded, weight: .medium)).foregroundStyle(pal.text).lineLimit(1)
                }
                Spacer(minLength: 6)
                Group {
                    if let a = trend.arrow {
                        Image(systemName: a).font(.system(size: 8)).foregroundStyle(sentence == nil ? pal.secondary : pal.alert)
                    } else { Color.clear.frame(height: 1) }
                }
                .frame(width: Col.arrow)
                Text(value).font(.system(size: 22, weight: .semibold, design: .rounded)).monospacedDigit().foregroundStyle(pal.text)
                    .frame(width: Col.value, alignment: .trailing)
                Text(unit).font(.system(.caption, design: .rounded)).foregroundStyle(pal.secondary)
                    .padding(.leading, 4).frame(width: Col.unit, alignment: .leading)
                Text(trend.average.map(format) ?? "–").font(.system(.subheadline, design: .rounded)).monospacedDigit()
                    .foregroundStyle(pal.secondary).frame(width: Col.usual, alignment: .trailing)
            }
            if let sentence {
                Text(sentence).font(.system(.footnote, design: .rounded)).foregroundStyle(pal.alert)
                    .padding(.leading, 18).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 13)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
#endif
