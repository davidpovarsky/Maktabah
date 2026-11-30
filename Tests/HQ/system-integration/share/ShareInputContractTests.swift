import Foundation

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

        print("PASS: shared input bounds, supplied-content identity, Safari selection, one-shot completion and cancellation")
    }
}
