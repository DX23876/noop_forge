#if os(iOS)
import CoreLocation
import SwiftUI
import StrandCore
import StrandDesign
import StrandTraining
import WhoopStore

/// "Share a picture" of any workout: the wearer sees it first and decides what stands on it. Which line may be drawn and which figures fit it
/// comes from the core (`ShareBook`), so the way around home never leaves the phone. Package W1.
///
/// Analysis migration required: no.
struct WorkoutPictureSheet: View {
    let row: WorkoutRow

    private enum Load { case reading, failed, refused(String), ready }
    private static let whole = "wholeDistance", ends = "showEnds"
    @EnvironmentObject private var repo: Repository
    @Environment(\.dismiss) private var dismiss
    @State private var load = Load.reading
    @State private var question: ShareBook.Question?
    @State private var picture: ShareBook.Picture?
    @State private var hasRoute = false
    /// What the wearer asks for, and what `picture` was made for. Nothing is shared while they differ.
    @State private var asked = Set(ShareBook.Field.allCases.filter(\.isOnByDefault).map(\.rawValue))
    @State private var made: Set<String>?
    @State private var busy = false
    @State private var saveFailed = false

    var body: some View {
        switch load {
        case .ready where question == nil:
            ForgeShareSheet(fileName: "forge-workout-\(row.startTs).png", options: options, note: picture?.note?.words, allowed: picture != nil && made == asked,
                            changed: { asked = $0 }) { _, format in
                if let picture { WorkoutPictureCard(picture: picture, format: format, speed: WorkoutCatalog.usesSpeedReadout(for: row.sport)) } else { ForgeColor.card }
            }
            .task(id: asked) { await read() }
        default:
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) { waiting }.padding(ForgeSpacing.gutterDetail)
                }
                .background(ForgeColor.canvas.ignoresSafeArea())
                .navigationTitle(Text("Share a picture"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            }
            .task { await begin() }
        }
    }

    @ViewBuilder private var waiting: some View {
        switch load {
        case .reading: ForgePageLoading(cards: 2)
        case .failed: ForgeStateLine(.failed(retry: { Task { await begin() } }))
        case .refused(let why):
            Text(verbatim: why).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
            Button("Try again") { Task { await begin() } }.font(ForgeFont.rowLabel).tint(ForgeColor.accent).frame(minHeight: 44)
        case .ready: if let question { place(question) }
        }
    }

    /// Asked once for a spot, before the first picture that would show it.
    @ViewBuilder private func place(_ q: ShareBook.Question) -> some View {
        Text(verbatim: q.text.words).font(ForgeFont.bodyStrong).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
        ForgeWayMap(ways: [], circle: .init(center: CLLocationCoordinate2D(latitude: q.spot.lat, longitude: q.spot.lon), meters: q.radiusM), height: 220, spoken: q.text.words)
        Text(verbatim: ShareText.what.words).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
        if saveFailed { Text("Changes could not be saved.").font(ForgeFont.caption).foregroundStyle(ForgeColor.text) }
        ForgeCardButtons(first: ShareText.yes.words, second: ShareText.no.words, busy: busy, onFirst: { answer(q, isPrivate: true) }, onSecond: { answer(q, isPrivate: false) })
    }

    private var options: [ForgePictureOption] {
        ShareBook.Field.allCases.map { ForgePictureOption(id: $0.rawValue, label: ShareText.field($0).words, startsOn: $0.isOnByDefault) }
            + (hasRoute ? [ForgePictureOption(id: Self.whole, label: ShareText.wholeDistance.words, startsOn: false),
                           ForgePictureOption(id: Self.ends, label: ShareText.showEnds.words, startsOn: false)] : [])
    }

    private func answer(_ q: ShareBook.Question, isPrivate: Bool) {
        busy = true; saveFailed = false
        Task {
            defer { busy = false }
            guard let store = await repo.storeHandle() else { saveFailed = true; return }
            let now = Int(Date().timeIntervalSince1970)
            do {
                if isPrivate {
                    _ = try await WayBook.savePlace(name: String(localized: "Private place"), lat: q.spot.lat, lon: q.spot.lon, radiusM: q.radiusM, store: store, now: now)
                } else { try await ShareBook.notPrivate(lat: q.spot.lat, lon: q.spot.lon, store: store, now: now) }
                question = nil; load = .reading
                await read()
            } catch { saveFailed = true }
        }
    }

    private func begin() async {
        load = .reading
        guard let store = await repo.storeHandle(), let key = await SessionMeasures.key(startTs: row.startTs, sport: row.sport, store: store) else { load = .failed; return }
        do {
            question = try await ShareBook.placeQuestion(for: .workout(key), store: store, now: Int(Date().timeIntervalSince1970), timeZone: .current)
            if question != nil { load = .ready } else { await read() }
        } catch let r as WayBook.PlaceRefusal { load = .refused(WayText.refusal(r).words) } catch { load = .failed }
    }

    private func read() async {
        guard made != asked || picture == nil else { load = .ready; return }
        let wanted = asked
        guard let store = await repo.storeHandle(), let key = await SessionMeasures.key(startTs: row.startTs, sport: row.sport, store: store) else { load = .failed; return }
        var o = ShareBook.Options()
        o.fields = Set(wanted.compactMap(ShareBook.Field.init))
        o.distance = wanted.contains(Self.whole) ? .whole : .drawn
        o.showsEnds = wanted.contains(Self.ends)
        do {
            guard let p = try await ShareBook.picture(of: key, options: o, store: store, now: Int(Date().timeIntervalSince1970), timeZone: .current) else {
                load = .refused(SpanText.refusal(.notFound).words); return
            }
            guard wanted == asked else { return }
            picture = p; made = wanted
            if !p.lines.isEmpty || p.allHidden { hasRoute = true }
            load = .ready
        } catch let r as WayBook.PlaceRefusal { picture = nil; load = .refused(WayText.refusal(r).words) } catch { if !Task.isCancelled { picture = nil; load = .failed } }
    }
}

