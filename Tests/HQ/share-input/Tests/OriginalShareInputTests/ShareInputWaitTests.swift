import UniformTypeIdentifiers
import XCTest
@testable import OriginalShareInput

/// The share window waits for this reading, so one attachment that fails or
/// never answers must not hide the text that did arrive.
@MainActor
final class ShareInputWaitTests: XCTestCase {
    private func item(_ providers: [NSItemProvider]) -> [NSExtensionItem] {
        let item = NSExtensionItem()
        item.attachments = providers
        return [item]
    }

    private func provider(_ type: UTType, answer: @escaping (NSItemProvider.CompletionHandler) -> Void) -> NSItemProvider {
        let provider = NSItemProvider()
        provider.registerItem(forTypeIdentifier: type.identifier) { completion, _, _ in
            if let completion { answer(completion) }
        }
        return provider
    }

    func testAFailedPagePropertyListLeavesTheText() async throws {
        let page = provider(.propertyList) { $0(nil, URLError(.cannotOpenFile)) }
        let input = try await MaayanotExtensionInputLoader.load(
            items: item([page, NSItemProvider(object: "In the beginning" as NSString)]))
        XCTAssertEqual(input.text, "In the beginning")
    }

    func testASilentAttachmentIsLeftBehind() async throws {
        let silent = provider(.propertyList) { _ in }
        let started = Date()
        let input = try await MaayanotExtensionInputLoader.load(
            items: item([silent, NSItemProvider(object: "In the beginning" as NSString)]), patience: .milliseconds(300))
        XCTAssertEqual(input.text, "In the beginning")
        XCTAssertLessThan(Date().timeIntervalSince(started), 5)
    }

    func testOnlySilenceEndsInAnError() async {
        do {
            _ = try await MaayanotExtensionInputLoader.load(
                items: item([provider(.propertyList) { _ in }]), patience: .milliseconds(100))
            XCTFail("nothing was read")
        } catch {}
    }

    func testTooMuchTextIsStillRefused() async {
        let long = String(repeating: "a", count: MaayanotSharedInput.maximumTextBytes + 1)
        do {
            _ = try await MaayanotExtensionInputLoader.load(
                items: item([NSItemProvider(object: long as NSString), NSItemProvider(object: "short" as NSString)]))
            XCTFail("more than the limit")
        } catch { XCTAssertEqual(error as? MaayanotShareInputError, .tooLarge) }
    }

    /// What an app shares as a plain string reaches the extension like this: `loadObject` fails, `loadItem` has the text.
    private final class PlainStringFromAnotherApp: NSItemProvider, @unchecked Sendable {
        private(set) var objectWasAskedFor = false
        override func canLoadObject(ofClass aClass: any NSItemProviderReading.Type) -> Bool { true }
        override func loadObject(ofClass aClass: any NSItemProviderReading.Type,
                                 completionHandler: @escaping @Sendable ((any NSItemProviderReading)?, (any Error)?) -> Void) -> Progress {
            objectWasAskedFor = true
            completionHandler(nil, CocoaError(.coderReadCorrupt))
            return Progress()
        }
    }

    func testAPlainStringFromAnotherAppIsRead() async throws {
        let shared = PlainStringFromAnotherApp()
        shared.registerItem(forTypeIdentifier: UTType.plainText.identifier) { completion, _, _ in
            completion?("In the beginning" as NSString, nil)
        }
        let input = try await MaayanotExtensionInputLoader.load(items: item([shared]))
        XCTAssertTrue(shared.objectWasAskedFor, "the reading that fails was skipped, so this test proves nothing")
        XCTAssertEqual(input.text, "In the beginning")
    }

    func testThePlaceUnderAQuotationIsNotSearched() throws {
        let shared = try MaayanotSharedInput.validated(text: "In the beginning\n\n— Genesis 1:1")
        XCTAssertEqual(shared.initialQuery, "In the beginning")
        XCTAssertEqual(shared.text, "In the beginning\n\n— Genesis 1:1")
        let own = "One line — with a dash\n\n— and\nmore"
        XCTAssertEqual(try MaayanotSharedInput.validated(text: own).initialQuery, own)
    }
}
