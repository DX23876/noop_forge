#if os(iOS)
import SwiftUI
import StrandCore

/// The way to the year in sport, on top of Training, History: a picture around the turn of the year, a row the rest of the
/// time and nothing before there is a page (`YearInSport.entry`).
///
/// Analysis migration required: no.
struct YearInSportRow: View {
    @WatchedRepository(.data(.workouts), .data(.strength)) private var repo: Repository
    /// Kept while the app runs, so the list under it does not move each time Training opens.
    private static var last: YearSportDoor?
    @State private var door = Self.last

    var body: some View {
        // Always there, however small: an empty view would never start the reading.
        VStack(spacing: 0) {
            if PageReady.yearInSport, let door {
                NavigationLink(value: ForgeRoute.yearInSport) { if door.isPicture { picture(door) } else { row(door) } }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .padding(.vertical, 4)
            }
        }
        .task(id: repo.reloadKey(.workouts, .strength)) {
            // Not readable now: the way that was there stays.
            guard PageReady.yearInSport, let read = try? await YearSportReader.door(repo) else { return }
            Self.last = read
            door = read
        }
    }

    private func picture(_ door: YearSportDoor) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: door.title).font(ForgeFont.roundedText(.title2, .bold)).foregroundStyle(ForgeColor.onDarkPhoto)
            HStack(spacing: 6) {
                Text(verbatim: door.detail)
                Image(systemName: "chevron.right").font(ForgeFont.microStrong).accessibilityHidden(true)
            }
            .font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.onDarkPhotoSecondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(20)
        .frame(maxWidth: .infinity, minHeight: 170, alignment: .bottomLeading)
        .background { YearSportPhoto(name: door.photo) }
        .clipShape(RoundedRectangle(cornerRadius: ForgeRadius.card, style: .continuous))
        .contentShape(Rectangle())
    }

    private func row(_ door: YearSportDoor) -> some View {
        ForgeGroup {
            HStack(spacing: 12) {
                Image(door.photo).resizable().scaledToFill().frame(width: 60, height: 44, alignment: .trailing)
                    .clipShape(RoundedRectangle(cornerRadius: ForgeRadius.s, style: .continuous)).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: door.title).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                    Text(verbatim: door.detail).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(ForgeFont.captionStrong).foregroundStyle(ForgeColor.tertiary).accessibilityHidden(true)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .contentShape(Rectangle())
        }
    }
}
#endif
