#if os(iOS)
import SwiftUI
import PhotosUI
import PDFKit
import Vision
import UniformTypeIdentifiers
import StrandDesign
import StrandTraining

// The way into a new plan (ui-brief.md §6, Entry): four picture tiles (plan with the coach, build it yourself, proven
// systems, import a plan), then the single-kind plans as rows. Proven systems and import open as pages inside the
// sheet; everything else closes the sheet first and the Training tab opens what was picked, so two sheets never stack.
//
// Analysis migration required: no.

/// What the wearer picked on the start sheet.
enum StudioStartChoice {
    case coach
    case compose
    /// The quick path (round-2 plan B.4.3): goals, time and place, then the plan.
    case quick
    case system(StudioSystem)
    /// Text of a plan to import, read on the device from a photo, a PDF or pasted.
    case importText(String)
    case strength, walk, run
}

// MARK: - Texts

enum StudioSystemText {
    static func name(_ s: StudioSystem) -> String {
        switch s.id {
        case "first-5k": return String(localized: "First 5 km")
        case "10k-12-weeks": return String(localized: "10 km in 12 weeks")
        case "half-marathon": return String(localized: "Half marathon")
        case "marathon": return String(localized: "Marathon")
        case "polarized-base": return String(localized: "Endurance 80/20")
        case "ride-stronger": return String(localized: "Ride stronger")
        case "linear-full-body": return String(localized: "Full body, three days")
        case "upper-lower-muscle": return String(localized: "Upper and lower body")
        case "strength-blocks": return String(localized: "Strength in blocks")
        case "hybrid": return String(localized: "Strong and fit")
        case "lean-and-healthy": return String(localized: "Lean and healthy")
        case "short-daily": return String(localized: "Twenty minutes a day")
        default: return s.id
        }
    }

    /// How the method works, in two plain sentences.
    static func method(_ s: StudioSystem) -> String {
        switch s.id {
        case "first-5k":
            return String(localized: "Running and walking in turns, a little more running each week, three days a week, until 5 km in one go.")
        case "10k-12-weeks":
            return String(localized: "Mostly easy running, one faster session a week and a long run that grows. Lighter weeks give your body time to catch up.")
        case "half-marathon":
            return String(localized: "Easy running as the base, faster work in the middle weeks and a long run that grows towards the distance. A lighter stretch before the race.")
        case "marathon":
            return String(localized: "Training in blocks: first more running, then pace, then the race. Five days a week with one long run.")
        case "polarized-base":
            return String(localized: "About four fifths of the time very easy, the rest really hard, little in between. Many endurance athletes train this way.")
        case "ride-stronger":
            return String(localized: "Long easy rides at the weekend and two shorter rides in the week, one of them with intervals.")
        case "linear-full-body":
            return String(localized: "Your whole body three times a week with the big lifts. A little more weight each week while the reps hold.")
        case "upper-lower-muscle":
            return String(localized: "Four days, split into upper and lower body. Heavier and lighter days take turns within the week.")
        case "strength-blocks":
            return String(localized: "Blocks of a few weeks: first more sets, then heavier ones, then your strongest weeks, then a lighter one.")
        case "hybrid":
            return String(localized: "Strength and running in one week, placed so that heavy legs never come right before a hard run.")
        case "lean-and-healthy":
            return String(localized: "Strength to keep your muscle, plenty of easy movement, nothing that wears you out.")
        case "short-daily":
            return String(localized: "Short sessions on most days: easy endurance, strength with your own weight, mobility.")
        default: return ""
        }
    }

