#if os(iOS)
import SwiftUI
import StrandAnalytics
import StrandCore
import StrandDesign

// What an illness hint is about, on the Charge page (2026-12-26): Today says it as one message and opens this page, which
// holds the signals, that it is no diagnosis, and the question that can calm it.

/// Shown while the app raises the hint, also after its message was put away on Today. A leaf of its own observing the app
/// model, so the live stream does not redraw the page.
struct ForgeIllnessBlock: View {
    @FollowsSettings private var followed
    @EnvironmentObject private var model: AppModel
    @WatchedRepository(.refresh) private var repo: Repository

    var body: some View {
        if let alert = model.healthAlert {
            let hint = IllnessHintText.hint(days: repo.days, message: alert.message.rawValue)
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill").font(ForgeFont.cardTitle)
                        .foregroundStyle(StrandPalette.statusWarningForeground)
                        .accessibilityHidden(true)
                    Text(hint.title).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text)
                }
                ForEach(hint.signals, id: \.self) { line in
                    Text(verbatim: line).font(ForgeFont.body).foregroundStyle(ForgeColor.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(hint.note).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(hint.notDiagnosis).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                ForgeCauseChips {}.padding(.top, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .forgeCard(radius: ForgeRadius.card, padding: 16)
        }
    }
}

/// What may explain raised signals or a low morning, one tap each: a journal entry for today with a fixed key, which the
/// warning reads in every language, so it calms down when the cause is known.
struct ForgeCauseChips: View {
    let onLogged: () async -> Void

    @EnvironmentObject private var model: AppModel
    @WatchedRepository(.refresh) private var repo: Repository

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Something that explains it?").font(ForgeFont.text(.footnote, .medium))
                .foregroundStyle(ForgeColor.secondaryOnPicture)
            FlowRows(spacing: 8) {
                ForEach(JournalCause.chips, id: \.self) { cause in
                    ForgeChip(title: cause.chipTitle) { log(cause) }
                }
            }
        }
    }

    private func log(_ cause: JournalCause) {
        Task {
            await repo.saveJournalAnswer(day: Repository.logicalDayKey(Date()), question: cause.behaviourKey,
                                         answeredYes: true, notes: cause.key)
            // "Unwell" and the status "Sick" are the same statement about the same day. Keeping them apart
            // let the wearer answer the warning while the app went on proposing training, so the chip sets
            // the status too. `settingSick` owns both bounds: it never shortens a status the wearer set
            // themselves, and one tap lasts only for today.
            if cause == .sick, let sick = ActivityStatus.settingSick(from: ActivityStatusStore.load()) {
                ActivityStatusStore.save(sick)
            }
            model.reevaluateIllness()
            await onLogged()
        }
    }
}
#endif
