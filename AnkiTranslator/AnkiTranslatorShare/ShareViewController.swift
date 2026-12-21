import AnkiCore
import SwiftData
import SwiftUI
import UIKit

/// Entry point of the Share Extension: hosts the SwiftUI translator sheet.
final class ShareViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        // The sheet is a card over the host app: keep the system background.
        view.backgroundColor = .systemGroupedBackground
        let items = (extensionContext?.inputItems as? [NSExtensionItem]) ?? []
        // Built once here (not in a SwiftUI `init`, which may run many times).
        let environment = AppEnvironment()
        let code = environment.settings.foreignLanguageCode
        let model = ShareModel(
            translator: TranslatorViewModel(services: environment, foreignLanguage: code.isEmpty ? nil : .with(code: code)),
            isSignedIn: environment.isSignedInToAnki,
            hasAPIKey: environment.hasAPIKey
        )
        let root = ShareRootView(
            environment: environment,
            model: model,
            container: try? SharedStorage.makeModelContainer(createIfMissing: false),
            loadText: {
                let loaded = await SharedText.loadDetailed(from: items)
                model.diagnostics = SharedText.describe(items) + (loaded.map { " → " + $0.source } ?? "")
                return loaded?.text
            },
            close: { [weak self] in self?.extensionContext?.completeRequest(returningItems: nil) }
        )
        let host = UIHostingController(rootView: root)
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
    }
}