/// The picture itself, always dark over the photo of the sport, at a fixed size so that it renders the same on every phone. The way is a line
/// without a map: no street name, no place.
struct WorkoutPictureCard: View {
    @FollowsSettings private var followed
    let picture: ShareBook.Picture
    let format: ForgePictureFormat
    /// Speed instead of pace, as the workout's page shows it.
    let speed: Bool

    private struct Fact: Identifiable { let id: String, value: String }

    private var facts: [Fact] {
        var out: [Fact] = []
        func add(_ f: ShareBook.Field, _ value: String?) { if let value { out.append(Fact(id: ShareText.field(f).words, value: value)) } }
        add(.distance, picture.distanceM.map(RaceUnits.distance))
        add(.time, picture.seconds.map(RaceUnits.clock))
        if speed, let s = picture.secondsPerKm, s > 0 { out.append(Fact(id: String(localized: "Speed"), value: RaceUnits.speed(1_000 / s))) } else { add(.pace, picture.secondsPerKm.map(RaceUnits.pace)) }
        add(.climb, picture.climbM.map(RaceUnits.height))
        add(.pulse, picture.pulse.map { "\(Int($0.rounded())) bpm" })
        return out
    }

    private var photo: String {
        switch picture.family {
        case .running: return WearerPicture.name("goalPhoto_run")
        case .walking: return WearerPicture.name("trainingPlanWalk")
        case .hiking: return "studioPhoto_hiking"
        case .cycling: return "goalPhoto_ride"
        case .swimming: return "goalPhoto_swim"
        case .strength: return "goalPhoto_strength"
        case .hiit: return WearerPicture.name("studioPhoto_hiit_m")
        case .rowing: return WearerPicture.name("studioPhoto_hybrid")
        case .mobility: return WearerPicture.name("studioPhoto_mobility")
        case .other: return "goalPhoto_fitness"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let sport = picture.sport { Text(verbatim: WorkoutSource.localizedDisplaySport(sport)).font(ThemeFonts.font(.headline, size: 22, weight: .semibold)).lineLimit(2).minimumScaleFactor(0.7) }
            if let day = picture.day, let date = StudioDateText.localDate(day) {
                Text(verbatim: date.formatted(.dateTime.day().month(.wide).year().locale(AppLanguage.activeLocale))).font(.system(size: 14)).opacity(0.8) // theme-ok: a shared picture has a fixed size on every phone
            }
            if picture.lines.isEmpty { Spacer(minLength: 0) } else {
                WayLine(lines: picture.lines).stroke(ForgeColor.onDarkPhoto, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                    .padding(8).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if let first = facts.first { figure(first, size: format == .tall ? 56 : 40, label: 14) }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .leading), count: 2), alignment: .leading, spacing: 6) {
                ForEach(facts.dropFirst()) { figure($0, size: 20, label: 12) }
            }
            Text(verbatim: "NOOP Forge").font(.system(size: 12, weight: .medium)).opacity(0.7) // theme-ok: a shared picture has a fixed size on every phone
        }
        .foregroundStyle(ForgeColor.onDarkPhoto)
        .padding(20)
        .frame(width: format.size.width, height: format.size.height, alignment: .leading)
        .background {
            Image(photo).resizable().scaledToFill()
                .overlay(LinearGradient(colors: [.black.opacity(0.6), .black.opacity(0.45), .black.opacity(0.85)], startPoint: .top, endPoint: .bottom))
        }
        .clipped()
        .dynamicTypeSize(.large)
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .combine)
    }

    private func figure(_ fact: Fact, size: CGFloat, label: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: fact.value).font(ThemeFonts.font(.figure, size: size, weight: ThemeFonts.figureWeight(size: size).fontWeight, defaultDesign: .rounded).monospacedDigit())
                .lineLimit(1).minimumScaleFactor(0.5)
            Text(verbatim: fact.id).font(.system(size: label)).opacity(0.8) // theme-ok: a shared picture has a fixed size on every phone
        }
    }
}

/// The parts of a way fitted into the frame, north up, with the same scale in both directions.
private struct WayLine: Shape {
    let lines: [[RouteFix]]

    func path(in rect: CGRect) -> Path {
        let all = lines.flatMap { $0 }
        guard let south = all.map(\.lat).min(), let north = all.map(\.lat).max(), let west = all.map(\.lon).min(), let east = all.map(\.lon).max() else { return Path() }
        let narrow = cos((south + north) / 2 * .pi / 180), wide = max((east - west) * narrow, 1e-6), high = max(north - south, 1e-6)
        let scale = min(rect.width / wide, rect.height / high)
        let left = rect.midX - wide * scale / 2, top = rect.midY - high * scale / 2
        var path = Path()
        for line in lines where line.count > 1 {
            path.addLines(line.map { CGPoint(x: left + ($0.lon - west) * narrow * scale, y: top + (north - $0.lat) * scale) })
        }
        return path
    }
}
#endif
