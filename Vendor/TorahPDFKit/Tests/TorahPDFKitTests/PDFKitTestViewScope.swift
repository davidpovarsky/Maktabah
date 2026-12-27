#if canImport(UIKit)
import Foundation
import PDFKit
import QuartzCore
import Testing
import UIKit
@testable import TorahPDFKit

// Own each native view and any window mounted for it so assertion failures
// still end the document's native session.
@MainActor
final class PDFKitTestViewScope {
    private var views: [PDFView] = []
    private var windows: [UIWindow] = []

    func makeView(document: PDFDocument) -> PDFView {
        // Async cases do not have a single local autorelease pool around their
        // body. End the native setup pool before the next suspension.
        autoreleasepool {
            let view = ReadrPDFSelectionFixture.view(document: document)
            views.append(view)
            return view
        }
    }

    func mount(_ view: PDFView) -> UIWindow {
        autoreleasepool {
            let window = UIWindow(frame: view.bounds)
            let host = UIViewController()
            window.rootViewController = host
            host.view.addSubview(view)
            windows.append(window)
            window.isHidden = false
            window.layoutIfNeeded()
            return window
        }
    }

    fileprivate func close() -> [PDFKitFixtureViewWitness] {
        let witnesses = views.map(PDFKitFixtureViewWitness.init)
        // End native selection and rendering while mounted fixtures still
        // have their host, then detach and release the entire hierarchy.
        // End first-responder ownership before the test window leaves the
        // scene. Teardown must not schedule a new animated selection change.
        let wasMounted = !windows.isEmpty
        UIView.performWithoutAnimation {
            for window in windows { window.endEditing(true) }
            for view in views {
                if view.currentSelection != nil { view.clearSelection() }
                view.document = nil
                view.removeFromSuperview()
            }
            for window in windows {
                window.isHidden = true
                window.rootViewController = nil
            }
        }
        if wasMounted { CATransaction.flush() }
        windows.removeAll()
        views.removeAll()
        return witnesses
    }
}

@MainActor
func withPDFKitTestViews<Value>(sourceLocation: SourceLocation = #_sourceLocation,
    _ test: @MainActor (PDFKitTestViewScope) throws -> Value) async throws -> Value {
    let (result, witnesses) = autoreleasepool {
        let scope = PDFKitTestViewScope()
        let outcome = Result { try test(scope) }
        return (outcome, scope.close())
    }
    try await drainPDFKitFixtureViews(witnesses, sourceLocation: sourceLocation)
    return try result.get()
}

@MainActor
func withAsyncPDFKitTestViews(sourceLocation: SourceLocation = #_sourceLocation,
    _ test: @MainActor (PDFKitTestViewScope) async throws -> Void) async throws {
    let scope = PDFKitTestViewScope()
    let result: Result<Void, Error>
    do {
        try await test(scope)
        result = .success(())
    } catch {
        result = .failure(error)
    }
    let witnesses = autoreleasepool { scope.close() }
    try await drainPDFKitFixtureViews(witnesses, sourceLocation: sourceLocation)
    try result.get()
}
@MainActor
final class PDFKitFixtureViewWitness {
    weak var view: UIView?

    init(_ view: UIView) {
        self.view = view
    }
}

@MainActor
func drainPDFKitFixtureViews(
    _ witnesses: [PDFKitFixtureViewWitness], sourceLocation: SourceLocation = #_sourceLocation
) async throws {
    // Let enqueued native cleanup run even when the weak views are already nil.
    await withCheckedContinuation { continuation in
        DispatchQueue.main.async { continuation.resume() }
    }
    let deadline = ContinuousClock.now.advanced(by: .seconds(5))
    while witnesses.contains(where: { $0.view != nil }) && ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(50))
    }
    let remaining = witnesses.filter { $0.view != nil }.count
    #expect(remaining == 0, "PDFKit retained dismantled fixture views", sourceLocation: sourceLocation)
}
#endif
