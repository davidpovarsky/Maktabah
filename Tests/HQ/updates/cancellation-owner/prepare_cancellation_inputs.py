#!/usr/bin/env python3
"""Freeze complete callers + original adapter and explicit component boundaries."""
from pathlib import Path
import argparse, hashlib, json, subprocess, sys

BASE = "7fb6edf920506a163f27e6a94e6b95f9ef9f3c1f"
PRODUCT = [
 "Source/UI/iOS/Managers/BootstrapManager.swift",
 "Source/Otzaria/Features/Settings/OtzariaLibraryUpdateView.swift",
]
COMMON = [
 "Source/Otzaria/Bootstrap/OtzariaBootstrapAdapter.swift",
 "Source/Otzaria/Bootstrap/OtzariaDatabaseDownloadModels.swift",
 "Source/Otzaria/Bootstrap/OtzariaLibraryUpdatePolicy.swift",
]
EXCERPTS = [
 "Source/Core/Database/CoreDatabaseDownloader.swift",
 "Source/LibraryBackend/LibraryBackendModels.swift",
 "Source/LibraryBackend/BackendCoordinator.swift",
 "Source/Otzaria/Bootstrap/OtzariaDatabaseBootstrapService.swift",
]
APPEND = {
 PRODUCT[0]: "\n// Test-only read access; the complete original file above is unchanged.\n@MainActor extension iOSBootstrapManager {\n    var cancellationFixtureTask: Task<Void, Never>? { managedDownloadTask }\n}\n",
 PRODUCT[1]: "\n// Test-only read access; the complete original file above is unchanged.\n@MainActor extension OtzariaLibraryUpdateController {\n    var cancellationFixtureTask: Task<Void, Never>? { installTask }\n}\n",
}
def sha(data): return hashlib.sha256(data).hexdigest()
def block(text, marker):
 start=text.index(marker)
 brace=text.index("{",start); depth=1; end=brace+1
 while depth:
  depth += (text[end]=="{") - (text[end]=="}")
  end += 1
 return text[start:end]
def main():
 parser=argparse.ArgumentParser()
 parser.add_argument("--repo",required=True,type=Path)
 parser.add_argument("--output",required=True,type=Path)
 args=parser.parse_args()
 repo=args.repo.resolve(); out=args.output.resolve()
 out.mkdir(parents=True,exist_ok=False)
 source=Path(__file__).resolve().parent
 def original(path):return subprocess.check_output(["git","show",BASE+":"+path],cwd=repo)
 raw={p:original(p) for p in PRODUCT+COMMON+EXCERPTS}
 for p in COMMON:
  assert (repo/p).read_bytes()==raw[p], "Original adapter/model/policy changed: "+p
 bindings=[]
 for path,data in raw.items():
  target=out/"original-source"/path
  target.parent.mkdir(parents=True,exist_ok=True); target.write_bytes(data)
  bindings.append({"path":path,"base":BASE,"bytes":len(data),"sha256":sha(data)})
 progress=raw[EXCERPTS[0]].decode().split("struct CoreDownloadErrorPresentation: Equatable {",1)
 assert len(progress)==2
 state="struct CoreDownloadErrorPresentation: Equatable {"+progress[1]
 backend=block(raw[EXCERPTS[1]].decode(),"enum BackendID:")
 exclusive=block(raw[EXCERPTS[2]].decode(),"    func withExclusiveResourceUpdate<Result>(")
 preparation=block(raw[EXCERPTS[3]].decode(),"    struct Preparation: Sendable {")
 template=(source/"CancellationOwnerFixtures.swift.in").read_text()
 fixture=template.replace("    // @@ORIGINAL_PREPARATION@@",preparation).replace("    // @@ORIGINAL_EXCLUSIVE_UPDATE@@",exclusive)
 assert "@@ORIGINAL_" not in fixture
 common=out/"common"; common.mkdir()
 (common/"CancellationOwnerFixtures.swift").write_text(fixture)
 (common/"OriginalStateModels.swift").write_text("import Foundation\nimport SwiftUI\n\n"+backend+"\n\n"+state)
 (common/"CancellationOwnerControls.swift").write_bytes((source/"CancellationOwnerControls.swift").read_bytes())
 for p in COMMON: (common/Path(p).name).write_bytes(raw[p])
 sources={}
 for variant in ["baseline","candidate"]:
  d=out/variant;d.mkdir()
  sources[variant]=[]
  for p in PRODUCT:
   data=raw[p] if variant=="baseline" else (repo/p).read_bytes()
   (d/Path(p).name).write_bytes(data+APPEND[p].encode())
   bindings.append({"path":p,"variant":variant,"originalBytes":len(data),"originalSHA256":sha(data),
                    "testAppendBytes":len(APPEND[p].encode()),"compiledSHA256":sha(data+APPEND[p].encode())})
   sources[variant].append(str((d/Path(p).name).relative_to(out)))
  sources[variant]+=[str(p.relative_to(out)) for p in sorted(common.glob("*.swift"))]
 for name in ["run_cancellation_owner.py","CASES.json"]:
  (out/name).write_bytes((source/name).read_bytes())
 files=[]
 for p in sorted(out.rglob("*")):
  if p.is_file():files.append({"path":str(p.relative_to(out)),"bytes":p.stat().st_size,"sha256":sha(p.read_bytes())})
 packet={"schema":"otzaria-cancellation-owner-inputs/v1","base":BASE,
         "candidateCheckoutBaseAtPreparation":subprocess.check_output(["git","rev-parse","HEAD"],cwd=repo,text=True).strip(),
         "sourceBindings":bindings,"sources":sources,"files":files,
         "excerpts":[{"source":EXCERPTS[i],"sha256":sha(value.encode()),"bytes":len(value.encode())} for i,value in enumerate([state,backend,exclusive,preparation])],
         "scope":"Whole Bootstrap and Settings files, unchanged original adapter/models/policy; exact original Core progress/BackendID/exclusive-resource/Preparation declarations. Explicit network/storage/engine and remaining app-host ports. macOS SwiftUI/Observation compilation; no iOS navigation/UI, database, installer, native engine or full-app acceptance."}
 (out/"INPUTS.json").write_text(json.dumps(packet,indent=2)+"\n")
 print(json.dumps({"status":"PREPARED","output":str(out),"sourceFiles":len(files),"INPUTS_SHA256":sha((out/"INPUTS.json").read_bytes())}))
if __name__=="__main__":main()
