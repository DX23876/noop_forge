#if os(iOS)
import SwiftUI
import StrandAnalytics
import StrandCore
import StrandDesign
import StrandTraining

/// What waits on a way when it is started at a time of day: when one is back, light, weather, wind, what it asks and what to take. Only lines
/// something is known about. Nothing is asked online for it.
///
/// Analysis migration required: no.
struct WayBeforeCard: View {
    let way: WayPace.Read
    @EnvironmentObject private var repo: Repository
    @EnvironmentObject private var profile: ProfileStore
    @FollowsSettings(UnitPrefs.distanceSystemKey, UnitPrefs.systemKey, UnitPrefs.temperatureKey, UnitPrefs.effortScaleKey) private var followed
    @State private var minute = WayOutlook.nextStart(now: WaysClock.now, timeZone: .current)
    @State private var outlook: WayOutlook?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: WayOutlookText.title).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text).accessibilityAddTraits(.isHeader)
            DatePicker(selection: start, displayedComponents: .hourAndMinute) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: WayOutlookText.start).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                    if outlook?.isTomorrow == true { Text(verbatim: WayOutlookText.tomorrow).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary) }
                }
            }
            .tint(ForgeColor.trainingAccent)
            .frame(minHeight: 44)
            if let outlook {
                ForEach(WayOutlookText.lines(outlook)) { line in
                    ForgeRowDivider(inset: 0)
                    row(line)
                }
                if let source = WayOutlookText.source(outlook) { Text(verbatim: source).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary).padding(.top, 4) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard()
        .task(id: minute) { await read() }
    }

    private func row(_ line: WayOutlookLine) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 12) { title(line); Spacer(minLength: 8); value(line) }
                VStack(alignment: .leading, spacing: 2) { title(line); value(line) }
            }
            if let detail = line.detail { Text(verbatim: detail).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true) }
        }
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func title(_ line: WayOutlookLine) -> some View { Text(verbatim: line.title).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary) }
    private func value(_ line: WayOutlookLine) -> some View { Text(verbatim: line.value).font(ForgeFont.rowLabel).monospacedDigit().foregroundStyle(ForgeColor.text) }

    private var start: Binding<Date> {
        Binding(get: { Calendar.current.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: Date()) ?? Date() },
                set: { date in
                    let c = Calendar.current.dateComponents([.hour, .minute], from: date)
                    minute = (c.hour ?? 0) * 60 + (c.minute ?? 0)
                })
    }

    private func read() async {
        guard let store = await repo.storeHandle() else { return }
        await ForgecoreModel.shared.read(repo, profile)
        var battery: EnergyBattery.Reading?
        if case .ready(let reading) = ForgecoreModel.shared.phase { battery = reading }
        let settings = TrainingSafety.Settings.decode(UserDefaults.standard.string(forKey: TrainingSafety.settingsKey))
        let wearer = WayOutlook.Wearer(weightKg: await repo.latestWeightKg(), heightCm: UserDefaults.standard.object(forKey: "profile.heightCm") as? Double,
                                       maxHR: Double(profile.hrMax), sex: profile.sex, safety: EnduranceSafety(settings, age: profile.age > 0 ? profile.age : nil), battery: battery)
        let read = await WayOutlook.read(way, startMinute: minute, wearer: wearer, reader: repo.storeReader(store), now: WaysClock.now, timeZone: .current)
        if !Task.isCancelled { outlook = read }
    }
}
#endif
