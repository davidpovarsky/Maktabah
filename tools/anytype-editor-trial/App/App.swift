// TRIAL ONLY: opens one Hebrew note in the packaged original Anytype editor, without Maayanot around it.
import AnytypeOriginalEditor
import CryptoKit
import UIKit

private let group = "group.com.davidpovarsky.chavrusatext"
private let docs = URL.documentsDirectory
private let bootUptime = ProcessInfo.processInfo.systemUptime

func trialLog(_ s: String) {
    var info = task_vm_info_data_t()
    var n = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
    _ = withUnsafeMutablePointer(to: &info) { p in
        p.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &n) }
    }
    let line = String(format: "TRIAL pid=%d t=%.2f mem=%dMB %@\n", getpid(), ProcessInfo.processInfo.systemUptime - bootUptime,
                      Int(info.phys_footprint / 1_048_576), s)
    let url = docs.appending(path: "trial.log")
    if let h = try? FileHandle(forWritingTo: url) { h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close() }
    else { try? Data(line.utf8).write(to: url) }
}

@main final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ a: UIApplication, configurationForConnecting s: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let c = UISceneConfiguration(name: nil, sessionRole: s.role); c.delegateClass = Scene.self; return c
    }
}

final class Scene: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    func scene(_ scene: UIScene, willConnectTo s: UISceneSession, options: UIScene.ConnectionOptions) {
        let w = UIWindow(windowScene: scene as! UIWindowScene)
        w.rootViewController = UINavigationController(rootViewController: Home()); w.makeKeyAndVisible(); window = w
        trialLog("window shown")
    }
}

final class Home: UIViewController {
    private let status = UILabel()
    private var session: AnytypeOriginalEditorLocalAnnotationSession?
    private var lifetime: AnytypeOriginalEditorLocalAnnotationSourceLifetime?
    private var revision: Int64 { get { Int64(UserDefaults.standard.integer(forKey: "rev")) } set { UserDefaults.standard.set(Int(newValue), forKey: "rev") } }
    private let uuid = UUID(uuidString: "0B0B0B0B-1223-4AAA-8AAA-20261223AAAA")!
    private var saved: URL { docs.appending(path: "note.snapshot") }

    override func viewDidLoad() {
        super.viewDidLoad(); view.backgroundColor = .systemBackground
        status.text = "idle"; status.numberOfLines = 0; status.accessibilityIdentifier = "status"
        let open = UIButton(configuration: .filled(), primaryAction: UIAction(title: "TrialOpen") { [weak self] _ in Task { await self?.open() } })
        let stack = UIStackView(arrangedSubviews: [open, status]); stack.axis = .vertical; stack.spacing = 20
        stack.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(stack)
        NSLayoutConstraint.activate([stack.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            stack.leadingAnchor.constraint(equalTo: view.layoutMarginsGuide.leadingAnchor), stack.trailingAnchor.constraint(equalTo: view.layoutMarginsGuide.trailingAnchor)])
    }
    private func hex(_ d: Data) -> String { SHA256.hash(data: d).map { String(format: "%02x", $0) }.joined() }

    private func open() async {
        do {
            status.text = "opening"; let t = ContinuousClock.now
            let body: AnytypeOriginalEditorLocalAnnotationBody, sha: String?
            if let d = try? Data(contentsOf: saved) {
                body = .nativeSnapshot(try AnytypeOriginalEditorSnapshot(bodyBytes: d, maximumBodyBytes: 1_064_976)); sha = hex(d); trialLog("open from saved \(d.count) bytes")
            } else { body = .plainText("הערה לדוגמה על הפסוק הראשון"); sha = nil; trialLog("open from plain text") }
            let src = try AnytypeOriginalEditorLocalAnnotationSource(hostProfileID: "trial", annotationUUID: uuid, expectedRevision: revision,
                sourceWitnessSHA256: hex(Data("trial-\(revision)".utf8)), payloadSHA256: sha)
            let life = AnytypeOriginalEditorLocalAnnotationSourceLifetime(source: src); lifetime = life
            let s = try await AnytypeOriginalEditorModule.openLocalAnnotation(appGroup: group, sourceLifetime: life, body: body, sourceIsCurrent: { $0 == src })
            session = s; trialLog("session ready after \(ContinuousClock.now - t)")
            let vc = try s.makeViewController()
            vc.navigationItem.leftBarButtonItem = UIBarButtonItem(title: "TrialSave", primaryAction: UIAction(title: "TrialSave") { [weak self] _ in Task { await self?.save() } })
            let nav = UINavigationController(rootViewController: vc); nav.modalPresentationStyle = .fullScreen
            await withCheckedContinuation { c in present(nav, animated: false) { c.resume() } }
            status.text = "open"; trialLog("editor presented after \(ContinuousClock.now - t)")
        } catch { status.text = "failed"; trialLog("OPEN FAILED \(String(reflecting: error))") }
    }
    private func save() async {
        guard let s = session else { return }
        do {
            let c = try await s.captureNativeSnapshot(maximumBodyBytes: 1_064_976)
            try c.nativeCapture.snapshot.bodyBytes.write(to: saved, options: .atomic); revision += 1
            trialLog("saved \(c.nativeCapture.snapshot.bodyBytes.count) bytes text=[\(c.fullPlainText.replacingOccurrences(of: "\n", with: " | "))]")
            s.retire(); lifetime?.retire(); session = nil
            dismiss(animated: false); status.text = "saved"
        } catch { trialLog("SAVE FAILED \(String(reflecting: error))"); status.text = "failed" }
    }
}
