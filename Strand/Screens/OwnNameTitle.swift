import SwiftUI

extension View {
    /// The title of a page named by its content: a plan, a routine, an exercise. Such a name can be long, and a large
    /// title cuts it after one line, so it stands small in the bar.
    func ownNameTitle(_ name: String) -> some View {
        #if os(iOS)
        navigationTitle(Text(verbatim: name)).navigationBarTitleDisplayMode(.inline)
        #else
        navigationTitle(Text(verbatim: name))
        #endif
    }
}
