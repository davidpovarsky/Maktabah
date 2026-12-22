import Core
import SwiftUI
import UIKit
import XCTest
@testable import Maktabah

/// States the simulator cannot reach without the Otzaria library, injected into the
/// real adapter mapping. Only closed values may reach the report.
@MainActor
final class MaayanotDiagnosticsReportTests: XCTestCase {
    typealias Status = MaayanotDiagnosticsReport.Status

    private struct Failure: Error {}

    func testZayitStatesMapToPlainStates() {
        let map = MaayanotDiagnosticsReport.zayitIndex
        XCTAssertEqual(map(.updateAvailable(installed: "a", available: "b"), .notInstalled, true), .ready)
        XCTAssertEqual(map(.repairRequired("detail"), .notInstalled, true), .needsRepair)
        XCTAssertEqual(map(.incompatible("detail"), .notInstalled, true), .needsRepair)
        XCTAssertEqual(map(.incompatible("detail"), .notInstalled, false), .missing)
        XCTAssertEqual(map(.failed("detail"), .notInstalled, true), .failed)
        XCTAssertEqual(map(.notInstalled, .failed("install"), true), .failed)
        XCTAssertEqual(map(.notInstalled, .notInstalled, true), .missing)
        XCTAssertEqual(map(.available(downloadBytes: 1, installedBytes: 2), .notInstalled, true), .missing)
        XCTAssertEqual(map(.discovering, .notInstalled, true), .unknown)
        XCTAssertEqual(map(.downloading(completed: 1, total: 2), .notInstalled, true), .unknown)
    }

    func testOtzariaIndexValidationMapsToPlainStates() {
        let map = MaayanotDiagnosticsReport.otzariaIndex
        XCTAssertEqual(map(.success(()), true), .ready)
        XCTAssertEqual(map(.failure(Failure()), true), .needsRepair)
        XCTAssertEqual(map(.failure(Failure()), false), .missing)
    }

    func testReleaseNumberAndAppVersionAreNumbersOnly() {
        XCTAssertEqual(MaayanotDiagnosticsReport.release(tag: "v32-20261010190601"), 32)
        for tag in ["", "v32", "32-20261010190601", "v0-20261010190601", "v32-2026", "vx-20261010190601"] {
            XCTAssertNil(MaayanotDiagnosticsReport.release(tag: tag), tag)
        }
        let short = try? XCTUnwrap(MaayanotDiagnosticsReport.appVersion("2.4"))
        XCTAssertEqual([short?.major, short?.minor, short?.patch], [2, 4, 0])
        let full = try? XCTUnwrap(MaayanotDiagnosticsReport.appVersion("2.4.1"))
        XCTAssertEqual([full?.major, full?.minor, full?.patch], [2, 4, 1])
        for raw in [nil, "", "2", "2.4 beta", "2.4.1.7", "v2.4", "2..4", "٢.٤"] {
            XCTAssertNil(MaayanotDiagnosticsReport.appVersion(raw), raw ?? "nil")
        }
    }

    func testEveryBackendHasAReportValue() {
        XCTAssertEqual(BackendID.allCases.map(MaayanotDiagnosticsReport.library), [.otzaria, .sefaria, .sefariaEmbedded])
    }

    func testInjectedOtzariaStatesReachTheSharedReport() throws {
        let report = MaayanotDiagnosticsReport(library: Status(
            active: .otzaria, books: .ready, dictionary: .needsRepair,
            otzariaIndex: .failed, zayitIndex: .ready, release: 32))
        let data = try report.snapshot().exportJSON()
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let library = try XCTUnwrap(json["library"] as? [String: Any])
        XCTAssertEqual(library["active"] as? String, "otzaria")
        XCTAssertEqual(library["books"] as? String, "ready")
        XCTAssertEqual(library["dictionary"] as? String, "needsRepair")
        XCTAssertEqual(library["otzariaIndex"] as? String, "failed")
        XCTAssertEqual(library["zayitIndex"] as? String, "ready")
        XCTAssertEqual(library["release"] as? Int, 32)
        let text = String(decoding: data, as: UTF8.self)
        for forbidden in ["/", "seforim", ".db", "Users", "Documents"] {
            XCTAssertFalse(text.contains(forbidden), forbidden)
        }
    }

    func testFileNameAndShareLabel() {
        XCTAssertEqual(MaayanotDiagnosticsReport.fileName, "Maayanot-report.json")
        let dark = UIColor(ReportProblemRow.shareLabel).resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
        var white: CGFloat = 1; var alpha: CGFloat = 0
        XCTAssertTrue(dark.getWhite(&white, alpha: &alpha))
        if !UserDefaults.standard.bool(forKey: "useDefaultTheme") { XCTAssertLessThan(white, 0.1) }
    }
}
