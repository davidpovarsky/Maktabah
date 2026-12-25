#if os(iOS)
import SwiftUI
import UIKit

/// One native containment/layout owner shared by the compact extension hosts.
@MainActor
enum MaayanotExtensionViewHost {
    static func install<Content: View>(_ root: Content, in controller: UIViewController) {
        // The app gives its windows this colour itself; without it a share window falls back to the system's blue.
        let host = UIHostingController(rootView: root.themeAccentAndTint())
        controller.addChild(host)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        controller.view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: controller.view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: controller.view.trailingAnchor),
            host.view.topAnchor.constraint(equalTo: controller.view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: controller.view.bottomAnchor)
        ])
        host.didMove(toParent: controller)
        controller.preferredContentSize = CGSize(width: 520, height: 620)
    }
}
#endif
