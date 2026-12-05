import Foundation

/// Calls original manifest policy, original stream extractor, original native
/// compatibility/constructor. Only this explicitly owned test index is written.
@main
enum OtzariaNativeProductionPrepare {
    enum Failure: Error { case assertion(String) }
    static func require(_ ok: Bool, _ text: String) throws {
        guard ok else { throw Failure.assertion(text) }
    }
    static func main() throws {
        let args=CommandLine.arguments
        guard args.count == 7 else {
            throw Failure.assertion("usage: prepare manifest database-manifest database parts owned-index report")
        }
        let manifestURL=URL(fileURLWithPath:args[1])
        let installedURL=URL(fileURLWithPath:args[2])
        let databaseURL=URL(fileURLWithPath:args[3])
        let parts=URL(fileURLWithPath:args[4],isDirectory:true)
        let index=URL(fileURLWithPath:args[5],isDirectory:true)
        let fm=FileManager.default
        try require(index.path.hasPrefix("/Users/m1/validation/otz-final01-otzaria-integration-82e3b3e5/"), "Require owned validation root")
        try require(!fm.fileExists(atPath:index.path), "Refuse existing index")
        try require(try ZayitSearchArtifactValidation.digest(manifestURL) == "c10824ac3cc38514b64cb59e0c588c8b56d5d86ac3213bcd56bd75048cfb2b8b", "Original manifest bytes differ")
        let manifest=try JSONDecoder().decode(OtzariaSearchArtifactManifest.self,from:Data(contentsOf:manifestURL))
        let decoder=JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let installed=try decoder.decode(OtzariaDatabaseInstallationManifest.self,from:Data(contentsOf:installedURL))
        let bytes=(try fm.attributesOfItem(atPath:databaseURL.path)[.size] as! NSNumber).int64Value
        let build=try OtzariaSearchEngineBridge.buildInfo()
        try require(bytes == 4_355_063_808, "Require full original v40 database")
        try require(manifest.artifactIdentity == "f8fea8efcac5fc06b272a061b44f0e0ee66d16ae12f1e864f9510e437e929139", "Require original v40 artifact")
        try require(build.upstreamCommit == "d5d59d1269bdf87fb0a6901cf31941726a0c699b" && !build.semanticEnabled, "Require original lexical d5 build")
        try OtzariaSearchArtifactPolicy.validate(manifest,database:installed,databaseBytes:bytes,build:build)
        try fm.createDirectory(at:index,withIntermediateDirectories:true)
        let started=Date()
        var expanded:Int64=0
        var checkedParts:[[String:Any]]=[]
        for part in manifest.lexicalArtifact.parts {
            let input=parts.appendingPathComponent(part.assetName)
            let size=(try fm.attributesOfItem(atPath:input.path)[.size] as! NSNumber).int64Value
            try require(size == part.packagedBytes, "Part size differs: "+part.assetName)
            let digest=try ZayitSearchArtifactValidation.digest(input)
            try require(digest == part.sha256.lowercased(), "Part digest differs: "+part.assetName)
            try require(OtzariaSearchArtifactPolicy.validateSafeRelativePath(part.destinationPath), "Unsafe part destination")
            let destination=index.appendingPathComponent(part.destinationPath)
            try fm.createDirectory(at:destination.deletingLastPathComponent(),withIntermediateDirectories:true)
            expanded += try OtzariaZstdStreamExtractor().extractPart(archiveURL:input,outputURL:destination,expectedOffset:part.destinationOffset,expectedOutputBytes:part.uncompressedBytes) { _,_ in }
            checkedParts.append(["name":part.assetName,"bytes":size,"sha256":digest,"expanded":part.uncompressedBytes])
            print("original part \(checkedParts.count)/\(manifest.lexicalArtifact.parts.count) bytes=\(expanded)")
            fflush(stdout)
        }
        try require(expanded == manifest.lexicalArtifact.extractedBytes && expanded == 5_696_232_697, "Extracted byte count differs")
        // The original installer likewise checks compatibility before its
        // original writer-capable constructor. That constructor creates the
        // native schema sidecar; this driver never fabricates it.
        let before=try OtzariaSearchEngineBridge.checkCompatibility(indexURL:index)
        try require(before.compatible, "Original compatibility rejected extracted index")
        let engine=try OtzariaSearchEngineBridge(indexURL:index)
        let count:UInt64
        do { count=try engine.documentCount() }
        catch { engine.close(); throw error }
        engine.close()
        try require(count == 7_925_185 && count == manifest.lexicalArtifact.documentCount, "Opened document count differs")
        let after=try OtzariaSearchEngineBridge.checkCompatibility(indexURL:index)
        try require(after.compatible && after.status == "compatible", "Original constructor did not establish exact compatible metadata")
        let report:[String:Any]=[
            "status":"PREPARED_ORIGINAL_NATIVE_INDEX","source":"5a207a7daabf9fe69b1fa9fc657f30819540d450",
            "scope":"original policy/extractor/native-open preparation; not app installation/promotion",
            "parts":checkedParts,"expandedBytes":expanded,"documentCount":count,"seconds":Date().timeIntervalSince(started),
            "beforeCompatibility":try JSONSerialization.jsonObject(with:JSONEncoder().encode(before)),
            "afterCompatibility":try JSONSerialization.jsonObject(with:JSONEncoder().encode(after)),
            "buildInfo":try JSONSerialization.jsonObject(with:JSONEncoder().encode(build)),
            "index":index.path,"nativeIndexRebuilt":false,"applicationIdentityWritten":false,
            "nativeSchemaSidecar":"created only by original native constructor after its schema compatibility check"
        ]
        try JSONSerialization.data(withJSONObject:report,options:[.prettyPrinted,.sortedKeys]).write(to:URL(fileURLWithPath:args[6]))
        print("PREPARED_ORIGINAL_NATIVE_INDEX")
    }
}
