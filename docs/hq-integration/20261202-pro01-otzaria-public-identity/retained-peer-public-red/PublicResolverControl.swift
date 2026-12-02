import Foundation
import OtzariaActionCore

@main struct PublicResolverControl {
    @MainActor static func main() async {
        OtzariaMaktabahBridge.shared.reset()
        let coordinator = BackendCoordinator()
        let facade = ActionBackendCoordinatorFacade(coordinator)
        let resolver = CatalogActionResolver(data: facade, state: facade)
        let invocation = Fixtures.invocation(coordinator)
        let name = "original_public_resolver_accepts_source_owned_catalog_identity"
        var row: [String: Any] = [
            "name": name, "expected": "unique source-owned fixture/מקור.txt, original line1182",
            "scope": "One actual original public CatalogActionResolver call with original facade/catalog bodies and explicit synthetic source/readiness boundaries; no database/provider/native execution",
            "original15Executed": false
        ]
        do {
            let result = try await resolver.resolveReference(
                .init(backend: .otzaria, text: "1|1182"), invocation: invocation)
            guard case .unique(let reference) = result, reference == Fixtures.reference() else {
                throw FixtureFailure("Original public resolver did not return the expected source identity: \(result)")
            }
            row["status"] = "PASS"
            row["actual"] = String(describing: result)
        } catch {
            row["status"] = "FAIL"
            row["actualError"] = String(describing: error)
        }
        row["originalIdentityLookupCalls"] = OtzariaMaktabahBridge.shared.calls.count
        print(String(decoding: try! JSONSerialization.data(withJSONObject: row, options: [.sortedKeys]), as: UTF8.self))
        if row["status"] as? String != "PASS" { exit(1) }
    }
}
