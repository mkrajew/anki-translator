import AnkiCore
import SwiftData
import SwiftUI

@main
struct AnkiTranslatorApp: App {
    @State private var environment: AppEnvironment
    private let container: ModelContainer

    init() {
        // First, not as the property's default value (that one is created later, when first read): it moves old
        // data and picks the base language of a new installation, both only before the database exists.
        _environment = State(initialValue: AppEnvironment.makeDefault())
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
