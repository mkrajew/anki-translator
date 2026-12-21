import SwiftData
import SwiftUI

@main
struct AnkiTranslatorApp: App {
    @State private var environment = AppEnvironment.makeDefault()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(environment)
        }
        .modelContainer(for: [ProfileRecord.self, HistoryRecord.self], inMemory: AppEnvironment.usesFakeServices)
    }
}
