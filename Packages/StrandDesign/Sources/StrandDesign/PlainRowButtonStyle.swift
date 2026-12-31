import SwiftUI

/// `.plain` for a label with empty space in it. The plain style takes a tap only on what is drawn, so a row with its text on the left
/// and its arrow on the right did nothing when touched in the middle.
public struct PlainRowButtonStyle: ButtonStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View { Row(configuration: configuration) }

    private struct Row: View {
        let configuration: ButtonStyle.Configuration
        @Environment(\.isEnabled) private var isEnabled
        var body: some View {
            configuration.label.contentShape(Rectangle()).opacity(!isEnabled ? 0.5 : configuration.isPressed ? 0.6 : 1)
        }
    }
}

public extension ButtonStyle where Self == PlainRowButtonStyle {
    static var plainRow: PlainRowButtonStyle { PlainRowButtonStyle() }
}
