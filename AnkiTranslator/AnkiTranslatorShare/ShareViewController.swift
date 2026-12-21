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
        let root = ShareRootView(
            environment: AppEnvironment(),
            container: try? SharedStorage.makeModelContainer(createIfMissing: false),
            loadText: { await SharedText.load(from: items) },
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
