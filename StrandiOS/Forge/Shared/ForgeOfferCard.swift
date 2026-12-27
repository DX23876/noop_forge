#if os(iOS)
import SwiftUI
import StrandCore
import WhoopStore

/// Which offers are still open. A card that is not drawn cannot ask the store, so the page asks for the offers it can show
/// (`readsOffers`), and the cards read the answer here.
@MainActor
final class ForgeOffers: ObservableObject {
    static let shared = ForgeOffers()
    @Published private(set) var open: Set<OfferAnswers.Offer> = []

    func read(_ offers: [OfferAnswers.Offer], store: WhoopStore) async {
        for offer in offers {
            // Unreadable is not "nobody answered": then nothing is asked.
            do { if try await OfferAnswers.answer(offer, store: store) == nil { open.insert(offer) } else { open.remove(offer) } } catch { open.remove(offer) }
        }
    }

    /// Kept for good; the card is gone at once.
    func answer(_ answer: OfferAnswers.Answer, _ offer: OfferAnswers.Offer, repo: Repository) {
        withAnimation(.snappy) { _ = open.remove(offer) }
        Task {
            guard let store = await repo.storeHandle() else { return }
            try? await OfferAnswers.set(answer, for: offer, store: store, now: Int(Date().timeIntervalSince1970))
        }
    }
}

extension View {
    /// Reads which of `offers` nobody has answered yet, for the `ForgeOfferCard`s of the page.
    func readsOffers(_ offers: OfferAnswers.Offer...) -> some View { modifier(ForgeReadsOffers(offers: offers)) }
}

private struct ForgeReadsOffers: ViewModifier {
    let offers: [OfferAnswers.Offer]
    @EnvironmentObject private var repo: Repository

    func body(content: Content) -> some View {
        content.task {
            guard let store = await repo.storeHandle() else { return }
            await ForgeOffers.shared.read(offers, store: store)
        }
    }
}

/// Something the app offers by itself: a question, a yes and a "No, thanks". The answer is kept with the wearer's other
/// entries (`OfferAnswers`), so it comes along in a backup and nobody is asked twice. Draws nothing until the page has read
/// (`readsOffers`) that nobody has answered yet.
///
/// Offers with an answer of their own (an easier session, a suggestion for the week) keep their own cards.
///
/// Analysis migration required: no.
struct ForgeOfferCard: View {
    let offer: OfferAnswers.Offer
    let title: String
    let text: String?
    let yes: String
    let no: String
    let tint: Color
    let onYes: () -> Void
    let onNo: () -> Void
    @EnvironmentObject private var repo: Repository
    @ObservedObject private var offers = ForgeOffers.shared

    /// `yes` says what it does in its own words ("Take them over").
    init(offer: OfferAnswers.Offer, title: String, text: String? = nil, yes: String, no: String = String(localized: "No, thanks"),
         tint: Color = ForgeColor.accent, onYes: @escaping () -> Void, onNo: @escaping () -> Void = {}) {
        self.offer = offer
        self.title = title
        self.text = text
        self.yes = yes
        self.no = no
        self.tint = tint
        self.onYes = onYes
        self.onNo = onNo
    }

    var body: some View {
        if offers.open.contains(offer) {
            VStack(alignment: .leading, spacing: 12) {
                Text(verbatim: title).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if let text {
                    Text(verbatim: text).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ForgeCardButtons(first: yes, second: no, tint: tint, onFirst: { answer(.yes); onYes() }, onSecond: { answer(.no); onNo() })
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .forgeCard(radius: ForgeRadius.card, padding: 16)
        }
    }

    private func answer(_ answer: OfferAnswers.Answer) { offers.answer(answer, offer, repo: repo) }
}
#endif
