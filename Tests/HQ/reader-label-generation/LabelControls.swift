import Foundation
import SwiftUI
import AppKit

@MainActor struct LabelFixtureRoot: View {
    let reader: ReaderViewModel
    var body: some View {
        ReaderNavigationDisplayLabel(viewModel: reader, fallback: "רגיל")
            .frame(width: 520, height: 70)
    }
}
@MainActor final class LabelFixtureHost {
    let hosting: NSHostingView<LabelFixtureRoot>
    let window: NSWindow
    let originalIdentity: String
    init(_ reader: ReaderViewModel) {
        hosting = NSHostingView(rootView: LabelFixtureRoot(reader: reader))
        hosting.frame = NSRect(x: 0, y: 0, width: 520, height: 70)
        originalIdentity = String(describing: ObjectIdentifier(hosting))
        window = NSWindow(contentRect: hosting.frame, styleMask: [.borderless],
                          backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = hosting
        window.orderOut(nil)
    }
    func layout() {
        hosting.needsLayout = true
        hosting.layoutSubtreeIfNeeded()
        hosting.displayIfNeeded()
    }
}
struct LabelCheck: Codable {
    let name: String
    let actual: String
    let expected: String
    let passed: Bool
}
@MainActor @main struct LabelControls {
    static var host: LabelFixtureHost!
    static var checks: [LabelCheck] = []
    static var setupErrors: [String] = []
    static func expect(_ name: String, _ actual: String, _ expected: String) {
        checks.append(.init(name: name, actual: actual, expected: expected, passed: actual == expected))
    }
    static func expect(_ name: String, _ actual: Bool, _ expected: Bool) {
        expect(name, String(actual), String(expected))
    }
    static var title: String { LabelProbeSink.latest["reader"]?.title ?? "MISSING_PROBE" }
    static func pump(_ seconds: Double = 0.28) {
        let end = Date().addingTimeInterval(seconds)
        repeat {
            host?.layout()
            _ = RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.01))
        } while Date() < end
        let app = NSApplication.shared
        if app.isActive || app.keyWindow != nil || app.mainWindow != nil || app.windows.contains(where: \.isVisible) {
            setupErrors.append("Fixture escaped non-foreground boundary")
        }
    }
    static func waitFor(_ predicate: () -> Bool, seconds: Double = 2) -> Bool {
        let end = Date().addingTimeInterval(seconds)
        repeat {
            pump(0.02)
            if predicate() { return true }
        } while Date() < end
        return false
    }
    static func emit() -> Never {
        struct Report: Codable {
            let scope: String
            let setupErrors: [String]
            let checks: [LabelCheck]
            let pass: Int
            let fail: Int
            let traces: [String: [LabelSnapshot]]
            let originalHost: String?
            let finalHost: String?
            let bridgeCalls: Int
            let transitionPortTrace: [String]
        }
        let pass = checks.filter(\.passed).count
        let fail = checks.count - pass
        let r = Report(
            scope: "Original full label and policy, one platform conditional adaptation, passive snapshot; actual retained SwiftUI/AppKit lifecycle. Explicit reader/backend/database ports. No iOS/UIKit/app/corpus/device acceptance.",
            setupErrors: setupErrors, checks: checks, pass: pass, fail: fail,
            traces: LabelProbeSink.traces, originalHost: host?.originalIdentity,
            finalHost: host.map { String(describing: ObjectIdentifier($0.hosting)) },
            bridgeCalls: OtzariaMaktabahBridge.shared.observation().calls,
            transitionPortTrace: BackendCoordinator.shared.phaseTrace
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        print(String(data: try! encoder.encode(r), encoding: .utf8)!)
        exit(setupErrors.isEmpty ? (fail == 0 ? 0 : 1) : 2)
    }
    static func main() {
        let app = NSApplication.shared
        _ = app.setActivationPolicy(.accessory)
        guard app.activationPolicy() == .accessory, !app.isActive,
              app.windows.isEmpty, app.keyWindow == nil, app.mainWindow == nil else {
            setupErrors.append("Initial non-foreground policy unavailable")
            emit()
        }
        let bridge = OtzariaMaktabahBridge.shared
        bridge.setTitle("פרק א", book: 107)
        let reader = ReaderViewModel("reader", book: .init(id: 107, book: "ספר בדיקה"), line: 25)
        host = LabelFixtureHost(reader)
        guard waitFor({ title == "ספר בדיקה, פרק א" }) else {
            setupErrors.append("Original task/State/bridge/probe setup did not produce the initial literal title")
            emit()
        }
        expect("initial.original-title", title, "ספר בדיקה, פרק א")
        let firstCalls = bridge.observation().calls
        expect("initial.actual-background-query", firstCalls > 0, true)

        // Same retained book, line and host; only the existing resource epoch changes.
        bridge.setTitle("פרק ב", book: 107)
        BackendCoordinator.shared.advanceFixtureGeneration()
        pump()
        expect("generation.same-position-refresh", title, "ספר בדיקה, פרק ב")
        expect("generation.new-original-query", bridge.observation().calls > firstCalls, true)
        expect("generation.same-host", String(describing: ObjectIdentifier(host.hosting)), host.originalIdentity)
        expect("generation.same-book", String(reader.currentBook!.id), "107")
        expect("generation.same-line", String(reader.currentContentId), "25")

        // Positive qualification of the unchanged line-key task.
        bridge.setTitle("פרק ג", book: 107)
        reader.currentContentId = 26
        let lineQualified = waitFor({ title == "ספר בדיקה, פרק ג" })
        expect("line.original-task-qualified", lineQualified, true)
        expect("line.original-title", title, "ספר בדיקה, פרק ג")

        reader.otzariaSelectedLineAnchor = .init(heRef: "ספר בדיקה ג:ב")
        reader.readerState.selectedRange = NSRange(location: 0, length: 3)
        pump()
        expect("selection.explicit-exact-ref", title, "ספר בדיקה ג:ב")
        reader.readerState.selectedRange = NSRange(location: 0, length: 0)
        pump()
        expect("selection.clear-returns-unit", title, "ספר בדיקה, פרק ג")

        // Positive qualification of the unchanged book-key task.
        bridge.setTitle("פרק ד", book: 108)
        reader.currentBook = .init(id: 108, book: "ספר שני")
        expect("book.original-task-qualified", waitFor({ title == "ספר שני, פרק ד" }), true)

        // A query captures old text before the generation changes and completes late.
        bridge.setTitle("פרק ישן", book: 109)
        bridge.blockNextRead(book: 109)
        reader.currentBook = .init(id: 109, book: "ספר שלישי")
        guard waitFor({ bridge.observation().waiting }) else {
            setupErrors.append("Declared async boundary did not enter")
            bridge.releaseBlockedRead()
            emit()
        }
        bridge.setTitle("פרק חדש", book: 109)
        BackendCoordinator.shared.advanceFixtureGeneration()
        pump()
        expect("generation.in-flight-successor-visible", title, "ספר שלישי, פרק חדש")
        bridge.releaseBlockedRead()
        expect("generation.old-query-actually-completed", waitFor({ bridge.observation().completed }), true)
        pump()
        expect("generation.old-result-not-republished", title, "ספר שלישי, פרק חדש")
        expect("generation.host-never-replaced", String(describing: ObjectIdentifier(host.hosting)), host.originalIdentity)

        // The original resource-update entry increments generation while the
        // coordinator is still preparing. No new DB lookup belongs in that phase.
        let callsBeforeUpdate = bridge.observation().calls
        bridge.setTitle("פרק בזמן עדכון", book: 109)
        BackendCoordinator.shared.beginFixtureResourceUpdate()
        pump(0.35)
        expect("exclusive.no-query-while-preparing", bridge.observation().calls == callsBeforeUpdate, true)
        expect("exclusive.old-unit-title-invalidated", title, "ספר שלישי")
        bridge.setTitle("פרק אחרי עדכון", book: 109)
        BackendCoordinator.shared.finishFixtureResourceUpdate()
        expect("exclusive.finished-generation-refreshes", waitFor({ title == "ספר שלישי, פרק אחרי עדכון" }), true)
        expect("exclusive.query-resumes-after-idle", bridge.observation().calls > callsBeforeUpdate, true)

        reader.isOtzariaReaderEnabled = false
        pump()
        expect("fallback.original-label", title, "רגיל")
        expect("native.no-key-window", app.keyWindow == nil, true)
        expect("native.no-main-window", app.mainWindow == nil, true)
        expect("native.no-visible-window", app.windows.contains(where: \.isVisible), false)
        expect("native.application-not-active", app.isActive, false)
        emit()
    }
}
