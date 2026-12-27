#if os(iOS)
import CoreGraphics

/// How strong a line is, by how often the way was used: once, twice, four times, eight times and more. Width and depth together,
/// so that it does not hang on the colour alone.
enum WaysLevel {
    static func opacity(_ level: Int) -> Double { min(1, 0.5 + 0.17 * Double(level)) }
    static func width(_ level: Int) -> CGFloat { min(5, 2 + 0.75 * CGFloat(level)) }
}
#endif
