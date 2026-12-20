"""Focused Swift lifetime test. Extract both real checks and the release order.
The test models scope changes, not UIKit visibility. The iOS app must still run.
Run on macOS with python3 Tests/HQ/history/reservation_completion.py.
"""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[3]
path = "Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeRoutingComposition.swift"
source = (root / path).read_text()
adapter = (root / "Source/ChavrusaText/StudyWorkspace/StudyWorkspaceNavigationAdapter.swift").read_text()
projection = (root / "Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeSceneProjection.swift").read_text()
assert "let newlyCreated = workspace?.hasCommittedNativeReader(tabID: tab.id) == true" in projection
assert "kind: newlyCreated ? .newTab : .currentTab" in projection
assert "readerReservation = nil" in adapter.split("func releaseNativeReader(", 1)[1].split("}", 2)[1]

def extract(text):
    binder = text.split("private func open(public intent: PublicNavigationSpecV2", 1)[1].split("// MARK: - Semantic journeys", 1)[0]
    release = next(l.strip() for l in binder.splitlines() if "entry.session.releaseReader(retainedReader)" in l)
    assert binder.index(release) < binder.index("orchestrator.executeReaderPlan")
    before = binder.split("observedCoreResult = coreResult\n", 1)[1].split("            result = .acknowledged(receipt)", 1)[0]
    after = text.split("private func openHistoryReading(", 1)[1].split("            return actual", 1)[0]
    after = after[after.index("            if case .acknowledged(let receipt) = acknowledgement {"):]
    return release, before, after

ports = r"""
import Foundation

enum Status { case staleState, failed, completed }
struct UIRouteError: Error { init(_ status: Status, _ code: String) {} }
enum Kind { case newTab, currentTab }
struct Presentation { let kind: Kind; let tabID: Int }
struct Route { let presentation: Presentation }
struct Receipt { let route: Route; let sceneID: Int; let requestId = 1 }
enum Ack { case acknowledged(Receipt), pending }
struct Request { let newTab: Bool }
struct Source { let request: Request; let didApply = true }
class Manager {}
class Session {
    var foreground = true, mounted = true, committed = false, rendered = true
    var releases = 0, witnesses = 0
    func releaseReader(_ current: Reader) { committed = false; releases += 1 }
    func validateCompletedJourneySurface(_ receipt: Receipt) throws {
        witnesses += 1
        guard rendered, receipt.route.presentation.kind == (committed ? .newTab : .currentTab) else {
            throw UIRouteError(.staleState, "fixture_render_proof_failed")
        }
    }
}
struct Entry {
    let manager: Manager?
    let session: Session
    var lease = 1
    let managerID = 2
}
struct Backend { func currentBackendSnapshot() throws -> Int { 7 } }
struct Reader { let isNewTab: Bool; let targetTabID = 5; func validate() throws {} }
enum Drift { case none, wrongTab, wrongScene, hidden, lateOwner, lateLease, background }
struct Pending { let receipt: Receipt? }
struct Result { let status = Status.completed }

func check(newTab: Bool, drift: Drift, expect: Bool) throws {
    let session = Session(), manager = Manager(), sceneID = 3, managerID = 2
    let window = (sceneID: sceneID, flag: true), request = Request(newTab: newTab)
    let original = Entry(manager: manager, session: session), entry = original
    var scenes = [sceneID: original]
    let invocation = (snapshot: 7, requestId: 1), backend = Backend()
    let source = Source(request: request), historySource: Source? = source
    let retainedReader: Reader? = Reader(isNewTab: newTab)
    let presentation = Presentation(kind: newTab ? .newTab : .currentTab, tabID: drift == .wrongTab ? 6 : 5)
    let receipt = Receipt(route: Route(presentation: presentation), sceneID: drift == .wrongScene ? 9 : 3)
    let pending = Pending(receipt: receipt), coreResult = Result()
    let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: file) }
    func bind() throws -> Ack {
        RELEASE
        session.committed = newTab
        session.rendered = drift != .hidden
        try Data("one committed reader effect".utf8).write(to: file, options: .withoutOverwriting)
        BEFORE
        return .acknowledged(receipt)
    }
    var returned = false
    do {
        let acknowledgement = try bind()
        if drift == .lateOwner { scenes[sceneID] = Entry(manager: manager, session: Session()) }
        if drift == .lateLease { scenes[sceneID]?.lease += 1 }
        if drift == .background { session.foreground = false }
        AFTER
        returned = true
    } catch is UIRouteError {}
    let data = try Data(contentsOf: file)
    precondition(data == Data("one committed reader effect".utf8) && session.releases == 1)
    precondition(returned == expect)
    if expect { precondition(session.witnesses == 1) }
}
try check(newTab: false, drift: .none, expect: true)
try check(newTab: true, drift: .none, expect: EXPECT)
"""
with tempfile.TemporaryDirectory(prefix="history-reservation-") as directory:
    file = Path(directory) / "main.swift"
    for label in ("baseline", "candidate"):
        text = source if label == "candidate" else subprocess.check_output(
            ["git", "show", "eb9503e397861b1723a7d2cc71652ab10c16fd88:" + path],
            cwd=root, text=True)
        release, before, after = extract(text)
        candidate = label == "candidate"
        swift = ports.replace("RELEASE", release).replace("BEFORE", before).replace("AFTER", after)
        swift = swift.replace("EXPECT", "true" if candidate else "false")
        if candidate:
            swift += "\nfor drift in [Drift.wrongTab, .wrongScene, .hidden, .lateOwner, .lateLease, .background] { try check(newTab: true, drift: drift, expect: false) }\n"
        file.write_text(swift)
        subprocess.run(["swift", str(file)], check=True)
        print("PASS", label, "original same-tab, new-tab return", candidate,
              "late owner/lease, wrong scene/tab, hidden and background rejected" if candidate else "after-release mismatch reproduced")
