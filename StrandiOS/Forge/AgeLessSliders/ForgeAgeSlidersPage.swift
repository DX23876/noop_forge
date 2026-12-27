#if os(iOS)
import SwiftUI
import StrandAnalytics
import StrandCore
import StrandDesign

/// "What if": the measures of the AgeLess page as sliders with the age that would follow, and the way of small steps to an age the
/// wearer picks. Everything is priced by the page's own model on its own newest week (`HealthspanSliders`), so an unmoved page says
/// exactly the AgeLess page's number. It plays through and stores nothing.
///
/// Analysis migration required: no.
struct ForgeAgeSlidersPage: View {
    @EnvironmentObject private var repo: Repository
    @EnvironmentObject private var profile: ProfileStore
    @State private var inputs: HealthspanSliders.Inputs?
    @State private var bodyFacts: HealthspanSliders.Body?
    @State private var read = false
    @State private var moved: [HealthspanSliders.Component: Double] = [:]

    var body: some View {
        ForgePlainPage(title: AppPages.title(.ageSliders), tab: .health) {
            if let inputs, let outcome = HealthspanSliders.outcome(inputs, moved: moved) {
                answer(outcome)
                ForgeSectionTitle(title: "Your measures")
                VStack(alignment: .leading, spacing: 0) {
                    let sliders = HealthspanSliders.sliders(inputs)
                    ForEach(sliders) { s in
                        AgeSliderRow(slider: s, inputs: inputs, facts: bodyFacts, outcome: outcome, moved: $moved)
                        if s.id != sliders.last?.id { ForgeRowDivider(inset: 0) }
                    }
                }
                .forgeCard(radius: ForgeRadius.card, padding: 16)
                ForgeSectionTitle(title: "An age you wish for")
                AgeWishCard(inputs: inputs, facts: bodyFacts, today: outcome.today)
                Text(verbatim: AgeSlidersText.model.words).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else if read {
                Text(verbatim: AgeSlidersText.notReady.words).font(ForgeFont.body).foregroundStyle(ForgeColor.text)
                    .fixedSize(horizontal: false, vertical: true)
                // What the first age still waits for, as the AgeLess page says it.
                ForgeAgeLessBuilding().frame(maxWidth: .infinity, alignment: .leading).forgeCard(radius: ForgeRadius.card, padding: 16)
            } else {
                ForgeStateLine(.loading(lines: 4)).forgeCard(radius: ForgeRadius.card, padding: 16)
            }
        }
        .task(id: repo.refreshSeq) {
            guard let sex = HealthspanEngine.Sex(profileValue: profile.sex) else { inputs = nil; read = true; return }
            let week = await HealthspanSnapshot.latestInputs(repo: repo, age: profile.exactAge, sex: sex)
            // Nobody's weight is guessed: without a weigh-in nothing here speaks of losing fat.
            let weight = await repo.latestWeightKg()
            guard !Task.isCancelled else { return }
            inputs = week
            bodyFacts = HealthspanSliders.Body(weightKg: weight, heightCm: profile.heightCm)
            read = true
        }
    }

    private func answer(_ o: HealthspanSliders.Outcome) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(verbatim: HealthspanSection.years(o.age)).font(ForgeFont.figure(44)).foregroundStyle(ForgeColor.text)
                    .contentTransition(.numericText())
                if !o.values.isEmpty {
                    Text(verbatim: HealthspanSection.signedYears(o.change)).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.chargeInk)
                }
            }
            .accessibilityHidden(true)
            Text(verbatim: AgeSlidersText.outcome(o).words).font(ForgeFont.body).foregroundStyle(ForgeColor.text)
                .fixedSize(horizontal: false, vertical: true)
            if !o.values.isEmpty {
                Text(verbatim: AgeSlidersText.shownLater.words).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Back to today's values") { withAnimation(.snappy) { moved = [:] } }
                    .font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.accent).frame(minHeight: 44)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
    }
}

/// One measure: its name, the value the slider stands at, what that would change, and the goal it could become.
private struct AgeSliderRow: View {
    @FollowsSettings private var followed
    let slider: HealthspanSliders.Slider
    let inputs: HealthspanSliders.Inputs
    let facts: HealthspanSliders.Body?
    let outcome: HealthspanSliders.Outcome
    @Binding var moved: [HealthspanSliders.Component: Double]

