import Foundation
import Dispatch

@main
enum ShareInputContractTests {
    static func check(_ condition: @autoclosure () -> Bool, _ name: String) {
        precondition(condition(), name)
    }

    static func main() async throws {
        let selection = try MaktabahSharedInput.validated(
            text: "  בראשית ברא  ", title: "בראשית", url: URL(string: "https://www.sefaria.org/Genesis.1"))
        check(selection.initialQuery == "בראשית ברא", "selected text precedes page title")
        check(selection.sourceURL?.scheme == "https", "provided web URL retained")
        let unsafe = try MaktabahSharedInput.validated(text: "text", url: URL(string: "file:///private/source"))
        check(unsafe.sourceURL == nil, "host file URL never traversed")
        let titleOnly = try MaktabahSharedInput.validated(text: "", title: "Genesis")
        check(titleOnly.initialQuery == "Genesis", "page title fallback")

        do {
            _ = try MaktabahSharedInput.validated(text: String(repeating: "ת", count: 131_073))
            preconditionFailure("multibyte byte limit not enforced")
        } catch MaktabahShareInputError.tooLarge {}
        let exactLimit = try MaktabahSharedInput.validated(text: String(repeating: "ת", count: 131_072))
        check(exactLimit.text.utf8.count == MaktabahSharedInput.maximumTextBytes, "inclusive byte boundary")

        let javascript = try MaktabahSharedInput.javascript([
            NSExtensionJavaScriptPreprocessingResultsKey: [
                "selection": "קטע נבחר", "title": "כותרת", "url": "https://example.org/source"
            ]
        ])
        check(javascript?.text == "קטע נבחר", "Safari selection retained verbatim")
        let unrelated = try MaktabahSharedInput.javascript([:])
        check(unrelated == nil, "unrelated property list ignored")

        let early = MaktabahItemProviderToken<Int>()
        early.finish(.success(7))
        let earlyResult: Int = try await withCheckedThrowingContinuation { early.install($0) }
        check(earlyResult == 7, "synchronous provider completion supported")

        let duplicate = MaktabahItemProviderToken<Int>()
        let first: Int = try await withCheckedThrowingContinuation {
            duplicate.install($0)
            duplicate.finish(.success(11))
            duplicate.finish(.success(13))
        }
        check(first == 11, "completion delivered once")

        let cancelled = MaktabahItemProviderToken<Int>()
        cancelled.cancel()
        do {
            let _: Int = try await withCheckedThrowingContinuation { cancelled.install($0) }
            preconditionFailure("early cancellation lost")
        } catch is CancellationError {}
        let lateProgress = Progress(totalUnitCount: 1)
        cancelled.install(lateProgress)
        check(lateProgress.isCancelled, "late provider progress cancelled")
        cancelled.finish(.success(999))

        let running = MaktabahItemProviderToken<Int>()
        let progress = Progress(totalUnitCount: 1)
        running.install(progress)
        do {
            let _: Int = try await withCheckedThrowingContinuation {
                running.install($0)
                running.cancel()
            }
            preconditionFailure("running cancellation lost")
        } catch is CancellationError {}
        check(progress.isCancelled, "running provider progress cancelled")


        // NSItemProvider may hand its Progress back while cancellation is
        // arriving on another queue. Both orderings must terminate that exact
        // provider work; installing it during the terminal transition must not
        // leave an uncancelled Progress behind.
        let raceQueue = DispatchQueue(label: "share-input-cancellation-race", attributes: .concurrent)
        var uncancelledProgressCount = 0
        for _ in 0..<20_000 {
            let token = MaktabahItemProviderToken<Int>()
            let progress = Progress(totalUnitCount: 1)
            let start = DispatchSemaphore(value: 0)
            let completed = DispatchGroup()
            completed.enter()
            raceQueue.async {
                start.wait()
                token.cancel()
                completed.leave()
            }
            completed.enter()
            raceQueue.async {
                start.wait()
                token.install(progress)
                completed.leave()
            }
            start.signal()
            start.signal()
            completed.wait()
            if !progress.isCancelled { uncancelledProgressCount += 1 }
        }
        print("Concurrent cancellation:", uncancelledProgressCount, "uncancelled providers out of 20000")
        check(uncancelledProgressCount == 0, "concurrent provider installation must be cancelled")

        // A completed success retains its outcome after a later cancel.
        // No callback or continuation may be delivered for a second time.
        let completed = MaktabahItemProviderToken<Int>()
        completed.finish(.success(23))
        completed.cancel()
        let completedResult: Int = try await withCheckedThrowingContinuation { completed.install($0) }
        check(completedResult == 23, "cancellation does not replace delivered success")

        let reentrant = MaktabahItemProviderToken<Int>()
        let reentrantProgress = Progress(totalUnitCount: 1)
        let callbackFinished = DispatchSemaphore(value: 0)
        reentrantProgress.cancellationHandler = {
            reentrant.finish(.success(999))
            callbackFinished.signal()
        }
        reentrant.install(reentrantProgress)
        do {
            let _: Int = try await withCheckedThrowingContinuation {
                reentrant.install($0)
                reentrant.cancel()
            }
            preconditionFailure("reentrant provider completion replaced cancellation")
        } catch is CancellationError {}
        check(callbackFinished.wait(timeout: .now() + 5) == .success,
              "provider cancellation callback must run without holding the token lock")

        print("PASS: shared input bounds, supplied-content identity, Safari selection, one-shot completion and cancellation")
    }
}
