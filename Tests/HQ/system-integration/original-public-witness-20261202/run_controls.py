#!/usr/bin/env python3
"""Portable source controls for the independent original-public NativeTests witness.
Runs actual unchanged SQLite read/resolve functions, original mapper/window/model/
presentation code and the complete extracted readActionInputs body. Provider/UI
ownership objects are explicit fixtures; this is not Apple/native acceptance.
"""
import argparse, datetime, hashlib, json, pathlib, sqlite3, subprocess, textwrap
BASE="efccd32cbbb87e993f7e7d5d81ea61a7549016d2"
NATIVE="Maktabah-iOSNativeTests/SystemIntegrationRuntimeInputTests.swift"
SWIFTC="/mnt/development/tools/swift-6.4.3-RELEASE-ubuntu24.04/usr/bin/swiftc"
def sha(b): return hashlib.sha256(b).hexdigest()
def block(text, marker):
    start=text.index(marker); brace=text.index("{",start); level=0; i=brace
    while i < len(text):
        if text.startswith("//", i):
            end=text.find("\n",i);i=len(text) if end<0 else end+1;continue
        if text.startswith("/*",i):
            depth=1;i+=2
            while depth and i<len(text):
                if text.startswith("/*",i):depth+=1;i+=2
                elif text.startswith("*/",i):depth-=1;i+=2
                else:i+=1
            continue
        hashes=0
        while i+hashes<len(text) and text[i+hashes]=="#":hashes+=1
        quote=i+hashes
        if quote<len(text) and text[quote]=='"':
            triple=text.startswith('"""',quote);opening=3 if triple else 1
            closing=('" '*0)+('"""' if triple else '"')+("#"*hashes)
            i=quote+opening
            while i<len(text):
                if text.startswith(closing,i):i+=len(closing);break
                if hashes==0 and text[i]=="\\":i+=2
                else:i+=1
            continue
        level += (text[i]=="{")-(text[i]=="}")
        if level==0:return text[start:i+1]
        i+=1
    raise ValueError("Unterminated original block: "+marker)