    /// Who the system suits, as one line.
    static func suits(_ s: StudioSystem) -> String {
        switch s.id {
        case "first-5k": return String(localized: "You run little or not at all yet.")
        case "10k-12-weeks": return String(localized: "You can run easily for about 45 minutes.")
        case "half-marathon": return String(localized: "You run regularly and want a longer goal.")
        case "marathon": return String(localized: "You have run a half marathon or more.")
        case "polarized-base": return String(localized: "You want more endurance without a race.")
        case "ride-stronger": return String(localized: "You ride and want more stamina.")
        case "linear-full-body": return String(localized: "You are starting with weights or coming back.")
        case "upper-lower-muscle": return String(localized: "You train already and want more muscle.")
        case "strength-blocks": return String(localized: "You have trained with weights for a year or longer.")
        case "hybrid": return String(localized: "You want both and have five days.")
        case "lean-and-healthy": return String(localized: "You want to lose weight and feel better.")
        case "short-daily": return String(localized: "You have little time, but on most days.")
        default: return ""
        }
    }

    static func area(_ area: StudioSystem.Area) -> String {
        switch area {
        // The sport names of the kinds, so "Running" reads as the sport and not as a state.
        case .running: return StudioKind.name(.running)
        case .cycling: return StudioKind.name(.cycling)
        case .strength: return StudioKind.name(.strength)
        case .hybrid: return String(localized: "Strength and endurance")
        case .health: return String(localized: "Health")
        }
    }

    static func photo(_ s: StudioSystem) -> String {
        switch s.id {
        case "first-5k": return "trainingPlanRunFemale"
        case "10k-12-weeks": return "goalPhoto_run"
        case "half-marathon": return "trainingPlanRun"
        case "marathon": return "goalPhoto_other"
        case "polarized-base": return "goalPhoto_fitness"
        case "ride-stronger": return "goalPhoto_ride"
        case "linear-full-body": return "goalPhoto_strength"
        case "upper-lower-muscle": return "dietGoal_recomp_m"
        case "strength-blocks": return "dietGoal_gain_m"
        case "hybrid": return "dietGoal_recomp_f"
        case "lean-and-healthy": return "trainingPlanWalkFemale"
        default: return "trainingPlanWalk"
        }
    }

    static func tint(_ area: StudioSystem.Area) -> Color {
        switch area {
        case .running: return StudioKind.tint(.running)
        case .cycling: return StudioKind.tint(.cycling)
        case .strength: return StudioKind.tint(.strength)
        case .hybrid: return ForgeColor.trainingAccent
        case .health: return ForgeColor.charge
        }
    }

    /// Hours and minutes as a clock figure ("3:15"), short enough to stand as one large number.
    static func clock(_ minutes: Int) -> String {
        String(format: "%d:%02d", minutes / 60, minutes % 60)
    }

    static func hours(_ minutes: Int) -> String { "\(clock(minutes)) h" }
}

// MARK: - A picture tile

/// A photo with a soft fall to dark at its foot and a title on it: the shape of every large choice in the Studio.
struct StudioPictureTile: View {
    let photo: String
    let title: String
    var subtitle: String? = nil
    var symbol: String? = nil
    var ratio: CGFloat = 4 / 3

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: ForgeRadius.card, style: .continuous)
        ZStack(alignment: .bottomLeading) {
            GoalHeroImage(name: photo)
            LinearGradient(stops: [.init(color: .black.opacity(0), location: 0.3),
                                   .init(color: .black.opacity(0.78), location: 0.9)],
                           startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 4) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(.subheadline, weight: .semibold))
                        .accessibilityHidden(true)
                }
                Text(title)
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(.caption))
                        .opacity(0.85)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .foregroundStyle(.white)
            .padding(12)
        }
        // Wider at the accessibility sizes, where the tile has a row to itself.
        .aspectRatio(typeSize.isAccessibilitySize ? max(ratio, 16 / 9) : ratio, contentMode: .fit)
        .frame(maxWidth: .infinity)
        .clipShape(shape)
        .contentShape(shape)
    }
}

// MARK: - Start sheet

