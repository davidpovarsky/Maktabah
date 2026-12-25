import SwiftUI
import UIKit
func stamp(_ s: String) { print(String(format: "OPENING %.3f %@", Date().timeIntervalSince1970, s)); fflush(stdout) }
func ms(_ key: String) -> Double { Double(UserDefaults.standard.integer(forKey: key)) / 1000 }
enum MaayanotName { case appName; var text: String { "מעיינות" } }
extension LocalizedStringResource { enum Library { static var preparingLibrary: LocalizedStringResource { "מכין את הספרייה…" } } }
class AppDelegate: UIResponder, UIApplicationDelegate {}
@MainActor @Observable final class Boot { var isChecking = true; var isReady = false }
struct BootView: View {
    @State private var boot = Boot()
    var body: some View {
        Group {
            if boot.isReady { NavigationStack { List(0..<30) { Text("ספר \($0)") }.navigationTitle("ספרייה") } }
            else { ZStack { Color(red: 0.93, green: 0.85, blue: 0.72).ignoresSafeArea(); ProgressView { Text("מכין את הספרייה") } } }
        }
        .task { stamp("bootstrap"); try? await Task.sleep(for: .seconds(ms("async"))); boot.isReady = true; stamp("ready") }
        .onChange(of: boot.isChecking && !boot.isReady, initial: true) { _, c in MaayanotOpening.shared.libraryChecking(c) }
    }
}
@main struct Harness: App {
    @Environment(\.scenePhase) private var scenePhase
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @State private var awaitingForeground = true
    init() {
        MaayanotOpening.shared.install()
        if UserDefaults.standard.bool(forKey: "direct") { MaayanotOpening.shared.sceneConnects(openingDirectly: true) }
        for (n, s) in [(UIScene.willConnectNotification, "willConnect"), (UIScene.willEnterForegroundNotification, "willForeground"), (UIScene.didActivateNotification, "didActivate")] {
            NotificationCenter.default.addObserver(forName: n, object: nil, queue: nil) { _ in stamp(s) }
        }
        for size in [CGSize(width: 393, height: 852), CGSize(width: 1210, height: 834), CGSize(width: 320, height: 1024)] {
            let view = MaayanotOpeningView(frame: CGRect(origin: .zero, size: size)); view.layoutIfNeeded()
            let p = view.layer.sublayers!.first { $0.sublayers?.count == 4 && $0.bounds.width == 512 }!.sublayers!
            stamp("inside \(p.allSatisfy { view.bounds.contains(view.layer.convert($0.bounds, from: $0)) }) lean \(p.last!.sublayers!.first!.transform.m12 < 0)")
        }
        stamp("wanted \(MaayanotOpening.isWanted(arguments: ["a"])) \(MaayanotOpening.isWanted(arguments: ["a", "-b"]))")
    }
    var body: some Scene {
        WindowGroup {
            if awaitingForeground { ProgressView() } else { BootView().onOpenURL { stamp("url \($0)") } }
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            guard phase == .active, awaitingForeground else { return }
            awaitingForeground = false
            stamp("block starts"); Thread.sleep(forTimeInterval: ms("block")); stamp("block ends")
        }
    }
}
