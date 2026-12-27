#if os(iOS)
import SwiftUI
import StrandDesign
import WhoopStore

/// The last seven days' Charge, Effort and Rest as small stacked rings under the name of the page they open: the week is
/// the near end of Trends, so the card is its door rather than a second list row beside it. On Health, and on Today for a
/// wearer who put it there (`ForgePageCard.week`).
struct ForgeWeekInRingsCard: View {
    @WatchedRepository(.refresh) private var repo: Repository
    @State private var restByDay: [String: Double] = [:]

    var body: some View {
        let days = Array(repo.days.suffix(7))
        return NavigationLink(value: TabRoute.trends) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: NoopMetrics.space3) {
                    Image(systemName: "chart.line.uptrend.xyaxis")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(ForgeColor.charge)
                        .frame(width: 28)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Trends").font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text)
                        // The names in the rings' colours: what the card is about and its legend in one line.
                        HStack(spacing: 10) {
                            legend(DomainTheme.charge.productName, ForgeColor.charge)
                            legend(DomainTheme.effort.productName, ForgeColor.effort)
                            legend(DomainTheme.rest.productName, ForgeColor.rest)
                        }
                    }
                    Spacer(minLength: NoopMetrics.space2)
                    Image(systemName: "chevron.right").font(.system(.footnote, weight: .semibold))
                        .foregroundStyle(ForgeColor.tertiary)
                }
                if !days.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Last 7 days").font(ForgeFont.text(.caption, .semibold)).foregroundStyle(ForgeColor.secondary)
                        HStack(spacing: 0) {
                            ForEach(days, id: \.day) { d in
                                VStack(spacing: 4) {
                                    ForgeMiniRings(charge: d.recovery, effort: d.strain, rest: rest(d.day))
                                        .frame(width: 34, height: 34)
                                    Text(Self.weekday(d.day)).font(ForgeFont.text(.caption2)).foregroundStyle(ForgeColor.secondary)
                                }
                                .frame(maxWidth: .infinity)
                            }
                        }
                    }
                    .padding(12)
                    .background(ForgeCardSurface(radius: ForgeRadius.inner))
                }
            }
            // No wash: AgeLess right above already carries the green, and two green cards ran together.
            .forgeCard(radius: ForgeRadius.card, padding: 16)
        }
        .buttonStyle(LiquidPressStyle())
        .task(id: repo.refreshSeq) { await load() }
    }

    private func legend(_ name: String, _ color: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7).accessibilityHidden(true)
            Text(verbatim: name).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                .lineLimit(1).minimumScaleFactor(0.8)
        }
    }

    private static let dayKeyParser: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    /// Weekday letters by day and language. Formatting builds a date formatter each time, and the week strip
    /// asked for seven of them on every render of the page.
    @MainActor private static var weekdayMemo: [String: String] = [:]

    @MainActor private static func weekday(_ key: String) -> String {
        let locale = AppLanguage.activeLocale
        let memoKey = key + "|" + locale.identifier
        if let known = weekdayMemo[memoKey] { return known }
        guard let date = dayKeyParser.date(from: key) else { return "" }
        let text = date.formatted(.dateTime.weekday(.narrow).locale(locale))
        if weekdayMemo.count > 400 { weekdayMemo.removeAll() }
        weekdayMemo[memoKey] = text
        return text
    }

    private func load() async {
        let rest = await repo.exploreSeries(key: "sleep_performance", source: Repository.whoopSource, days: 14)
        restByDay = Dictionary(rest.map { ($0.day, $0.value) }, uniquingKeysWith: { _, last in last })
    }

    /// A day's Rest for the week's rings: the stored series once read, before that the figure memory already
    /// holds (`DashboardRestScore`, the one Today's ring draws), so the rings are whole on the first frame.
    private func rest(_ day: String) -> Double? {
        restByDay[day] ?? DashboardRestScore.value(day: day, days: repo.days, importedSleep: repo.importedSleep,
                                                   restTraits: repo.restTraits)
    }
}
#endif
