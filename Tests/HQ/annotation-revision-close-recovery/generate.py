#!/usr/bin/env python3
"""Generate exact production declarations with explicit external boundaries; no native run."""
from pathlib import Path
import argparse,hashlib,json,re,subprocess
ROOT=Path(__file__).resolve().parents[3]
PREFIX="Source/ChavrusaText/Annotations/LocalEditor/"
BASE="7972b2499ced3dc80b8339a8dba8ab280a6776a2"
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
              "boundary_sha256":sha(body),"shells_sha256":sha(shells.encode()),
              "controls_sha256":sha(controls),"inputs":{},"variants":{}}
    fileBodies=[]
    for variant in ["baseline","candidate"]:
        revision=git("show",BASE+":"+REVISION) if variant=="baseline" else (ROOT/REVISION).read_bytes()
        receive=git("show",BASE+":"+RECEIVE) if variant=="baseline" else (ROOT/RECEIVE).read_bytes()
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
    manifest["original_revision_file_byte_identical"]=True
    manifest["scope"]={"native_sdk_invoked":False,"swiftui_executed":False,"sqlite_executed":False,
        "real_owned_filesystem":True,"production_history_file_and_close_methods_byte_exact":True,
        "linked_completion":"explicit retained-closure failure/identity boundary; original SQLite body unchanged"}
    (out/"SOURCE-BINDINGS.json").write_text(json.dumps(manifest,indent=2,sort_keys=True)+"\n")
    print(json.dumps({"generated":str(out),"variants":{k:v["sha256"] for k,v in manifest["variants"].items()}}))
if __name__=="__main__":main()
