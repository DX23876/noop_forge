#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign
import StrandTraining
import WhoopStore

/// The places no shared picture may show (`WayBook.places`): what the circle does, the places, and one that cannot be read by name,
/// because until it is gone nothing can be shared.
///
/// Analysis migration required: no.
struct ForgePrivatePlacesPage: View {
    @FollowsSettings private var followed
    @State private var places: [PrivacyPlace]?
    @State private var unreadable: [String] = []
    @State private var question: ShareBook.Question?
    /// Whether files leave the places out as well; nil until it is read.
    @State private var hides: Bool?
    @State private var failed = false
    @State private var edited: PrivatePlaceSheet.Edited?
    @EnvironmentObject private var repo: Repository

    var body: some View {
        ForgePlainPage(title: AppPages.title(.privatePlaces), tab: .training, refresh: load) {
            if places?.isEmpty == true {
                RoutePhotoCard(photo: "routePhoto_private", title: String(localized: "Keep your front door to yourself"),
                               line: String(localized: "Mark your home once and it stays out of every picture."), room: 88)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text(verbatim: WayText.privacy.words).font(ForgeFont.text(.body)).foregroundStyle(ForgeColor.text)
                Text(verbatim: WayText.privacyLimit.words).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            if !unreadable.isEmpty { UnreadablePlacesCard(ids: unreadable, onDelete: remove, onRetry: again) }
            if let question { PlaceQuestionCard(question: question, onAnswered: again).id("\(question.spot.lat),\(question.spot.lon)") }
            if let places {
                ForgeGroup {
                    ForEach(places) { place in
                        Button { edited = .init(place: place) } label: {
                            ForgeRow(systemImage: "mappin.slash", tint: ForgeColor.trainingAccent, title: place.name.isEmpty ? String(localized: "Private place") : place.name,
                                     subtitle: String(localized: "Hidden within \(RaceUnits.distance(place.radiusM))"), plainMark: true)
                        }
                        .buttonStyle(.plain)
                        ForgeRowDivider(inset: 56)
                    }
                    Button { edited = .init(place: nil) } label: {
                        ForgeRow(systemImage: "plus", tint: ForgeColor.trainingAccent, title: String(localized: "Add a place"),
                                 subtitle: places.isEmpty ? String(localized: "Your home, for example") : nil, showsChevron: false, plainMark: true)
                    }
                    .buttonStyle(.plain)
                }
            }
            if let hides {
                ForgeGroup {
                    VStack(alignment: .leading, spacing: 4) {
                        Toggle(isOn: Binding(get: { hides }, set: { hide($0) })) {
                            Text(verbatim: RouteFiles.title.words).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                        }
                        .tint(ThemeControlChrome.controlTint(ForgeColor.trainingAccent)).frame(minHeight: 44)
                        Text(verbatim: RouteFiles.detail.words).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 8)
                }
            }
            if failed {
                ForgeStateLine(.failed(retry: again)).forgeCard(radius: ForgeRadius.card, padding: 16)
            } else if places == nil {
                ForgeStateLine(.loading()).forgeCard(radius: ForgeRadius.card, padding: 16)
            }
        }
        .task { await load() }
        .sheet(item: $edited) { PrivatePlaceSheet(edited: $0, onDone: again) }
    }

    private func again() { Task { await load() } }

    private func load() async {
        do {
            guard let store = await repo.storeHandle() else { failed = true; return }
            unreadable = try await WayBook.unreadablePlaces(store: store)
            places = try await WayBook.readablePlaces(store: store)
            hides = try await RouteFiles.hides(store: store)
            failed = false
            // Beside a place that cannot be read the core knows no answer; the page then offers nothing.
            question = unreadable.isEmpty ? try? await ShareBook.placeQuestion(for: .map, store: store, now: WaysClock.now, timeZone: .current) : nil
        } catch {
            if !Task.isCancelled { failed = true }
        }
    }

    private func hide(_ on: Bool) {
        let before = hides
        hides = on
        Task {
            do {
                guard let store = await repo.storeHandle() else { throw CancellationError() }
                try await RouteFiles.setHides(on, store: store, now: WaysClock.now)
            } catch {
                hides = before
                failed = true
            }
        }
    }

    private func remove(_ id: String) {
        Task {
            guard let store = await repo.storeHandle() else { failed = true; return }
            do { try await WayBook.deletePlace(id, store: store, now: WaysClock.now) } catch { failed = true }
            await load()
        }
    }
}
#endif
