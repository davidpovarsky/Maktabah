#!/usr/bin/env python3
"""Generate exact production declarations with explicit external boundaries; no native run."""
from pathlib import Path
import argparse,hashlib,json,re,subprocess
ROOT=Path(__file__).resolve().parents[3]
PREFIX="Source/ChavrusaText/Annotations/LocalEditor/"
BASE="7972b2499ced3dc80b8339a8dba8ab280a6776a2"
DIRECTORY_ONLY="eacd5ad3d10c21c8b8ad6d53dd322f19c2a073cd"
REVISION=PREFIX+"AnnotationOriginalEditorRevision.swift"
RECEIVE=PREFIX+"AnnotationOriginalEditorReceive.swift"
HERE=Path(__file__).resolve().parent
def sha(b):return hashlib.sha256(b).hexdigest()
def block(text,token):
    start=text.index(token)
    brace=text.index("{",start);depth=1;end=brace+1
    while depth:
        if text[end]=="{":depth+=1
        elif text[end]=="}":depth-=1
        end+=1
    return text[start:end]+"\n"
def git(*args):return subprocess.check_output(["git","-C",str(ROOT),*args],timeout=90)
def main():
    ap=argparse.ArgumentParser();ap.add_argument("--output",type=Path,required=True);a=ap.parse_args()
    out=a.output.resolve();out.mkdir(parents=True,exist_ok=False)
    body=(HERE/"Boundary.swift").read_bytes();shells=(HERE/"Shells.swift.in").read_text()
    controls=(HERE/"RevisionCloseControls.swift").read_bytes()
    manifest={"base":BASE,"source_commit":git("rev-parse","HEAD").decode().strip(),
              "directory_only_source":DIRECTORY_ONLY,"boundary_sha256":sha(body),"shells_sha256":sha(shells.encode()),
              "controls_sha256":sha(controls),"inputs":{},"variants":{}}
    fileBodies=[]
    for variant in ["directory_only","candidate"]:
        revision=git("show",DIRECTORY_ONLY+":"+REVISION) if variant=="directory_only" else (ROOT/REVISION).read_bytes()
        receive=git("show",DIRECTORY_ONLY+":"+RECEIVE) if variant=="directory_only" else (ROOT/RECEIVE).read_bytes()
        rev=revision.decode();ui=receive.decode()
        manifest["inputs"][variant]={REVISION:{"sha256":sha(revision),"bytes":len(revision)},
                                    RECEIVE:{"sha256":sha(receive),"bytes":len(receive)}}
        declarations={
          "error":block(rev,"enum AnnotationOriginalEditorRevisionError"),
          "outcome":block(rev,"struct AnnotationOriginalEditorRevisionOutcome"),
          "history":block(rev,"@MainActor\nfinal class AnnotationOriginalEditorRevisionHistory"),
          "file":block(rev,"enum AnnotationOriginalEditorRevisionFile"),
          "drain":block(rev,"    func drainAdmittedOutcome("),
          "close":block(ui,"    func close(retrying:"),
          "stage":re.search(r"    enum Stage \{[^\n]+\}",ui).group(0),
          "can_close":re.search(r"    var canClose: Bool \{[^\n]+\}",ui).group(0),
        }
        fileBodies.append(declarations["file"])
        shell=shells.replace("__DRAIN__",declarations["drain"]).replace("__STAGE__",declarations["stage"])
        shell=shell.replace("__CAN_CLOSE__",declarations["can_close"]).replace("__CLOSE__",declarations["close"])
        call="    return try await history.recordedOutcomeIfDrained(retrying: true)\n" if variant=="candidate" else \
             "    return try await history.recordedOutcomeIfDrained()\n"
        shell=shell.replace("__DIRECT_RETRY__",call)
        pieces=[body.decode(),declarations["error"],declarations["outcome"],declarations["history"],
                declarations["file"],shell,controls.decode()]
        generated="\n\n".join(pieces).encode()
        path=out/(variant+".swift");path.write_bytes(generated)
        manifest["variants"][variant]={"path":str(path),"sha256":sha(generated),"bytes":len(generated),
            "declarations":{k:{"sha256":sha(v.encode()),"bytes":len(v.encode())} for k,v in declarations.items()},
            "direct_retry_boundary":call.strip()}
    assert fileBodies[0]==fileBodies[1],"Original file guards changed"
    manifest["directory_repair_file_identical_between_variants"]=True
    original=git("show",BASE+":"+REVISION).decode()
    directory=git("show",DIRECTORY_ONLY+":"+REVISION).decode()
    assert block(original,"@MainActor\nfinal class AnnotationOriginalEditorRevisionHistory")==block(directory,"@MainActor\nfinal class AnnotationOriginalEditorRevisionHistory"),"Directory-only source changed history"
    assert block(original,"    private static func requireDirectory(")==block(directory,"    private static func requireDirectory("),"Original type/symlink guard changed"
    manifest["original_requireDirectory_byte_identical"]=True
    manifest["directory_only_original_history_byte_identical"]=True
    controls2=(HERE/"DirectoryGuardControls.swift").read_bytes()
    candidate=(out/"candidate.swift").read_text()
    prefix=candidate.split("struct CheckFailure: Error, CustomStringConvertible {")[0]
    guards=(prefix+controls2.decode()).encode()
    (out/"directory-guards.swift").write_bytes(guards)
    manifest["directory_guards"]={"sha256":sha(guards),"controls_sha256":sha(controls2),"cases":4}
    manifest["original_base_inputs"]={REVISION:sha(git("show",BASE+":"+REVISION)),RECEIVE:sha(git("show",BASE+":"+RECEIVE))}
    manifest["scope"]={"native_sdk_invoked":False,"swiftui_executed":False,"sqlite_executed":False,
        "real_owned_filesystem":True,"production_history_file_and_close_methods_byte_exact":True,
        "linked_completion":"explicit retained-closure failure/identity boundary; original SQLite body unchanged"}
    (out/"SOURCE-BINDINGS.json").write_text(json.dumps(manifest,indent=2,sort_keys=True)+"\n")
    print(json.dumps({"generated":str(out),"variants":{k:v["sha256"] for k,v in manifest["variants"].items()}}))
if __name__=="__main__":main()
