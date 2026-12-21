import AnkiCore
import Foundation

extension AppEnvironment {
    /// Debug builds with `-FakeServices` swap in offline fakes for UI walkthroughs.
    static var usesFakeServices: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-FakeServices")
        #else
        false
        #endif
    }

    static func makeDefault() -> AppEnvironment {
        #if DEBUG
        if usesFakeServices {
            return DebugFakes.makeEnvironment()
        }
        #endif
        SharedStorage.migrateLegacyData()
        return AppEnvironment()
    }
}