def main():
    p=argparse.ArgumentParser();p.add_argument("--repo",required=True);p.add_argument("--output",required=True)
    p.add_argument("--roles",default="baseline,candidate");p.add_argument("--case");a=p.parse_args()
    repo=pathlib.Path(a.repo);out=pathlib.Path(a.output);out.mkdir(parents=True,exist_ok=False)
    sources={}
    def original(path):
        if path not in sources:
            sources[path]=subprocess.check_output(["git","-C",str(repo),"show",BASE+":"+path]).decode()
        return sources[path]
    models=original("Source/LibraryBackend/LibraryBackendModels.swift")
    sqlite=original("Source/Core/Database/SQLiteDatabase.swift")
    schema=original("Source/Otzaria/Data/OtzariaBookSchemaCompatibility.swift")
    bridge=original("Source/Otzaria/App/OtzariaAppContainer.swift")
    mapper=original("Source/Otzaria/Reading/OtzariaInspectorRelationshipsProvider.swift")
    declarations=[
      block(models,n) for n in ["enum BackendID:","enum TextPosition:","struct TextLocator:",
       "struct LibraryNavigationItem:","enum LibraryReadingUnitPolicy","struct LibraryWork:",
       "struct LibraryCatalogNode:","struct LibraryTOCNode:","struct TextVersionMetadata:",
       "struct LibraryTextSegment:","enum LibraryReaderTextMode:","enum LibraryPresentationPolicy",
       "struct LibraryTextLink:","struct LibraryRelatedSource:","struct LibraryTextSection:",
       "enum LibraryBackendError"]]
    declarations += ["extension String {\n"+block(models,"var readerPlainText:")+"\n}",
       original("Source/LibraryBackend/StudyLayout/Actions/LibraryStudyTextContext.swift"),
       original("Source/LibraryBackend/LibraryTextSectionWindow.swift"),
       original("Source/Features/Library/Models/BooksData.swift"),
       original("Source/Otzaria/Reading/OtzariaLineAnchor.swift"),
       original("Source/Otzaria/Reading/OtzariaReadingUnit.swift")]
    dbsource="\n".join([block(sqlite,n) for n in ["enum SQLiteError:","struct SQLiteRow","class SQLiteDatabase:"]])
    dbsource+="\nextension OpaquePointer {\n"+"\n".join(block(sqlite,n) for n in [
       "func columnString(","func columnBlob(","func columnRawBlob("])+"\n}\n"
    dbsource+="\n"+block(schema,"struct OtzariaBookSchemaProjection:")
    dbsource+="\nenum OtzariaBookSchemaCompatibility {\n"+block(schema,"static func projection(columns:")
    dbsource+="\n"+block(schema,"static func projection(in database: SQLiteDatabase")+"\n}\n"
    dbsource+="\nextension OtzariaMaktabahBridge {\n"+"\n".join(block(bridge,n) for n in [
       "func withDatabase<T>","func fetchBook(byId","func resolveBook(stableKey"])+"\n}\n"
    mappercode="enum OtzariaInspectorDocumentMapper {\n"+block(mapper,"static func section(")
    mappercode+="\n"+block(mapper,"private static func lineLocator(")+"\n}\n"
    normalizer=block(original("Source/Otzaria/Compatibility/OtzariaGenericBackendAdapter.swift"),
                     "func normalizedLocator(for input:")
    fixture=(pathlib.Path(__file__).parent/"OriginalPublicWitnessFixtures.swift").read_text()
    fixture=fixture.replace("/* ORIGINAL_NORMALIZER */",normalizer)
    dbpaths=[]
    for kind in ["ordinary","numeric-ambiguous","canonical-ambiguous","oversized"]:
        path=out/(kind+".sqlite");connection=sqlite3.connect(path)
        connection.executescript("""CREATE TABLE book(id INTEGER PRIMARY KEY,title TEXT,categoryId INTEGER,
          heShortDesc TEXT,orderIndex INTEGER,totalLines INTEGER,filePath TEXT);
          CREATE TABLE book_author(bookId INTEGER,authorId INTEGER);
          CREATE TABLE fixture_line(bookId INTEGER,lineIndex INTEGER,content TEXT);
          CREATE TABLE fixture_toc(bookId INTEGER,lineIndex INTEGER,title TEXT);
          CREATE TABLE fixture_link(sourceBookId INTEGER,targetBookId INTEGER,lineIndex INTEGER);""")
        for bid in range(1,9):
            key="/fixture/ספרים/volume-"+str(bid)+".txt"
            if kind=="numeric-ambiguous" and bid==8:key="book:1"
            if kind=="canonical-ambiguous" and bid==2:key="fixture/ספרים/volume-1.txt"
            if kind=="oversized" and bid==1:key="/fixture/"+("א"*1100)
            connection.execute("INSERT INTO book VALUES(?,?,?,?,?,?,?)",
                               (bid,"ספר "+str(bid),1,"תיאור",bid,10,key))
            for line in [0,5,7,9]:
                content="<b>בְּרֵאשִׁית</b>&nbsp;מקור "+str(bid)+":"+str(line)+" \u202bשלום\u202c &lt;מקור&gt;"
                connection.execute("INSERT INTO fixture_line VALUES(?,?,?)",(bid,line,content))
            connection.execute("INSERT INTO fixture_toc VALUES(?,?,?)",(bid,5,"תוכן מקורי"))
        for bid in [3,4,5]:connection.execute("INSERT INTO fixture_link VALUES(?,?,?)",(1,bid,0))
        connection.commit();connection.close();dbpaths.append(path)
    before={p.name:sha(p.read_bytes()) for p in dbpaths}
    module=out/"SQLite3";module.mkdir()
    (module/"module.modulemap").write_text('module SQLite3 [system] { header "/usr/include/sqlite3.h" link "sqlite3" export * }\n')
    results=[]
    for role in a.roles.split(","):
        native=original(NATIVE) if role=="baseline" else (repo/NATIVE).read_text()
        function=block(native,"private func readActionInputs(")
        outer_fence=block(native,"func requireOriginalSource()")
        has_parameter="requireOriginalSource: () throws -> Void" in function[:function.index("{")]
        capture="""let bridge = OtzariaMaktabahBridge.shared
        let selection = OtzariaDatabaseAccessController.shared.selectionObservation()
        let databaseGeneration = bridge.generationSnapshot()
        let profile = OtzariaDataProfileRegistry.activeIdentity
        let databasePath = bridge.databasePath
        """+outer_fence if has_parameter else ""
        invoke="""let catalogSHA256 = digest(try JSONEncoder().encode(coordinator.roots))
          coordinator.exportedCatalogSHA256 = catalogSHA256
          return try await readActionInputs(roots: coordinator.roots, work: work, segment: segment,
          bookID: bookID, backend: backend, coordinator: coordinator, generation: generation,
          catalogSHA256: catalogSHA256"""
        invoke+=", requireOriginalSource: requireOriginalSource)" if has_parameter else ")"
        harness="""@MainActor final class WitnessHarness {
          private enum Failure: Error { case unavailable(String) }
          """+function+"\n"+block(native,"private func require(")+"\n"+block(native,"private func object<")+"""
          private func digest(_ data: Data) -> String { portableSHA256(data) }
          func run(_ setup: Setup) async throws -> [String:Any] {
            let coordinator = setup.coordinator, work = setup.work, segment = setup.source
            let backend = coordinator.activeBackendID, generation = coordinator.generation
            let bookID: Int? = backend == .otzaria ? 1 : nil
            """+capture+"\n"+invoke+"\n}\n}\n"
        program="import Foundation\nimport SQLite3\nimport XCTest\n"+fixture.replace("/* ORIGINAL_COMPONENTS */",
          "\n".join(declarations)+"\n"+dbsource+"\n"+mappercode).replace("/* ORIGINAL_WITNESS */",harness)
        directory=out/role;directory.mkdir();swift=directory/"Control.swift";swift.write_text(program)
        binary=directory/"control"
        command=[SWIFTC,"-swift-version","6","-parse-as-library","-I",str(module),str(swift),"-o",str(binary)]
        compiled=subprocess.run(command,capture_output=True)
        (directory/"compile.stdout").write_bytes(compiled.stdout);(directory/"compile.stderr").write_bytes(compiled.stderr)
        record={"role":role,"sourceSHA256":sha(native.encode()),"readActionInputsSHA256":sha(function.encode()),
          "programSHA256":sha(program.encode()),"command":command,"compileExit":compiled.returncode}
        if compiled.returncode==0:
            process=subprocess.run([str(binary),str(out),role]+([a.case] if a.case else []),capture_output=True)
            (directory/"stdout.log").write_bytes(process.stdout);(directory/"stderr.log").write_bytes(process.stderr)
            record.update(exit=process.returncode,stdoutSHA256=sha(process.stdout),stderrSHA256=sha(process.stderr))
            lines=process.stdout.decode().splitlines()
            tagged=[v[len("CONTROL_RESULT "):] for v in lines if v.startswith("CONTROL_RESULT ")]
            if len(tagged)==1:record["result"]=json.loads(tagged[0])
        results.append(record)
    manifest={k:sha(v.encode()) for k,v in sources.items()}
    (out/"SOURCE-MANIFEST.json").write_text(json.dumps(manifest,indent=2,sort_keys=True)+"\n")
    after={p.name:sha(p.read_bytes()) for p in dbpaths}
    receipt={"finishedAt":datetime.datetime.now(datetime.timezone.utc).isoformat(),"base":BASE,
      "scope":"Complete extracted original/native witness logic with original read-only SQLite resolver, original mapper, strict Window and presentation/projection. Explicit provider/UI/source-owner fixtures. No Apple build or native execution.",
      "fixtureSHA256":sha(fixture.encode()),"caseFilter":a.case,"runs":results,"databaseBefore":before,"databaseAfter":after,
      "readOnlyFixtureBytesUnchanged":before==after,"sourceManifestSHA256":sha((out/"SOURCE-MANIFEST.json").read_bytes())}
    (out/"RESULT.json").write_text(json.dumps(receipt,indent=2,ensure_ascii=False)+"\n")
    print(json.dumps({"receipt":str(out/"RESULT.json"),"sha256":sha((out/"RESULT.json").read_bytes()),
      "runs":[{"role":x["role"],"compileExit":x["compileExit"],"exit":x.get("exit"),
               "result":x.get("result")} for x in results],"readOnly":before==after}))
    return 0 if before==after and all(r["compileExit"]==0 and
      (r.get("exit")==0 if r["role"]=="candidate" else r.get("exit")==1) for r in results) else 1
if __name__=="__main__":raise SystemExit(main())
