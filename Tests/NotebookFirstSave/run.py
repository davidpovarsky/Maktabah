#!/usr/bin/env python3
"""Focused consumer test. Exact Notebook value sources; explicit host/DB/UI doubles.
This is not a replacement SDK build and cannot qualify original SQLite, UIKit or
cross-application acceptance. Repeated checks require a changed failed input.
"""
import argparse, hashlib, json, pathlib, subprocess, time
parser = argparse.ArgumentParser()
parser.add_argument("--source-root", required=True, type=pathlib.Path)
parser.add_argument("--notebook-root", required=True, type=pathlib.Path)
parser.add_argument("--notebook-ref", default="8448fddc7cd0ad37c0f37b54ecaf197460b248f8")
parser.add_argument("--swiftc", required=True)
parser.add_argument("--output", required=True, type=pathlib.Path)
parser.add_argument("--module-cache", type=pathlib.Path)
args = parser.parse_args()
args.output.mkdir(parents=True, exist_ok=False)
sha = lambda data: hashlib.sha256(data).hexdigest()
inputs = {}
def source(path):
    data = (args.source_root/path).read_bytes()
    inputs[path] = {"sha256":sha(data),"bytes":len(data)}
    return data.decode()
def original(path):
    data = subprocess.check_output(["git", "-c", "safe.directory="+str(args.notebook_root),
        "show", args.notebook_ref+":"+path], cwd=args.notebook_root)
    inputs["notebook:"+path]={"sha256":sha(data),"bytes":len(data)}
    return data.decode()
storage_path = "Source/ChavrusaText/Annotations/UnifiedEditors/Notebook/NotebookAnnotationStorage.swift"
storage = source(storage_path)
common = storage[storage.index("@MainActor\nprotocol NotebookAnnotationEditorStorage"):storage.index("/// Narrow ports mirror")]
delivery = storage[storage.index("enum NotebookAnnotationDeliveryError"):storage.index("/// One original Notebook session")]
adapter = storage[storage.index("// MARK: - Original unsaved draft / atomic first Save"):storage.rindex("#endif")]
needle = "extension AnnotationFirstSaveSession: NotebookAnnotationCreationSession {}\n"
assert adapter.count(needle) == 1
adapter = adapter.replace(needle, "")
(args.output/"Consumer.swift").write_text("import Foundation\n"+common+delivery+adapter)
models = source("Source/ChavrusaText/Annotations/LocalEditor/AnnotationLocalEditorModels.swift")
body_format = models[models.index("struct AnnotationLocalEditorBodyFormat"):models.index("struct AnnotationLocalEditorSnapshot")]
(args.output/"BodyFormat.swift").write_text("import Foundation\n"+body_format)
projection = source("Source/ChavrusaText/Annotations/UnifiedEditors/Notebook/NotebookAnnotationProjection.swift")
assert projection.startswith("#if os(iOS)") and projection.endswith("#endif\n")
projection = projection.split("\n",1)[1][:-len("#endif\n")].replace("import NotebookKit\n","")
(args.output/"Projection.swift").write_text(projection)
entry = source("Source/ChavrusaText/Annotations/LocalEditor/AnnotationOriginalEditorProductionUI.swift")
entry = entry[entry.index("struct AnnotationOriginalEditorEntryDraft"):entry.index("private enum AnnotationOriginalEditorUIError")]
(args.output/"QuickDraft.swift").write_text("import Foundation\n"+entry)
for name, path in [
    ("NotebookEditorStorage.swift", "Packages/NotebookKit/Sources/NotebookKit/EditorSDK/NotebookEditorStorage.swift"),
    ("NotebookEditorDraft.swift", "Packages/NotebookKit/Sources/NotebookKit/EditorSDK/NotebookEditorDraft.swift"),
    ("NoteSyntax.swift", "Packages/NotebookKit/Sources/NotebookKit/Markdown/NoteSyntax.swift")]:
    (args.output/name).write_text(original(path))
fixture = source("Tests/NotebookFirstSave/FirstSaveConsumerCases.swift")
(args.output/"FirstSaveConsumerCases.swift").write_text(fixture)
manifest = {"sourceHead":subprocess.check_output(["git","rev-parse","HEAD"],cwd=args.source_root,text=True).strip(),
    "notebookRef":args.notebook_ref,
    "notebookTree":subprocess.check_output(["git","-c","safe.directory="+str(args.notebook_root),"rev-parse",args.notebook_ref+"^{tree}"],cwd=args.notebook_root,text=True).strip(),
    "inputs":inputs,"productionConsumerSectionSHA256":sha(adapter.encode()),
    "quickDraftSectionSHA256":sha(entry.encode()),
    "transformations":["Exact first-Save class and port; only production owner conformance removed for the explicit fixture",
        "Exact production projection after platform/import guard removal",
        "Exact quick-draft struct with explicit UIColor boundary double",
        "Whole original Notebook contract/draft/syntax files without changes"],
    "originalSQLite": "NOT_RUN","originalUIKit":"NOT_RUN","threeApps":"NOT_RUN"}
(args.output/"INPUTS.json").write_text(json.dumps(manifest,indent=2)+"\n")
version = subprocess.run([args.swiftc, "--version"], text=True, capture_output=True)
(args.output/"toolchain.log").write_text(version.stdout+version.stderr)
command = [args.swiftc,"-swift-version","6","-parse-as-library","-module-cache-path",str(args.module_cache or args.output/"module-cache"),
    *map(str,sorted(args.output.glob("*.swift"))),"-o",str(args.output/"consumer-cases")]
start=time.time()
compiled=subprocess.run(command,text=True,capture_output=True)
(args.output/"compile.log").write_text(compiled.stdout+compiled.stderr)
result={"compileCommand":command,"compileExit":compiled.returncode,"startedAt":start,"elapsedSeconds":time.time()-start}
if compiled.returncode==0:
    ran=subprocess.run([str(args.output/"consumer-cases")],text=True,capture_output=True)
    (args.output/"cases.log").write_text(ran.stdout+ran.stderr)
    result.update({"executionExit":ran.returncode,"passed":ran.stdout.count("\nPASS ")+(1 if ran.stdout.startswith("PASS ") else 0),
        "failed":ran.stdout.count("\nFAIL ")+(1 if ran.stdout.startswith("FAIL ") else 0)})
    print(ran.stdout)
else:
    print(compiled.stdout+compiled.stderr)
result["sourceInputsUnchanged"]=all(sha((args.source_root/p).read_bytes())==v["sha256"] for p,v in inputs.items() if not p.startswith("notebook:"))
for p in sorted(args.output.glob("*.log")):
    result[p.name]={"sha256":sha(p.read_bytes()),"bytes":p.stat().st_size}
(args.output/"RESULT.json").write_text(json.dumps(result,indent=2)+"\n")
print(json.dumps(result,indent=2))
raise SystemExit(compiled.returncode or result.get("executionExit",1))
