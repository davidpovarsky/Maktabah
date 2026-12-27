import OtzariaActionCore
import SwiftUI
import UIKit
import XCTest
@testable import Maayanot

/// The share windows run in a new process each time, so their first search meets Sefaria's slowest answer.
@MainActor
final class ShareFirstSearchTests: XCTestCase {
    /// Answers an empty search, after three seconds.
    private final class SlowSearch: URLProtocol, @unchecked Sendable {
        static let host = "slow-search.invalid"
        private let lock = NSLock()
        private var stopped = false
        override class func canInit(with request: URLRequest) -> Bool { request.url?.host == host }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
        override func startLoading() {
            DispatchQueue.global().asyncAfter(deadline: .now() + 3) { [self] in
                guard !lock.withLock({ stopped }) else { return }
                let answer = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
                client?.urlProtocol(self, didReceive: answer, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: Data(#"{"hits":{"total":0,"hits":[]}}"#.utf8))
                client?.urlProtocolDidFinishLoading(self)
            }
        }
        override func stopLoading() { lock.withLock { stopped = true } }
    }

    private func slowStore() -> SefariaRemoteStore {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [SlowSearch.self]
        let base = URL(string: "https://" + SlowSearch.host)!
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        return SefariaRemoteStore(configuration: .init(apiBaseURL: base, readonlyBaseURL: base, requestTimeout: 30),
                                  client: SefariaHTTPClient(session: URLSession(configuration: configuration)),
                                  cache: SefariaDiskCache(directory: folder))
    }

    /// With the app's own two seconds the window said "library not available" and never searched.
    func testASlowFirstAnswerIsNotAMissingLibrary() async {
        let appsOwn = try? await slowStore().observeSearchService()
        XCTAssertNil(appsOwn, "the slow service must be slower than the app's own check, or this test proves nothing")
        let evidence = await MaayanotBackgroundLibraryService.searchServiceEvidence(store: slowStore())
        XCTAssertTrue(evidence.isReady)
    }

    /// Sefaria's own answer when nothing is found. It is "no results", not a missing library.
    func testNothingFoundIsNotAMissingLibrary() async throws {
        func page(_ total: String, timedOut: Bool = false, failedParts: Int = 0) async throws -> ActionSearchPage {
            let json = #"{"took":398,"timed_out":\#(timedOut),"_shards":{"total":3,"failed":\#(failedParts)},"hits":{"total":\#(total),"max_score":null,"hits":[]}}"#
            let answer = try JSONDecoder().decode(SefariaSearchResponseDTO.self, from: Data(json.utf8))
            let found = try await slowStore().projectSearchResponse(answer, request: .init(query: "x", offset: 0, limit: 25))
            return try ActionLibraryProjection.searchPage(found, query: .init(backend: .sefaria, text: "x", searchMode: .phrase,
                matchMode: .exact, wordDistance: 0, offset: 0, limit: 25), works: [])
        }
        let plain = try await page("0")
        XCTAssertTrue(plain.hits.isEmpty)
        let exact = try await page(#"{"value":0,"relation":"eq"}"#)
        XCTAssertTrue(exact.hits.isEmpty)
        // "At least none", a count without its meaning, and a search that was cut short prove nothing.
        for (total, timedOut) in [(#"{"value":0,"relation":"gte"}"#, false), (#"{"value":0}"#, false), ("0", true)] {
            do {
                _ = try await page(total, timedOut: timedOut)
                XCTFail("taken for \"nothing found\": \(total), timed out: \(timedOut)")
            } catch {}
        }
        do {
            _ = try await page("0", failedParts: 1)
            XCTFail("a part of the index that failed was not searched")
        } catch {}
    }

    /// The names of the books in a share window's results were the system's blue on the app's page. The window itself
    /// belongs to the extensions, so only the colour it asks for is tested here.
    func testTheShareWindowsColourIsTheAppsOwn() async throws {
        let wasDefault = UserDefaults.standard.object(forKey: "useDefaultTheme")
        UserDefaults.standard.set(false, forKey: "useDefaultTheme")
        defer { UserDefaults.standard.set(wasDefault, forKey: "useDefaultTheme") }
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        for style in [UIUserInterfaceStyle.light, .dark] {
            let window = UIWindow(windowScene: scene)
            window.frame = CGRect(x: 0, y: 0, width: 100, height: 200)
            window.overrideUserInterfaceStyle = style
            window.rootViewController = UIHostingController(rootView: VStack(spacing: 0) {
                Rectangle().fill(Color.accentColor)
                Rectangle().fill(.tint)
            }.ignoresSafeArea().themeAccentAndTint())
            window.makeKeyAndVisible()
            defer { window.isHidden = true }
            try await Task.sleep(for: .milliseconds(500))
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.preferredRange = .standard
            let image = try XCTUnwrap(UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }.cgImage)
            var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0
            UIColor.iosTint.resolvedColor(with: .init(userInterfaceStyle: style)).getRed(&red, green: &green, blue: &blue, alpha: nil)
            let wanted = [red, green, blue].map { Int(($0 * 255).rounded()) }
            for (name, y) in [("accent", 50), ("tint", 150)] {
                var pixel = [UInt8](repeating: 0, count: 4)
                let context = try XCTUnwrap(CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                context.draw(image, in: CGRect(x: -50, y: y - 199, width: 100, height: 200))
                context.flush()
                let shown = pixel[0..<3].map(Int.init)
                XCTAssertLessThanOrEqual(zip(shown, wanted).map { abs($0 - $1) }.max() ?? 255, 4,
                                         "\(name), \(style == .dark ? "dark" : "light"): \(shown), not \(wanted)")
            }
        }
    }
}
