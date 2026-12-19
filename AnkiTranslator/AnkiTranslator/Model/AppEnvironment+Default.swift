import AnkiCore
import Foundation

extension AppEnvironment {
    /// Production wiring; `-FakeServices` (Debug builds) swaps in offline fakes for UI walkthroughs.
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
        return AppEnvironment()
    }
}
