import Foundation
import CoreGraphics
import Darwin

@main @MainActor struct CaptureFixture {
    typealias Capture = OtzariaReaderStudyCapture
    static var passed = 0
    static var failed = 0
    nonisolated static let work = "fixture/corpus/תורה.txt"

    nonisolated static func locator(_ index: Int, workKey: String = CaptureFixture.work) -> TextLocator {
        .init(backend: .otzaria, workKey: workKey, position: .legacyLine(index))
    }

    static func section(text: String = "<p>שָׁלוֹם 😀 café</p>", start: Int = 11) -> LibraryTextSection {
        .init(locator: locator(start), displayRef: "fixture \(start)", heRef: nil,
            segments: [
                .init(locator: locator(start), heRef: nil, primaryText: text, translation: "First translation"),
                .init(locator: locator(start + 1), heRef: nil, primaryText: "שורה שנייה", translation: "Second translation")
            ], previous: nil, next: nil,
            versions: [.init(title: "fixture source", language: "he", actualLanguage: "he",
                sourceURL: nil, license: nil, notes: nil, isPrimary: true)],
            links: [], origin: .offline)
    }

    static func reader(text: String = "<p>שָׁלוֹם 😀 café</p>",
                       destination: LibraryReaderDestination? = .init(sectionLocator: locator(11), focusLocator: locator(11)),
                       version: LibraryTextVersionSelection? = nil,
                       mode: LibraryReaderTextMode = .source) -> ReaderViewModel {
        CaptureFixtureProbe.shared.reset()
        TextViewState.shared.readerTextMode = mode
        OtzariaMaktabahBridge.shared.currentReadingUnitMode = .paragraph
        let source = section(text: text)
        BackendCoordinator.shared.reset(section: source)
        let book = BooksData(id: 42, title: "Fixture book", backendLocator: locator(0))
        let result = ReaderViewModel()
        result.fixturePublish(book: book, section: source, destination: destination,
            tokenLocator: source.locator, version: version)
        return result
    }

    static func check(_ name: String, _ body: @MainActor () async throws -> Bool) async {
        do {
            if try await body() { passed += 1; print("PASS " + name) }
            else { failed += 1; print("FAIL " + name) }
        } catch {
            failed += 1; print("FAIL " + name + " threw " + String(describing: error))
        }
    }

    static func rejected(_ operation: @MainActor () async throws -> Void) async -> Bool {
        do { try await operation(); return false }
        catch is Capture.CaptureError { return true }
        catch is CancellationError { return true }
        catch { return false } // A gate timeout or fixture bug is never a rejection PASS.
    }

    static func race(_ step: String, mutate: @MainActor (ReaderViewModel) throws -> Void,
                     cancel: Bool = false) async throws -> Bool {
        let owner = reader()
        let probe = CaptureFixtureProbe.shared
        probe.arm(step)
        let pending = Task { @MainActor in try await Capture.capturePublishedContent(from: owner) }
        do {
            try await probe.awaitEntry()
            try mutate(owner)
            if cancel { pending.cancel() }
            probe.release()
            return await rejected { _ = try await pending.value }
        } catch {
            probe.release()
            _ = try? await pending.value
            throw error
        }
    }

