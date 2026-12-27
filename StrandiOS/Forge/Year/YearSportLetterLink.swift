#if os(iOS)
import SwiftUI
import StrandCore

/// The way from the year letter to the training of the same year (`ForgeYearInSportPage`), at the end of the letter. Nothing
/// while no year has a page. The letter has no pages of its own to go on to, so the year opens over it.
///
/// Analysis migration required: no.
struct YearSportLetterLink: View {
    let year: Int?
    @WatchedRepository() private var repo: Repository
    @State private var door: YearSportDoor?
    @State private var open = false

    var body: some View {
        // Always there, however small: an empty view would never start the reading.
        VStack(spacing: 0) {
            if let door {
                Button { open = true } label: {
                    HStack(spacing: 12) {
                        Text(verbatim: AppPages.title(.yearInSport)).font(ForgeFont.calloutStrong).foregroundStyle(ForgeColor.onDarkPhoto)
                        Image(systemName: "chevron.right").font(ForgeFont.captionStrong).foregroundStyle(ForgeColor.onDarkPhotoSecondary)
                            .accessibilityHidden(true)
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, minHeight: 110, alignment: .bottomLeading)
                    .background { YearSportPhoto(name: door.photo) }
                    .clipShape(RoundedRectangle(cornerRadius: ForgeRadius.card, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .task {
            guard PageReady.yearInSport else { return }
            door = try? await YearSportReader.door(repo)
        }
        .sheet(isPresented: $open) {
            NavigationStack {
                ForgeYearInSportPage(year: year)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { open = false } } }
            }
        }
    }
}
#endif
