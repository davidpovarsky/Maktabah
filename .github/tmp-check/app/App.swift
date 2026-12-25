import SwiftUI
import UIKit
@main final class Sheet: UIResponder, UIApplicationDelegate {
    var windows: [UIWindow] = []
    static let arts: [String: AppOpeningArt] = ["asufot": .asufot, "pinkha": .pinkha, "notebook": .notebook, "navon": .navon, "miniApps": .miniApps, "pureline": .pureline, "oneBusAway": .oneBusAway, "niv": .niv, "cherri": .cherri, "signedIn": .signedIn]
    static var live: String? { UserDefaults.standard.string(forKey: "live") }
    func application(_ a: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        if let live = Self.live { UserDefaults.standard.removeObject(forKey: "appOpening.shown"); AppOpening.shared.install(Self.arts[live]!) }
        print("WANT", AppOpening.isWanted(arguments: ["a"], environment: [:]), AppOpening.isWanted(arguments: ["a", "b"], environment: [:])); fflush(stdout)
        return true
    }
    func application(_ a: UIApplication, configurationForConnecting s: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let c = AppOpening.shared.connect(s, options); c.delegateClass = Scene.self; return c
    }
}
final class Scene: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        let w = UIWindow(windowScene: scene as! UIWindowScene); window = w
        let c = UIViewController(); c.view.backgroundColor = .darkGray; w.rootViewController = c; w.makeKeyAndVisible()
        if Sheet.live != nil { c.view.backgroundColor = .systemGroupedBackground
            if Sheet.live == "signedIn" { DispatchQueue.main.asyncAfter(deadline: .now() + 2) { AppOpening.shared.play() } }
            return }
        if UserDefaults.standard.bool(forKey: "reduced") {
            c.view.backgroundColor = .darkGray; let W = w.bounds.width / 3
            for (k, n) in ["asufot", "pinkha", "notebook", "navon", "miniApps", "pureline", "oneBusAway", "niv", "cherri"].enumerated() {
                let v = AppOpeningView(Sheet.arts[n]!); v.frame = CGRect(x: CGFloat(k % 3) * W + 1, y: 60 + CGFloat(k / 3) * (W * 1.5 + 3), width: W - 2, height: W * 1.5); v.clipsToBounds = true
                c.view.addSubview(v); v.layoutIfNeeded(); v.play(at: CACurrentMediaTime() + 0.5, still: true) }
            return }
        let page = UserDefaults.standard.integer(forKey: "page")
        let names = [["asufot", "pinkha", "notebook", "navon"], ["miniApps", "pureline", "oneBusAway", "niv"], ["cherri", "signedIn"]][page]
        let cols = 9, W = w.bounds.width / CGFloat(cols)
        for (r, n) in names.enumerated() { let art = Sheet.arts[n]!; for k in 0..<cols {
            let v = AppOpeningView(art); v.frame = CGRect(x: CGFloat(k) * W + 1, y: 40 + CGFloat(r) * (W * 1.33 + 3), width: W - 2, height: W * 1.33); v.clipsToBounds = true
            c.view.addSubview(v); v.layoutIfNeeded(); v.freeze(at: art.seconds * Double(k + 1) / Double(cols) * (k == cols - 1 ? 1 : 0.97)) } }
        print("SHEET", page); fflush(stdout)
    }
}