    var body: some View {
        let c = slider.component, stops = slider.stops, value = moved[c] ?? slider.value
        let place = Binding<Double>(get: { Double(stops.firstIndex(of: value) ?? 0) }, set: { x in
            let to = stops[min(stops.count - 1, max(0, Int(x.rounded())))]
            moved[c] = to == slider.value ? nil : to
        })
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: HealthspanSection.componentName(c)).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                Spacer(minLength: 8)
                Text(verbatim: HealthspanSection.value(c, value)).font(ForgeFont.rowLabel.monospacedDigit()).foregroundStyle(ForgeColor.text)
            }
            .accessibilityHidden(true)
            if stops.count > 1 {
                Slider(value: place, in: 0...Double(stops.count - 1)).tint(ForgeColor.charge)
                    .accessibilityRepresentation {
                        Slider(value: place, in: 0...Double(stops.count - 1), step: 1) { Text(verbatim: HealthspanSection.componentName(c)) }
                            .accessibilityValue(Text(verbatim: HealthspanSection.value(c, value)))
                    }
            }
            if let years = outcome.changes[c] {
                HStack(alignment: .firstTextBaseline) {
                    Text("Today: \(HealthspanSection.value(c, slider.value))")
                    Spacer(minLength: 8)
                    Text(verbatim: HealthspanSection.signedYears(years))
                }
                .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                if let lever = HealthspanSliders.lever(c, to: value, from: inputs, body: facts) {
                    if c == .leanMass, let facts, let kg = HealthspanSliders.weightKg(atLeanMass: value, from: slider.value, weightKg: facts.weightKg) {
                        Text(verbatim: AgeSlidersText.weight(kg, imperial: DietText.unitSystem == .imperial).words)
                            .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    ForgeAgeLessGoalButton(lever: lever)
                }
            }
        }
        .padding(.vertical, 10)
    }
}

/// The age the wearer wishes for in half years, and the fewest weeks of small steps that would lead there.
private struct AgeWishCard: View {
    @FollowsSettings private var followed
    let inputs: HealthspanSliders.Inputs
    let facts: HealthspanSliders.Body?
    let today: Double
    /// Place in `HealthspanSliders.wishes`; a year below today is where it starts.
    @State private var place = 1
    @State private var answer: HealthspanSliders.Answer?

    private struct Question: Equatable { let inputs: HealthspanSliders.Inputs; let facts: HealthspanSliders.Body?; let wished: Double }

    var body: some View {
        let wishes = HealthspanSliders.wishes(below: today), at = min(place, max(0, wishes.count - 1))
        let wished = wishes.isEmpty ? today : wishes[at]
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                turn("minus", name: Text("Half a year younger"), off: at >= wishes.count - 1) { place = at + 1 }
                VStack(spacing: 0) {
                    Text(verbatim: HealthspanSection.years(wished)).font(ForgeFont.figure(34)).foregroundStyle(ForgeColor.text)
                    Text("years").font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                }
                .frame(maxWidth: .infinity).accessibilityElement(children: .combine)
                turn("plus", name: Text("Half a year older"), off: at == 0) { place = at - 1 }
            }
            if let answer { said(answer, wished: wished) } else { ForgeStateLine(.loading(lines: 3)) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
        .task(id: Question(inputs: inputs, facts: facts, wished: wished)) {
            answer = nil
            // Tapping on through the years asks once, for the one it stops at.
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            let inputs = inputs, facts = facts
            let found = await Task.detached(priority: .userInitiated) { HealthspanSliders.way(to: wished, from: inputs, body: facts) }.value
            if !Task.isCancelled { answer = found }
        }
    }

    private func turn(_ symbol: String, name: Text, off: Bool, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Image(systemName: symbol).font(ForgeFont.cardTitle).foregroundStyle(off ? ForgeColor.tertiary : ForgeColor.text)
                .frame(width: 48, height: 48).background(Circle().fill(ForgeColor.fill)).contentShape(Circle())
        }
        .buttonStyle(.plain).disabled(off).accessibilityLabel(name)
    }

    @ViewBuilder private func said(_ a: HealthspanSliders.Answer, wished: Double) -> some View {
        Text(verbatim: AgeSlidersText.answer(a, wished: wished).words).font(ForgeFont.body).foregroundStyle(ForgeColor.text)
            .fixedSize(horizontal: false, vertical: true)
        switch a {
        case .way(let way), .tooFar(let way):
            ForEach(way.steps) { s in
                ForgeRowDivider(inset: 0)
                step(s)
            }
            Text(verbatim: AgeSlidersText.shownLater.words).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
        case .alreadyThere, .nothingToGain: EmptyView()
        }
    }

    private func step(_ s: HealthspanSliders.Step) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: HealthspanSection.componentName(s.component)).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                Spacer(minLength: 8)
                Text(verbatim: HealthspanSection.signedYears(s.years)).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.chargeInk)
            }
            Text(verbatim: "\(HealthspanSection.value(s.component, s.from)) → \(HealthspanSection.value(s.component, s.to))")
                .font(ForgeFont.caption.monospacedDigit()).foregroundStyle(ForgeColor.secondary)
            Text(verbatim: AgeSlidersText.step(s, weightKg: facts?.weightKg, imperial: DietText.unitSystem == .imperial).words)
                .font(ForgeFont.body).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
            Text(verbatim: AgeSlidersText.pace(s.pace).words).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            if let study = s.pace.source { ForgeSourceLine(name: study.citation, url: URL(string: study.url)) }
            if let lever = HealthspanSliders.lever(s.component, to: s.to, from: inputs, body: facts) { ForgeAgeLessGoalButton(lever: lever) }
        }
    }
}
#endif
