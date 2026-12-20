import SwiftUI

// MARK: - Optional EnvironmentObject compatibility for iOS 16
//
// iOS 17's `@Environment(Model.self) var x: Model?` returns `nil` when absent.
// iOS 16's `@EnvironmentObject` does not allow Optional types, so we provide
// dedicated EnvironmentKeys for the two models read optionally across views.

private struct OptionalAppModelKey: EnvironmentKey {
    static let defaultValue: AppModel? = nil
}

private struct OptionalBottomDocksKey: EnvironmentKey {
    static let defaultValue: BottomDocks? = nil
}

extension EnvironmentValues {
    var optionalAppModel: AppModel? {
        get { self[OptionalAppModelKey.self] }
        set { self[OptionalAppModelKey.self] = newValue }
    }

    var optionalBottomDocks: BottomDocks? {
        get { self[OptionalBottomDocksKey.self] }
        set { self[OptionalBottomDocksKey.self] = newValue }
    }
}