    static func main() async {
        await check("stable original publication returns value without selection") {
            let owner = reader()
            let captured = try await Capture.capturePublishedContent(from: owner)
            let value = try await captured.revalidatedSnapshot()
            return value.selection == nil && value.anchor.bookID == 42 && value.anchor.lineID == 1_011
                && value.renderedText.utf8.elementsEqual(owner.contentText.utf8)
                && CaptureFixtureProbe.shared.events() == ["observe", "section", "render", "capture", "require", "require"]
        }
        await check("original renderer transforms markup and preserves UTF8 publication") {
            let owner = reader(text: "<b>שָׁלוֹם 😀</b>&nbsp;café")
            let handle = try await Capture.capturePublishedContent(from: owner)
            let value = try await handle.revalidatedSnapshot()
            return !value.renderedText.contains("<b>") && value.renderedText.contains("😀")
                && value.renderedText.contains("\u{202B}")
                && value.anchor.verifiesDisplayedText(value.renderedText, version: nil)
        }
        await check("no destination reads retained original token locator") {
            let owner = reader(destination: nil)
            let handle = try await Capture.capturePublishedContent(from: owner)
            let value = try await handle.revalidatedSnapshot()
            return BackendCoordinator.shared.requestedLocators == [locator(11)]
                && value.anchor.locator == locator(11)
        }
        await check("root0 destination survives render-mode token reissue at actual unit") {
            let root = LibraryReaderDestination(sectionLocator: locator(0), focusLocator: locator(0))
            let owner = reader(destination: root, mode: .both)
            guard owner.loadedBackendContentToken?.sectionLocator == locator(11) else { return false }
            let handle = try await Capture.capturePublishedContent(from: owner)
            let value = try await handle.revalidatedSnapshot()
            return BackendCoordinator.shared.requestedLocators == [locator(0)]
                && value.anchor.locator == locator(0) && value.anchor.lineID == 1_011 && value.renderMode == .both
        }
        await check("focused nonzero line belongs to original resolved section") {
            let owner = reader(destination: .init(sectionLocator: locator(11), focusLocator: locator(12)))
            let handle = try await Capture.capturePublishedContent(from: owner)
            let value = try await handle.revalidatedSnapshot()
            return value.anchor.locator == locator(12) && value.anchor.lineID == 1_012
        }
        await check("focus outside fresh section is rejected before anchor capture") {
            let owner = reader(destination: .init(sectionLocator: locator(11), focusLocator: locator(80)))
            let result = await rejected { _ = try await Capture.capturePublishedContent(from: owner) }
            return result && !CaptureFixtureProbe.shared.events().contains("capture")
        }
        await check("root0 focus without original root read is rejected") {
            let owner = reader(destination: .init(sectionLocator: locator(11), focusLocator: locator(0)))
            return await rejected { _ = try await Capture.capturePublishedContent(from: owner) }
        }
        await check("fresh provider result must equal currently published unit") {
            let owner = reader()
            BackendCoordinator.shared.sectionResult = section(start: 90)
            return await rejected { _ = try await Capture.capturePublishedContent(from: owner) }
        }
        await check("canonical-equivalent content bytes cannot impersonate rendered text") {
            let owner = reader(text: "café")
            owner.contentText = owner.contentText.replacingOccurrences(of: "é", with: "e\u{301}")
            guard owner.hasCurrentBackendContent else { return false } // Original String equality permits it.
            return await rejected { _ = try await Capture.capturePublishedContent(from: owner) }
        }
        await check("canonical-equivalent edition bytes remain different identities") {
            let owner = reader(version: .init(title: "café", language: "he"))
            owner.selectedTextVersion = .init(title: "cafe\u{301}", language: "he")
            guard owner.hasCurrentBackendContent else { return false }
            return await rejected { _ = try await Capture.capturePublishedContent(from: owner) }
        }
        await check("same-work initial request before loaded-token publication invalidates capture") {
            let owner = reader()
            let request = try owner.fixtureBeginPendingInitialRequest()
            guard request.isCurrent, request.issuedToken == nil else { return false }
            return await rejected { _ = try await Capture.capturePublishedContent(from: owner) }
        }
        await check("capture never claims or finishes an original pending request") {
            let owner = reader()
            let request = try owner.fixtureBeginPendingInitialRequest()
            _ = await rejected { _ = try await Capture.capturePublishedContent(from: owner) }
            return request.isCurrent && request.state?.phase == .reserved && request.issuedToken == nil
        }
        await check("content ABA while source observation suspends is rejected") {
            try await race("observe") { owner in
                let text = owner.contentText; owner.contentText = "replacement"; owner.contentText = text
            }
        }
        await check("same-ID book object ABA while provider suspends is rejected") {
            try await race("section") { owner in
                let original = owner.currentBook!
                owner.currentBook = BooksData(id: original.id, title: original.title, backendLocator: original.backendLocator)
                owner.currentBook = original
            }
        }
        await check("render-preference ABA while renderer suspends is rejected") {
            try await race("render") { _ in
                TextViewState.shared.readerTextMode = .both
                TextViewState.shared.readerTextMode = .source
            }
        }
        await check("new same-work original token while anchor capture suspends is rejected") {
            try await race("capture") { owner in
                owner.loadedBackendContentToken = owner.contentLoadCoordinator.beginRequest(
                    backend: .otzaria, workKey: work, sectionLocator: locator(11))
            }
        }
        await check("backend generation changes during final source validation are rejected") {
            try await race("require") { _ in BackendCoordinator.shared.generation += 1 }
        }
        await check("cancellation during original offMain boundary cannot return a handle") {
            try await race("capture", mutate: { _ in }, cancel: true)
        }
        await check("nonobservable book locator is compared after suspension") {
            try await race("section") { owner in owner.currentBook?.backendLocator = locator(0, workKey: "other/work") }
        }
        await check("changed unit mode cannot reuse the older publication") {
            try await race("section") { _ in OtzariaMaktabahBridge.shared.currentReadingUnitMode = .line }
        }
        await check("source epoch ABA cannot be blessed by equal rendered text") {
            try await race("section") { _ in
                CaptureFixtureProbe.shared.replaceSource(); CaptureFixtureProbe.shared.replaceSource()
            }
        }
        await check("retained publication handle stays retired after content ABA") {
            let owner = reader()
            let handle = try await Capture.capturePublishedContent(from: owner)
            let text = owner.contentText; owner.contentText = "other"; owner.contentText = text
            let first = await rejected { _ = try await handle.revalidatedSnapshot() }
            let second = await rejected { _ = try await handle.revalidatedSnapshot() }
            return first && second
        }
        await check("retained handle reuses observation instead of renewing source authority") {
            let owner = reader()
            let handle = try await Capture.capturePublishedContent(from: owner)
            CaptureFixtureProbe.shared.replaceSource()
            let result = await rejected { _ = try await handle.revalidatedSnapshot() }
            return result && CaptureFixtureProbe.shared.events().filter { $0 == "observe" }.count == 1
        }
        await check("concurrent validation refuses contender without stealing owner phase") {
            let owner = reader()
            let handle = try await Capture.capturePublishedContent(from: owner)
            let probe = CaptureFixtureProbe.shared; probe.arm("require")
            let first = Task { @MainActor in try await handle.revalidatedSnapshot() }
            do {
                try await probe.awaitEntry()
                var busy = false
                do { _ = try await handle.revalidatedSnapshot() }
                catch Capture.CaptureError.validationInProgress { busy = true }
                probe.release()
                let firstValue = try await first.value
                let later = try await handle.revalidatedSnapshot()
                return busy && firstValue.anchor == later.anchor
            } catch {
                probe.release(); _ = try? await first.value; throw error
            }
        }
        await check("backend failure propagates without creating an anchor") {
            let owner = reader()
            CaptureFixtureProbe.shared.fail("section")
            do { _ = try await Capture.capturePublishedContent(from: owner); return false }
            catch FixtureError.boundaryFailure { return !CaptureFixtureProbe.shared.events().contains("capture") }
        }
        print("SUMMARY passed=\(passed) failed=\(failed)")
        exit(failed == 0 ? 0 : 1)
    }
}
