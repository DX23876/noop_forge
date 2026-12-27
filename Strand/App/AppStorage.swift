import StrandDesign

/// `@AppStorage` in this app is `StoredSetting`: same keys, same stored values, but a view is updated only when its own
/// setting changed. SwiftUI's own type updates every view that has a dot in its key on every save (see `StoredSetting`).
typealias AppStorage = StoredSetting
