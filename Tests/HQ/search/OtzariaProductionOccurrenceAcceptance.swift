import Foundation

/// The production occurrence probe preserves the request, bounds, original API
/// and lossless result projection of OtzariaPrebuiltSearchAcceptanceRunner.
/// Numeric results are observed native values, not an independent SQL oracle.
@main
enum OtzariaProductionOccurrenceAcceptance {
    enum Failure: Error { case assertion(String) }
    static func require(_ ok: Bool, _ text: String) throws {
        guard ok else { throw Failure.assertion(text) }
    }
    private struct ObservedOccurrence: Encodable {
        let occurrences: UInt64
        let matchingLiveDocuments: UInt64
        let proof: Proof
        let work: Work

        init(_ observed: OtzariaExactOccurrenceResult) {
            occurrences = observed.occurrences
            matchingLiveDocuments = observed.matchingLiveDocuments
            proof = Proof(observed.proof)
            work = Work(observed.work)
        }

        struct Segment: Encodable {
            let segmentId: String
            let deleteOpstamp: UInt64?

            init(_ observed: OtzariaExactOccurrenceResult.Segment) {
                segmentId = observed.segmentId
                deleteOpstamp = observed.deleteOpstamp
            }
        }

        struct Snapshot: Encodable {
            let generationId: UInt64
            let segments: [Segment]

            init(_ observed: OtzariaExactOccurrenceResult.Snapshot) {
                generationId = observed.generationId
                segments = observed.segments.map(Segment.init)
            }
        }

        struct Proof: Encodable {
            let requestToken: UInt64
            let countKind: String
            let exact: Bool
            let analyzedToken: String
            let requestedFacets: [String]
            let searcherGeneration: Snapshot
            let liveIndexDocuments: UInt64
            let indexSchemaVersion: UInt32
            let enginePackageVersion: String
            let engineCommit: String
            let originalUpstreamBase: String
            let engineRepository: String
            let engineBranch: String

            init(_ observed: OtzariaExactOccurrenceResult.Proof) {
                requestToken = observed.requestToken
                countKind = observed.countKind
                exact = observed.exact
                analyzedToken = observed.analyzedToken
                requestedFacets = observed.requestedFacets
                searcherGeneration = Snapshot(observed.searcherGeneration)
                liveIndexDocuments = observed.liveIndexDocuments
                indexSchemaVersion = observed.indexSchemaVersion
                enginePackageVersion = observed.enginePackageVersion
                engineCommit = observed.engineCommit
                originalUpstreamBase = observed.originalUpstreamBase
                engineRepository = observed.engineRepository
                engineBranch = observed.engineBranch
            }
        }

        struct Work: Encodable {
            let visitedCandidateDocuments: UInt64
            let inspectedPositions: UInt64
            let visitedSegments: UInt32

            init(_ observed: OtzariaExactOccurrenceResult.Work) {
                visitedCandidateDocuments = observed.visitedCandidateDocuments
                inspectedPositions = observed.inspectedPositions
                visitedSegments = observed.visitedSegments
            }
        }
    }


    static func main() async throws {
        let args=CommandLine.arguments
        guard args.count == 4 else {
            throw Failure.assertion("usage: occurrence owned-existing-index original-manifest report")
        }
        let manifest=try JSONSerialization.jsonObject(with:Data(contentsOf:URL(fileURLWithPath:args[2]))) as! [String:Any]
        guard let producer=manifest["lexicalEngine"] as? [String:Any],
              let artifact=manifest["lexicalArtifact"] as? [String:Any] else {
            throw Failure.assertion("Original manifest producer missing")
        }
        let build=try OtzariaSearchEngineBridge.buildInfo()
        try require(build.upstreamRepository == "davidpovarsky/otzaria_search_engine"
            && build.upstreamCommit == "d5d59d1269bdf87fb0a6901cf31941726a0c699b"
            && build.upstreamBranch == "codex/otzaria-exact-occurrences-20261120"
            && producer["repository"] as? String == build.upstreamRepository
            && producer["commit"] as? String == build.upstreamCommit,
            "Require original exact-d5 producer and consumer route")
        let source=try OtzariaExactOccurrenceSource(buildInfo:build,originalUpstreamBase:"265a14ea54f959a3e266d6e8acfa3a3b98101d68")
        let engine=try OtzariaSearchEngineBridge(existingIndexURL:URL(fileURLWithPath:args[1],isDirectory:true))
        defer { engine.close() }
        let documents=try engine.documentCount()
        try require(documents == 7_925_185 && (artifact["documentCount"] as? NSNumber)?.uint64Value == documents, "Require full v40 live corpus")
        var observed:[[String:Any]]=[]
        let started=Date()
        for query in ["בראשית","אברהם"] {
            let request=try OtzariaExactOccurrenceRequest(
                query:query,facets:["/"],bookIds:[],timeoutMs:60_000,
                limits:.init(maxCandidateDocuments:1_000_000,maxPositions:10_000_000,maxPositionsPerDocument:262_144,maxSegments:4_096))
            let result=try await engine.countExactTokenOccurrences(request:request,expectedSource:source)
            try require(result.proof.liveIndexDocuments == documents, "Original occurrence probe observed a different live corpus")
            try require(result.occurrences > 0 && result.matchingLiveDocuments > 0, "Known original production token unexpectedly empty")
            observed.append(["query":query,
                             "request":try JSONSerialization.jsonObject(with:JSONEncoder().encode(request)),
                             "result":try JSONSerialization.jsonObject(with:JSONEncoder().encode(ObservedOccurrence(result)))])
        }
        let report:[String:Any]=["status":"ORIGINAL_PRODUCTION_OCCURRENCE_PROBE_PASS","documentCount":documents,
            "seconds":Date().timeIntervalSince(started),"exactOccurrences":observed,
            "buildInfo":try JSONSerialization.jsonObject(with:JSONEncoder().encode(build)),
            "scope":"original bounded native production probe; independent full-SQL v40 scalar oracle NOT_RUN"]
        try JSONSerialization.data(withJSONObject:report,options:[.prettyPrinted,.sortedKeys]).write(to:URL(fileURLWithPath:args[3]))
        print("ORIGINAL_PRODUCTION_OCCURRENCE_PROBE_PASS")
    }
}
