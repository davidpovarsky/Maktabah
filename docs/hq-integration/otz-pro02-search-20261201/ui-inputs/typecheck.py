#!/usr/bin/env python3
"""Typecheck exact changed SwiftUI row and AppKit methods with declared app shells."""
import argparse,hashlib,json,pathlib,subprocess,platform,sys
HERE=pathlib.Path(__file__).resolve().parent
SOURCE="Source/Features/Search/ViewModel/SearchHitResolver.swift"
ROW="Source/Features/Search/iOS/SearchResultsListView.swift"
MAC="Source/Features/Search/macOS/OptionSearchVC.swift"
def sha(data): return hashlib.sha256(data).hexdigest()
def section(text,start,end):
    assert text.count(start)==1 and text.count(end)==1
    return text[text.index(start):text.index(end)]
def stage(repo,out):
    repo,out=pathlib.Path(repo).resolve(),pathlib.Path(out).resolve()
    out.mkdir(parents=True,exist_ok=False)
    common=out/"common";common.mkdir()
    manifest={"scope":"Exact SwiftUI SearchResultRow + exact AppKit cell render/resolve methods; explicit enclosing app/model/text boundaries, not full application or UI execution","inputs":[]}
    def put(path,data,source,full=None,extraction=None):
        (out/path).parent.mkdir(parents=True,exist_ok=True)
        (out/path).write_bytes(data)
        manifest["inputs"].append({"staged":path,"source":source,"sha256":sha(data),"bytes":len(data),"full_source_sha256":sha(full if full is not None else data),"extraction":extraction})
    for source,name in [(SOURCE,"SearchHitResolver.swift"),("Source/Features/Search/Models/SearchResultItem.swift","SearchResultItem.swift"),("Source/Core/SearchEngine/SearchMode.swift","SearchMode.swift")]:
        put("common/"+name,(repo/source).read_bytes(),source)
    locator=(repo/"Source/LibraryBackend/LibraryBackendModels.swift").read_bytes()
    put("common/OriginalLocatorTypes.swift",locator[:locator.index(b"/// A canonical reader destination:")],"Source/LibraryBackend/LibraryBackendModels.swift",locator,"Exact prefix through TextLocator")
    put("common/Boundaries.swift",(HERE/"Boundaries.swift").read_bytes(),"Tests/HQ/otz-pro02-search-20261201/Boundaries.swift")
    original=(repo/ROW).read_bytes();text=original.decode()
    row=section(text,"struct SearchResultRow: View {","struct SearchResultContextPreview: View {")
    put("ios/OriginalSearchResultRow.swift",("import Foundation\nimport SwiftUI\n"+row).encode(),ROW,original,"Exact complete SearchResultRow plus imports")
    shell='''import SwiftUI
enum ReaderViewModel {
    static let kfgqpc: Font = .body
    static let kfgqpcTitle: Font = .headline
}
extension String { var containsArabicCharacters: Bool { false } }
'''
    put("ios/UIBoundaries.swift",shell.encode(),"Explicit typography/text-property boundaries")
    original=(repo/MAC).read_bytes();text=original.decode()
    cell=section(text,"    private final class CellTaskBox {","    private var cancellables")
    render=section(text,"    func tableView(\n        _ tableView: NSTableView,\n        viewFor tableColumn: NSTableColumn?,","    func tableView(_ tableView: NSTableView, sortDescriptorsDidChange")
    schedule=section(text,"    @inline(__always)\n    private func scheduleSnippetResolution","}\n\nextension OptionSearchVC: NSSearchFieldDelegate")
    header='''import AppKit
import Foundation
@MainActor final class SearchViewModelBoundary {
    var query = ""
    var searchMode: SearchMode = .phrase
    var nearDistance = 10
}
enum CellIViewIdentifier: String { case resultAndOutlineChild }
@MainActor final class OptionSearchVC: NSViewController {
    let tableView = NSTableView()
    let viewModel = SearchViewModelBoundary()
    var results: [SearchResultItem] = []
'''
    tail='''    private let cellTasks = NSMapTable<NSTableCellView, CellTaskBox>.weakToStrongObjects()
}
'''
    put("macos/OriginalOptionSearchHooks.swift",(header+cell+render+schedule+tail).encode(),MAC,original,"Exact CellTaskBox, tableView viewFor and scheduleSnippetResolution; explicit NSViewController shell")
    parser="Source/Core/SearchEngine/FtsQueryParser.swift"
    put("macos/FtsQueryParser.swift",(repo/parser).read_bytes(),parser)
    put("macos/TextBoundaries.swift",b"extension String {\n    func convertArabicIndicDigitsToASCII() -> String { self }\n    func stemArabicLight10() -> String { self }\n}\n","Explicit text dependencies of original FtsQueryParser")
    (out/"INPUTS.json").write_text(json.dumps(manifest,indent=2)+"\n")
    (out/"typecheck.py").write_bytes(pathlib.Path(__file__).read_bytes())
    print(json.dumps({"staged":str(out),"manifest_sha256":sha((out/"INPUTS.json").read_bytes())}))
def run(inputs,out):
    inputs,out=pathlib.Path(inputs).resolve(),pathlib.Path(out).resolve()
    out.mkdir(parents=True,exist_ok=False)
    manifest=json.loads((inputs/"INPUTS.json").read_text())
    for entry in manifest["inputs"]:
        b=(inputs/entry["staged"]).read_bytes()
        assert sha(b)==entry["sha256"] and len(b)==entry["bytes"]
    results={"scope":manifest["scope"],"manifest_sha256":sha((inputs/"INPUTS.json").read_bytes()),"runs":{}}
    for name,sdk,target in [("ios","iphonesimulator","arm64-apple-ios27.0-simulator"),("macos","macosx","arm64-apple-macos26.0")]:
        d=out/name;d.mkdir()
        sdkpath=subprocess.check_output(["xcrun","--sdk",sdk,"--show-sdk-path"],text=True).strip()
        compiler=subprocess.check_output(["xcrun","--sdk",sdk,"--find","swiftc"],text=True).strip()
        argv=[compiler,"-swift-version","6","-strict-concurrency=complete","-warnings-as-errors","-typecheck","-sdk",sdkpath,"-target",target,"-module-cache-path",str(d/"ModuleCache")]
        argv += [str(p) for p in sorted((inputs/"common").glob("*.swift"))]
        argv += [str(p) for p in sorted((inputs/name).glob("*.swift"))]
        p=subprocess.run(argv,capture_output=True,text=True,timeout=180)
        (d/"stdout.txt").write_text(p.stdout);(d/"stderr.txt").write_text(p.stderr)
        results["runs"][name]={"argv":argv,"exit":p.returncode}
        (out/"RESULT.json").write_text(json.dumps(results,indent=2)+"\n")
        print(json.dumps({"platform":name,"exit":p.returncode}))
    return 0 if all(r["exit"]==0 for r in results["runs"].values()) else 1
p=argparse.ArgumentParser();s=p.add_subparsers(dest="command",required=True)
a=s.add_parser("stage");a.add_argument("--repo",required=True);a.add_argument("--out",required=True)
a=s.add_parser("run");a.add_argument("--inputs",required=True);a.add_argument("--output",required=True)
a=p.parse_args()
if a.command=="stage":stage(a.repo,a.out)
else:sys.exit(run(a.inputs,a.output))
