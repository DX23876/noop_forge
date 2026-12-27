#if os(iOS)
import SwiftUI

/// The shared picture itself: the lines on a plain ground, and what they are.
struct WayPictureView: View {
    let picture: WayPicture
    let showsFigure: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Canvas { context, size in
                guard let fit = WayFit(bounds: picture.bounds, size: size, margin: 12) else { return }
                for line in picture.lines where line.points.count > 1 {
                    var path = Path()
                    path.addLines(line.points.map(fit.point))
                    context.stroke(path, with: .color(ForgeColor.trainingAccent.opacity(WaysLevel.opacity(line.level))),
                                   style: StrokeStyle(lineWidth: WaysLevel.width(line.level), lineCap: .round, lineJoin: .round))
                }
            }
            HStack(alignment: .lastTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    if showsFigure { Text.forgeFigure(picture.figure, 28).foregroundStyle(ForgeColor.text) }
                    if let title = picture.title { Text(verbatim: title).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary) }
                    if let credit = picture.credit { Text(verbatim: credit).font(ForgeFont.micro).foregroundStyle(ForgeColor.secondary) }
                }
                Spacer(minLength: 8)
                Text(verbatim: "Forge").font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.secondary)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ForgeColor.canvas)
        .dynamicTypeSize(.large)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("The picture you are about to share"))
    }
}
#endif
