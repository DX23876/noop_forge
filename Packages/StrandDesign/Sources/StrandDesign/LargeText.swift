import SwiftUI

// The app's one answer to large text: one column instead of two, the value under its label instead of beside it, no
// fixed widths and no cut lines. Every page asks `isLargeText`; the Android twin is `ForgeLargeText.kt`.
//
// Analysis migration required: no.

public extension DynamicTypeSize {
    /// From the largest ordinary size on. The tabs stop growing there, so a page that waited for the accessibility sizes
    /// alone would never change its layout.
    var isLargeText: Bool { self >= .xxxLarge }
}

/// A row that puts its parts under each other, from the leading edge, once the text is large. A gap between them is a
/// `LargeTextSpacer`, never a plain `Spacer`, which would push them apart downwards.
public struct LargeTextRow<Content: View>: View {
    private let alignment: VerticalAlignment
    private let spacing: CGFloat
    private let stackedSpacing: CGFloat
    private let content: Content
    @Environment(\.dynamicTypeSize) private var typeSize

    public init(alignment: VerticalAlignment = .center, spacing: CGFloat = NoopMetrics.space2, stackedSpacing: CGFloat = NoopMetrics.space2,
                @ViewBuilder content: () -> Content) {
        self.alignment = alignment
        self.spacing = spacing
        self.stackedSpacing = stackedSpacing
        self.content = content()
    }

    public var body: some View {
        if typeSize.isLargeText {
            VStack(alignment: .leading, spacing: stackedSpacing) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(alignment: alignment, spacing: spacing) { content }
        }
    }
}

/// The gap of a `LargeTextRow`: gone once the parts stand under each other.
public struct LargeTextSpacer: View {
    private let minLength: CGFloat?
    @Environment(\.dynamicTypeSize) private var typeSize

    public init(minLength: CGFloat? = nil) { self.minLength = minLength }

    public var body: some View {
        if !typeSize.isLargeText { Spacer(minLength: minLength) }
    }
}
