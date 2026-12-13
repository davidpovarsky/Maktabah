import Foundation

/// Portable actual-source acceptance harness. Compile with the two original
/// source files StudyAnchor.swift and StudyShareContract.swift; no SDK stubs.
@main
struct StudyContractProbe {
    static func require(_ condition: @autoclosure () -> Bool, _ message: String) throws {
        if !condition() { throw NSError(domain: "StudyContractProbe", code: 1, userInfo: [NSLocalizedDescriptionKey: message]) }
    }
    static func main() throws {
        guard CommandLine.arguments.count == 2 else {
            throw NSError(domain: "StudyContractProbe", code: 2, userInfo: [NSLocalizedDescriptionKey: "Pass the shared vectors.json path"])
        }
        let data = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
        let fixture = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        let vectors = fixture["vectors"] as! [[String: Any]]
        var verdicts: [[String: Any]] = []
        var encoded: [[String: String]] = []
        var first: StudyShareEvent?
        for vector in vectors {
            let name = vector["name"] as! String
            let expected = vector["valid"] as! Bool
            let wire = (vector["json"] as! String).data(using: .utf8)!
            let event = StudyShareContract.decodeEvent(wire)
            let accepted = event != nil
            try require(accepted == expected, "Wire verdict mismatch: " + name)
            verdicts.append(["name": name, "accepted": accepted])
            if let event {
                if first == nil { first = event }
                guard let roundtrip = StudyShareContract.encode(event) else {
                    throw NSError(domain: "StudyContractProbe", code: 3)
                }
                try require(StudyShareContract.decodeEvent(roundtrip) == event, "Roundtrip mismatch: " + name)
                encoded.append(["name": name, "json": String(decoding: roundtrip, as: UTF8.self)])
            }
        }
        let base = first!
        func event(_ id: String, _ sequence: String, presenter: String? = nil, epoch: String = "1") -> StudyShareEvent {
            StudyShareEvent(eventID: id, roomID: base.roomID, presenterID: presenter ?? base.presenterID,
                            presenterEpoch: epoch, sequence: sequence, kind: .snapshot, anchor: base.anchor)
        }
        var state = StudyShareSyncState(roomID: base.roomID, localIdentity: "viewer",
                                        presenterID: base.presenterID, presenterEpoch: "1")!
        let late = state.receive(event("first", "9007199254740993"), authenticatedSenderID: base.presenterID)
        try require(late.accepted && !late.applied && state.visibleAnchor == nil, "Late join did not preserve follow opt-out")
        state.setFollowing(true)
        try require(state.visibleAnchor == base.anchor, "Return to presenter failed")
        let duplicate = state.receive(event("first", "9007199254740994"), authenticatedSenderID: base.presenterID)
        try require(!duplicate.accepted, "Duplicate event accepted")
        let stale = state.receive(event("older", "9007199254740992"), authenticatedSenderID: base.presenterID)
        try require(!stale.accepted, "Stale sequence accepted")
        let spoof = state.receive(event("future", "1", epoch: "2"), authenticatedSenderID: base.presenterID)
        try require(!spoof.accepted, "Peer epoch promoted presenter")
        state.setFollowing(false)
        try require(state.applyPresenterGrant(roomID: base.roomID, presenterID: "next", presenterEpoch: "2"),
                    "Authoritative presenter transfer failed")
        let next = state.receive(event("next-first", "0", presenter: "next", epoch: "2"), authenticatedSenderID: "next")
        try require(next.accepted && !next.applied && !state.following, "Presenter transfer overwrote private follow choice")
        var host = StudyShareSyncState(roomID: base.roomID, localIdentity: base.presenterID,
                                       presenterID: base.presenterID, presenterEpoch: "1")!
        try require(host.recordLocal(event("local", "1")).applied, "Local event failed")
        try require(!host.receive(event("local", "1"), authenticatedSenderID: base.presenterID).accepted, "Local echo accepted")
        let v1 = StudyAnchor(bookID: base.anchor.bookID, locationID: base.anchor.locationID, sequence: 1)
        let v1Wire = try JSONEncoder().encode(v1)
        try require(StudyAnchor.decode(v1Wire) == v1, "Original v1 roundtrip changed")
        try require(StudyShareContract.decodeEvent(v1Wire) == nil, "v1 silently promoted to v2")
        let output: [String: Any] = [
            "verdicts": verdicts, "encoded": encoded, "reducerCases": 9,
            "v1Roundtrip": true, "wireVectors": vectors.count, "acceptedVectors": encoded.count
        ]
        let result = try JSONSerialization.data(withJSONObject: output, options: [.sortedKeys])
        print(String(decoding: result, as: UTF8.self))
    }
}
