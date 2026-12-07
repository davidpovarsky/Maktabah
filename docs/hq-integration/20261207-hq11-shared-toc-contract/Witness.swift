import Foundation

func requireSharedTOCContract(_ locator: TextLocator) throws -> ReaderTOCStructureSelection {
    let selection = ReaderTOCStructureSelection(
        backend: locator.backend, workKey: locator.workKey, structureID: "original-structure"
    )
    let data = try JSONEncoder().encode(selection)
    return try JSONDecoder().decode(ReaderTOCStructureSelection.self, from: data)
}

@main
enum SharedTOCContractWitness {
    static func main() throws {
        let original = TextLocator(backend: .otzaria, workKey: "book:1", position: .legacyLine(0))
        let selection = try requireSharedTOCContract(original)
        precondition(selection.normalized(for: original) == selection)
        precondition(selection.normalized(for: nil) == nil)
        precondition(selection.normalized(for: TextLocator(backend: .sefaria, workKey: "book:1", position: .canonicalRef("book:1"))) == nil)
        precondition(selection.normalized(for: TextLocator(backend: .otzaria, workKey: "book:2", position: .legacyLine(0))) == nil)
        let payload = try JSONSerialization.jsonObject(with: JSONEncoder().encode(selection)) as! [String: String]
        precondition(payload == ["backend": "otzaria", "workKey": "book:1", "structureID": "original-structure"])
        print("PASS: shared TOC value Codable, exact legacy keys, provider/work normalization")
    }
}
