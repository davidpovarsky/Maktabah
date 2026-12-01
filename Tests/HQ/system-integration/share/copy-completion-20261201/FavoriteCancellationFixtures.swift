import Foundation
import Glibc

// Explicit read-model boundary only; no UIKit, NSItemProvider, extension host,
// database or editor is simulated or accepted by this portable control.
@MainActor
final class ReaderBoundary {
    var cancellations = 0
    func cancelAll() { cancellations += 1 }
}

@MainActor
final class Suspension {
    private(set) var entered = false
    private var continuation: CheckedContinuation<Void, Never>?
    func wait() async {
        entered = true
        await withCheckedContinuation { continuation = $0 }
    }
    func release() { let value = continuation; continuation = nil; value?.resume() }
}

@MainActor
final class SessionBoundary {
    let reader = ReaderBoundary()
    var draft = Data("unsaved Hebrew: שלום".utf8)
    var preparation: Task<Void, Never>?
    var preparationGeneration = UUID()
    var favoriteTask: Task<Void, Never>?
    var isPreparing = true

__CANCEL_PREPARATION__

__HOST_DID_DISAPPEAR__
}

@main
struct FavoriteCancellationFixtures {
    @MainActor
    static func main() async {
        let session = SessionBoundary()
        let pendingFavorite = Suspension(), pendingPreparation = Suspension()
        let favorite = Task { await pendingFavorite.wait() }
        let preparation = Task { await pendingPreparation.wait() }
        session.favoriteTask = favorite; session.preparation = preparation
        for _ in 0..<1_000 {
            if pendingFavorite.entered && pendingPreparation.entered { break }
            await Task.yield()
        }
        guard pendingFavorite.entered && pendingPreparation.entered else {
            print("ERROR real Swift tasks did not enter their independent suspension")
            pendingFavorite.release(); pendingPreparation.release()
            exit(2)
        }
        let generation = session.preparationGeneration, draft = session.draft
        session.hostDidDisappear()
        let checks: [(String, Bool)] = [
            ("pending favorite Task is cancelled", favorite.isCancelled),
            ("pending preparation Task is cancelled", preparation.isCancelled),
            ("original preparation generation is retired", session.preparationGeneration != generation),
            ("original preparation UI flag is cleared", !session.isPreparing),
            ("existing draft bytes are retained", session.draft == draft),
            ("original reader cancellation is invoked", session.reader.cancellations == 1)
        ]
        // Release the real suspended tasks even on the deliberately failing
        // baseline. Cancellation alone does not invent a continuation result.
        pendingFavorite.release(); pendingPreparation.release()
        await favorite.value; await preparation.value
        for (name, passed) in checks { print("\(passed ? "PASS" : "FAIL") \(name)") }
        let failed = checks.filter { !$0.1 }.count
        print("RESULT \(checks.count - failed)/\(checks.count)")
        exit(failed == 0 ? 0 : 1)
    }
}
