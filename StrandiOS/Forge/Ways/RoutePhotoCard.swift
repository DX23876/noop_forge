#if os(iOS)
import SwiftUI

/// A photograph with a sentence on it. The text decides the height, so large type makes the picture taller.
struct RoutePhotoCard: View {
    let photo: String
    let title: String
    let line: String
    /// Room for the picture above the words.
    var room: CGFloat = 120

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Spacer(minLength: room)
            Text(verbatim: title).font(ForgeFont.section).foregroundStyle(Color.white).accessibilityAddTraits(.isHeader) // theme-ok: on a photo
            Text(verbatim: line).font(ForgeFont.body).foregroundStyle(Color.white.opacity(0.88)) // theme-ok: on a photo
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            Color.black.overlay { Image(photo).resizable().scaledToFill() } // theme-ok: on a photo
                .overlay {
                    LinearGradient(stops: [.init(color: .clear, location: 0.25), .init(color: .black.opacity(0.62), location: 0.7), // theme-ok: on a photo
                                           .init(color: .black.opacity(0.8), location: 1)], startPoint: .top, endPoint: .bottom) // theme-ok: on a photo
                }
                .accessibilityHidden(true)
        }
        .clipShape(RoundedRectangle(cornerRadius: ForgeRadius.card, style: .continuous))
    }
}
#endif
