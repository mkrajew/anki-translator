import AnkiCore
import SwiftData
import SwiftUI

@main
struct AnkiTranslatorApp: App {
    @State private var environment = AppEnvironment.makeDefault()
    private let container: ModelContainer

    init() {
        do {
            container = try SharedStorage.makeModelContainer(inMemory: AppEnvironment.usesFakeServices)
            #if DEBUG
            if AppEnvironment.usesFakeServices { DebugFakes.seed(container.mainContext) }
            #endif
        } catch {
            fatalError("Nie można otworzyć bazy danych: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(environment)
        }
        .modelContainer(container)
    }
}