struct StudioStartSheet: View {
    /// The coach can be asked; without one, its two ways say so and stay closed.
    let hasCoach: Bool
    let offerWalk: Bool
    let offerRun: Bool
    let pick: (StudioStartChoice) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    /// Two picture tiles a row; one at the accessibility text sizes, where two would cut their titles off.
    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 12), count: typeSize.isAccessibilitySize ? 1 : 2)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(String(localized: "New plan"))
                            .font(.system(.largeTitle, design: .rounded, weight: .bold))
                            .foregroundStyle(ForgeColor.text)
                            .accessibilityAddTraits(.isHeader)
                        Text(String(localized: "One plan for all your training, fitted to your goals and your week."))
                            .font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    // The fastest way in leads, as the one big picture with the Training orange to press.
                    Button { pick(.quick) } label: {
                        ZStack(alignment: .bottomLeading) {
                            GoalHeroImage(name: "goalPhoto_other")
                            LinearGradient(colors: [.black.opacity(0), .black.opacity(0.75)],
                                           startPoint: .top, endPoint: .bottom)
                            HStack(alignment: .bottom, spacing: 12) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(String(localized: "Quick start"))
                                        .font(.system(.title, design: .rounded, weight: .bold))
                                    Text(String(localized: "Your goals, your time, done. Everything stays adjustable."))
                                        .font(.system(.subheadline, weight: .medium))
                                        .foregroundStyle(ForgeColor.onDarkPhotoSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .foregroundStyle(ForgeColor.onDarkPhoto)
                                Spacer(minLength: 8)
                                Image(systemName: "bolt.fill")
                                    .font(.system(.title3, weight: .bold))
                                    .foregroundStyle(ForgeColor.onTrainingAccent)
                                    .frame(width: 52, height: 52)
                                    .background(Circle().fill(ForgeColor.trainingAccent))
                                    .accessibilityHidden(true)
                            }
                            .padding(20)
                        }
                        .frame(maxWidth: .infinity, minHeight: 240)
                        .clipShape(RoundedRectangle(cornerRadius: ForgeRadius.card, style: .continuous))
                        .contentShape(RoundedRectangle(cornerRadius: ForgeRadius.card, style: .continuous))
                    }
                    .buttonStyle(StudioPressStyle())
                    .accessibilityElement(children: .combine)
                    LazyVGrid(columns: columns, spacing: 12) {
                        Button { pick(.coach) } label: {
                            StudioPictureTile(photo: "goalPhoto_fitness", title: String(localized: "Plan with the coach"),
                                              subtitle: hasCoach ? nil : String(localized: "Needs the coach"),
                                              symbol: "sparkles")
                        }
                        .buttonStyle(StudioPressStyle())
                        .disabled(!hasCoach)
                        .opacity(hasCoach ? 1 : 0.5)
                        Button { pick(.compose) } label: {
                            StudioPictureTile(photo: "scene_wishes", title: String(localized: "Build it yourself"),
                                              symbol: "square.stack.3d.up.fill")
                        }
                        .buttonStyle(StudioPressStyle())
                        NavigationLink {
                            StudioSystemsList(pick: pick)
                        } label: {
                            StudioPictureTile(photo: "goalPhoto_strength", title: StudioWarmText.systemsTitle,
                                              symbol: "checkmark.seal.fill")
                        }
                        .buttonStyle(StudioPressStyle())
                        NavigationLink {
                            StudioImportView(pick: pick)
                        } label: {
                            StudioPictureTile(photo: "goalPhoto_habits", title: String(localized: "Import a plan"),
                                              subtitle: hasCoach ? nil : String(localized: "Needs the coach"),
                                              symbol: "doc.viewfinder")
                        }
                        .buttonStyle(StudioPressStyle())
                        .disabled(!hasCoach)
                        .opacity(hasCoach ? 1 : 0.5)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text(String(localized: "Just one kind"))
                            .font(ForgeFont.section).foregroundStyle(ForgeColor.text)
                            .accessibilityAddTraits(.isHeader)
                        ForgeGroup {
                            row(.strength, symbol: "dumbbell.fill", tint: StudioKind.tint(.strength),
                                title: TrainingFlagshipText.strengthPlan, subtitle: TrainingFlagshipText.strengthPlanPitch)
                            if offerWalk {
                                ForgeRowDivider(inset: 72)
                                row(.walk, symbol: "figure.walk", tint: StudioKind.tint(.walking),
                                    title: TrainingFlagshipText.planName(.walk), subtitle: TrainingFlagshipText.walkPlanPitch)
                            }
                            if offerRun {
                                ForgeRowDivider(inset: 72)
                                row(.run, symbol: "figure.run", tint: StudioKind.tint(.running),
                                    title: TrainingFlagshipText.planName(.run), subtitle: TrainingFlagshipText.runPlanPitch)
                            }
                        }
                    }
                }
                .padding(16)
            }
            .background(ForgeBackground(tab: .training))
            .navigationBarTitleDisplayMode(.inline)
        }
        .tint(ForgeColor.trainingAccent)
    }

    private func row(_ choice: StudioStartChoice, symbol: String, tint: Color, title: String, subtitle: String) -> some View {
        Button { pick(choice) } label: {
            HStack(spacing: 16) {
                // Each kind in its own colour, as its sessions wear it on the plan.
                StudioDeepSymbol(symbol: symbol, tint: tint, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(.body, weight: .semibold)).foregroundStyle(ForgeColor.text)
                    Text(subtitle).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.system(.footnote, weight: .semibold))
                    .foregroundStyle(ForgeColor.tertiary).accessibilityHidden(true)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Proven systems

struct StudioSystemsList: View {
    let pick: (StudioStartChoice) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text(String(localized: "Methods with a long record. Each one is fitted to your week, your data and your limits, like any plan."))
                    .font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                ForEach(StudioSystem.Area.allCases, id: \.self) { area in
                    let systems = StudioSystems.all.filter { $0.area == area }
                    if !systems.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(StudioSystemText.area(area))
                                .font(ForgeFont.section).foregroundStyle(ForgeColor.text)
                                .accessibilityAddTraits(.isHeader)
                            ForEach(systems) { system in
                                NavigationLink { StudioSystemDetail(system: system, pick: pick) } label: {
                                    systemRow(system)
                                }
                                .buttonStyle(StudioPressStyle())
                            }
                        }
                    }
                }
            }
            .padding(16)
        }
        .background(ForgeColor.canvas.ignoresSafeArea())
        .navigationTitle(StudioWarmText.systemsTitle)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func systemRow(_ system: StudioSystem) -> some View {
        // Photo beside the text; above it at the accessibility sizes, where the text needs the whole width.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 12))
        return HStack(spacing: 4) {
            layout {
                GoalHeroImage(name: StudioSystemText.photo(system))
                    .frame(width: typeSize.isAccessibilitySize ? nil : 72, height: typeSize.isAccessibilitySize ? 120 : 72)
                    .frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : nil)
                    .clipShape(RoundedRectangle(cornerRadius: ForgeRadius.inner, style: .continuous))
                VStack(alignment: .leading, spacing: 4) {
                    Text(StudioSystemText.name(system))
                        .font(.system(.body, design: .rounded, weight: .semibold))
                        .foregroundStyle(ForgeColor.text)
                    Text(StudioSystemText.suits(system))
                        .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                        .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                        .fixedSize(horizontal: false, vertical: true)
                    // The figures in the text colour: the kind's colours are too light on the card for small type.
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Circle().fill(StudioSystemText.tint(system.area)).frame(width: 8, height: 8)
                            .accessibilityHidden(true)
                        Text(summary(system))
                            .font(.system(.caption, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(ForgeColor.text)
                    }
                }
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right").font(.system(.footnote, weight: .semibold))
                .foregroundStyle(ForgeColor.tertiary).accessibilityHidden(true)
        }
        .padding(12)
        .background(ForgeCardSurface(radius: ForgeRadius.card))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func summary(_ system: StudioSystem) -> String {
        String(localized: "\(system.weeks) weeks · \(system.sessionsPerWeek) days · \(StudioSystemText.hours(system.weeklyMinutes))")
    }
}

struct StudioSystemDetail: View {
    let system: StudioSystem
    let pick: (StudioStartChoice) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    var weekStart: TrainingWeekStart = .stored()

    private var order: [TrainingWeekday] {
        weekStart == .sunday ? [.sunday, .monday, .tuesday, .wednesday, .thursday, .friday, .saturday]
                             : TrainingWeekday.allCases
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                StudioPictureTile(photo: StudioSystemText.photo(system), title: StudioSystemText.name(system),
                                  subtitle: StudioSystemText.area(system.area), ratio: 16 / 10)
                figuresLayout {
                    figure("\(system.weeks)", String(localized: "weeks"))
                    figure("\(system.sessionsPerWeek)", String(localized: "days a week"))
                    figure(StudioSystemText.clock(system.weeklyMinutes), String(localized: "hours a week"))
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text(String(localized: "How it works")).font(ForgeFont.section).foregroundStyle(ForgeColor.text)
                        .accessibilityAddTraits(.isHeader)
                    Text(StudioSystemText.method(system)).font(ForgeFont.body).foregroundStyle(ForgeColor.text)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(StudioSystemText.suits(system)).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text(String(localized: "A usual week")).font(ForgeFont.section).foregroundStyle(ForgeColor.text)
                        .accessibilityAddTraits(.isHeader)
                    weekStrip
                    Text(String(localized: "You change the days and minutes on the next step."))
                        .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                }
            }
            .padding(16)
        }
        .safeAreaInset(edge: .bottom) {
            Button { pick(.system(system)) } label: {
                Text(String(localized: "Fit it to my week"))
                    .font(.system(.body, weight: .semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(ForgeColor.trainingAccent)
            .modifier(StudioProminentText())
            .padding(16)
            .background(.bar)
        }
        .background(ForgeColor.canvas.ignoresSafeArea())
        // The picture carries the name; the bar keeps only the way back.
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Three figures in a row; under each other at the accessibility sizes, where their labels would break.
    private var figuresLayout: AnyLayout {
        typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 0))
    }

    private func figure(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value)
                .font(.system(.title2, design: .rounded, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(ForgeColor.text)
            Text(label).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    /// The week as seven columns, each as tall as its minutes, in the system's colour: the rhythm at a glance.
    private var weekStrip: some View {
        let most = max(system.days.map(\.minutes).max() ?? 1, 1)
        let tint = StudioSystemText.tint(system.area)
        return HStack(alignment: .bottom, spacing: 8) {
            ForEach(order, id: \.self) { day in
                let minutes = system.days.first { $0.weekday == day }?.minutes ?? 0
                VStack(spacing: 4) {
                    Text(minutes > 0 ? "\(minutes)" : "")
                        .font(.system(.caption2, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(ForgeColor.secondary)
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(minutes > 0 ? tint : ForgeColor.fill)
                        .frame(height: minutes > 0 ? max(8, 72 * CGFloat(minutes) / CGFloat(most)) : 4)
                    Text(StudioWeekdayText.short(day))
                        .font(.system(.caption2))
                        .foregroundStyle(ForgeColor.secondary)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(minutes > 0 ? "\(StudioWeekdayText.short(day)), \(String(localized: "\(minutes) min"))"
                                                : "\(StudioWeekdayText.short(day)), \(String(localized: "Rest day"))")
            }
        }
        .frame(height: 112, alignment: .bottom)
        .padding(16)
        .background(ForgeCardSurface(radius: ForgeRadius.card))
    }
}

// MARK: - Import

/// Import a plan: a photo, a PDF or pasted text. The text is read on the device (Vision for photos, PDFKit for PDFs);
/// only that text goes to the coach, which turns it into a draft the engine checks.
struct StudioImportView: View {
    let pick: (StudioStartChoice) -> Void

    @State private var text = ""
    @State private var photo: PhotosPickerItem?
    @State private var choosingFile = false
    @State private var reading = false
    @State private var problem: String?
    @FocusState private var editing: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text(String(localized: "A plan from a coach, a book or another app. The coach reads it and builds it in the Studio as a draft; you see it before anything changes."))
                    .font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 12) {
                    PhotosPicker(selection: $photo, matching: .images) {
                        source(symbol: "photo.on.rectangle", title: String(localized: "Photo"))
                    }
                    .buttonStyle(StudioPressStyle())
                    Button { choosingFile = true } label: {
                        source(symbol: "doc.richtext", title: String(localized: "PDF"))
                    }
                    .buttonStyle(StudioPressStyle())
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(String(localized: "The plan as text")).font(ForgeFont.section).foregroundStyle(ForgeColor.text)
                        Spacer()
                        if reading { ProgressView() }
                    }
                    TextEditor(text: $text)
                        .focused($editing)
                        .font(ForgeFont.body)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 200)
                        .padding(8)
                        .background(ForgeCardSurface(radius: ForgeRadius.card))
                        .overlay(alignment: .topLeading) {
                            if text.isEmpty {
                                Text(String(localized: "Paste it here, or pick a photo or PDF above."))
                                    .font(ForgeFont.body).foregroundStyle(ForgeColor.tertiary)
                                    .padding(16).allowsHitTesting(false)
                            }
                        }
                    if let problem {
                        Text(problem).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    }
                    Text(String(localized: "Photos and PDFs are read on your iPhone. Only the text goes to your coach."))
                        .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                }
            }
            .padding(16)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            Button { pick(.importText(text)) } label: {
                Text(String(localized: "Give it to the coach"))
                    .font(.system(.body, weight: .semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(ForgeColor.trainingAccent)
            .modifier(StudioProminentText())
            .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).count < 20 || reading)
            .padding(16)
            .background(.bar)
        }
        .background(ForgeColor.canvas.ignoresSafeArea())
        .navigationTitle(String(localized: "Import a plan"))
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: photo) { _, item in
            guard let item else { return }
            Task { await readPhoto(item) }
        }
        .fileImporter(isPresented: $choosingFile, allowedContentTypes: [.pdf]) { result in
            if case .success(let url) = result { readPDF(url) }
        }
    }

    private func source(symbol: String, title: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: symbol).font(.system(.title3)).foregroundStyle(ForgeColor.trainingAccent)
            Text(title).font(.system(.subheadline, weight: .semibold)).foregroundStyle(ForgeColor.text)
        }
        .frame(maxWidth: .infinity, minHeight: 88)
        .background(ForgeCardSurface(radius: ForgeRadius.card))
        .contentShape(Rectangle())
    }

    private func append(_ read: String) {
        let trimmed = read.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            problem = String(localized: "No text found in it.")
            return
        }
        problem = nil
        text = text.isEmpty ? trimmed : text + "\n\n" + trimmed
    }

    private func readPhoto(_ item: PhotosPickerItem) async {
        reading = true
        defer { reading = false; photo = nil }
        guard let data = try? await item.loadTransferable(type: Data.self),
              let image = UIImage(data: data)?.cgImage else {
            problem = String(localized: "That photo could not be opened.")
            return
        }
        let read = await Task.detached(priority: .userInitiated) { () -> String in
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            try? VNImageRequestHandler(cgImage: image).perform([request])
            return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
        }.value
        append(read)
    }

    private func readPDF(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let document = PDFDocument(url: url) else {
            problem = String(localized: "That PDF could not be opened.")
            return
        }
        append(document.string ?? "")
    }
}
#endif
