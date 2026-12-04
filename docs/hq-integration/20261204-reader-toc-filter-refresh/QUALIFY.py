import pathlib,json,hashlib,subprocess,tarfile,io,collections,time
c=json.loads("{\"base\":\"d4c7315653fb5b187c31e61616fa742146a156f1\",\"branch\":\"otz/completion-reader-toc-filter-refresh-20261204\",\"root\":\"/mnt/development/projects/agent-workspaces/Maktabah-otz-completion-reader-toc-filter-refresh-20261204\",\"ev\":\"/mnt/development/projects/evidence/otz-completion-reader-toc-filter-refresh-29cba681\",\"native\":\"/Users/m1/validation/otz-completion-reader-toc-filter-refresh-29cba681\",\"product\":\"Source/Features/Reader/macOS/SidebarVC.swift\",\"test\":\"Tests/HQ/reader/ReaderTOCFilterRefreshControls.py\",\"sourcePaths\":[\"Source/Features/Reader/macOS/SidebarVC.swift\",\"Source/Features/Reader/Protocols/SidebarDelegate.swift\",\"Source/Features/Reader/Models/TOCNode.swift\",\"Source/Features/Reader/Models/TOC.swift\",\"Source/LibraryBackend/LibraryBackendModels.swift\",\"Source/Core/TextProcessing/String+ArabicDigits.swift\",\"Source/UI/macOS/Add-On View/SearchField/DSFSearchField.swift\",\"Source/UI/macOS/ScrollView/RTLScrollView.swift\",\"Source/UI/macOS/Add-On View/BundledArabicTextField.swift\",\"Source/Core/Models/NotificationName.swift\",\"Source/Core/Configuration/AppLogger.swift\"],\"referencePaths\":[\"Source/Core/Configuration/ReusableFunc.swift\",\"Source/UI/macOS/Window/MainWindow.swift\",\"Source/Features/Reader/macOS/IbarotTextVC.swift\",\"Source/Features/Reader/macOS/ViewerSplitVC.swift\",\"Source/UI/macOS/SplitView/SplitVC.swift\",\"Source/Features/Library/macOS/LibraryVC.swift\",\"Source/Features/Reader/ViewModel/Extensions/Reader+Content.swift\",\"Source/Features/Reader/ViewModel/Extensions/Reader+macOS.swift\",\"Source/Features/Reader/ViewModel/BookTOCViewModel.swift\"],\"nib\":\"Source/UI/macOS/XIB/Base.lproj/SidebarVC.xib\",\"expectedBlobs\":{\"Source/Features/Reader/macOS/SidebarVC.swift\":\"2190ed8e2dd342be75219b6aec9cbdc6bb48e401\",\"Source/Features/Reader/Protocols/SidebarDelegate.swift\":\"ef8c5843c5bedaa149667c0f1780eef4930997ee\",\"Source/Features/Reader/Models/TOCNode.swift\":\"668ad222bef31e2c6cad0a87e6b92260c5cd44f4\",\"Source/Features/Reader/Models/TOC.swift\":\"142876f716f486643edb03e8c7cf46182bfe6a83\",\"Source/LibraryBackend/LibraryBackendModels.swift\":\"99449ab86273bbf6e9f128bf0f5e64f4bafd0821\",\"Source/Core/TextProcessing/String+ArabicDigits.swift\":\"5c5330f4b64a55e29a8d05ad200e1945653706d6\",\"Source/UI/macOS/Add-On View/SearchField/DSFSearchField.swift\":\"59317683e15359c5e65dad215c8fc5e238998b46\",\"Source/UI/macOS/ScrollView/RTLScrollView.swift\":\"39275a9e3809bba9ae61d9959ab7d334732eab84\",\"Source/UI/macOS/Add-On View/BundledArabicTextField.swift\":\"d7d960632c266a92fa1785d97a6cd2e1a4aaa54a\",\"Source/Core/Models/NotificationName.swift\":\"95bf37d9e804afcd8dd23e48e93534f07f4edd2d\",\"Source/Core/Configuration/AppLogger.swift\":\"64a597b7d900c8f2c7c80eadf7850f1dcece685f\",\"Source/Core/Configuration/ReusableFunc.swift\":\"90e00238d741449411c28b840df71b9202eea5aa\",\"Source/UI/macOS/Window/MainWindow.swift\":\"913a74e80dfc7db3fb6556a2fed5f523d5885087\",\"Source/Features/Reader/macOS/IbarotTextVC.swift\":\"a04ed7c989f2696a7cd9feba4bae4ed9fc44744b\",\"Source/Features/Reader/macOS/ViewerSplitVC.swift\":\"0b6cca29c3423158d78681117fd243b601b03db7\",\"Source/UI/macOS/SplitView/SplitVC.swift\":\"63d53acc53b46dcb0aa2ea78a836340586a29c7d\",\"Source/Features/Library/macOS/LibraryVC.swift\":\"87d82e80e93c1029a615770c00657dd1d9aec70a\",\"Source/Features/Reader/ViewModel/Extensions/Reader+Content.swift\":\"02200f3d9a20bfb880509dafecf8e5d83b3427c9\",\"Source/Features/Reader/ViewModel/Extensions/Reader+macOS.swift\":\"a1b2e1795d70a90f7e4db1c2de0293c51271f668\",\"Source/Features/Reader/ViewModel/BookTOCViewModel.swift\":\"93b4327a1b8cf22c65e369aac866894ec4678d33\",\"Source/UI/macOS/XIB/Base.lproj/SidebarVC.xib\":\"cd8a5f3f5c3c29f39aee533246127b2534b63576\",\"AGENTS.md\":\"03d462f7a9083b6bbf5b425521eb530864e6abdc\",\"PROJECT_AGENT_GUIDANCE.md\":\"77952126169991d431766f44b5d62ecd2567a189\",\"PROJECT_BOARD.md\":\"56bd8ff76f34919703531cf6e40f3b3719485ee2\",\"docs/architecture/UPSTREAM_INTEGRITY_POLICY.md\":\"8999f5329b0045f56f280c903f40a91e500fd36b\"}}")
r=pathlib.Path(c["root"]);e=pathlib.Path(c["ev"]);raw=e/"darwin-receipts"
def sh(b):return hashlib.sha256(b).hexdigest()
def blob(b):return hashlib.sha1(b"blob "+str(len(b)).encode()+bytes([0])+b).hexdigest()
def read(p):return json.loads(p.read_text())
idx=read(e/"RAW-EVIDENCE-INDEX.json")
archive=(e/"RAW-EVIDENCE.tar.gz").read_bytes();assert sh(archive)==idx["archive_sha256"]
index={x["path"]:x for x in idx["files"]};assert len(index)==115
for path,row in index.items():
 b=(raw/path).read_bytes();assert len(b)==row["bytes"] and sh(b)==row["sha256"],path
with tarfile.open(fileobj=io.BytesIO(archive),mode="r:gz") as tf:
 assert len(tf.getmembers())==len(index)
 for m in tf.getmembers():assert sh(tf.extractfile(m).read())==index[m.name]["sha256"]
runner=(r/c["test"]).read_bytes();assert sh(runner)=="75724ace716ae3a07a54442c70adf1f67857f5d0e30627db52467932f3d5a1ea"
ns={"__name__":"qualification_only"};exec(compile(runner,c["test"],"exec"),ns)
phases={}
sources=[];derived=[]
for phase in ["baseline01","candidate01"]:
 p=raw/phase;i=read(p/"INPUTS.json");v=read(p/"RESULT.json");cases=read(p/"CASES.json")
 assert read(p/"runtime.stdout")==cases
 assert v["checks"]==cases["checks"] and v["setups"]==cases["setups"] and v["setup_errors"]==cases["setupErrors"]
 assert len(cases["checks"])==85 and len(cases["setups"])==9 and not cases["setupErrors"]
 assert sum(x["passed"] for x in cases["checks"])==v["passed"]
 assert sum(not x["passed"] for x in cases["checks"])==v["failed"]
 assert all(x["passed"]==(x["actual"]==x["expected"]) for x in cases["checks"])
 assert len({(x["group"],x["name"]) for x in cases["checks"]})==85
 assert all(all(s["values"].values()) for s in cases["setups"])
 assert sum(len(s["values"]) for s in cases["setups"])==171
 assert cases["defaultsBefore"]==cases["defaultsAfter"]=={}
 for a in ["applicationBefore","applicationAfter"]:
  assert cases[a]=={"activationPolicy":1,"active":False,"keyWindow":False,"mainWindow":False,"visibleWindows":0}
 assert cases["bundleIdentifier"]==ns["BUNDLE_ID"]
 assert i["runner_sha256"]==sh(runner) and (p/"inputs"/pathlib.Path(c["test"]).name).read_bytes()==runner
 assert i["whole_original_sources"]==ns["SOURCES"] and i["unchanged_reference_inputs"]==ns["REFERENCES"]
 assert len(i["source_hashes"])==21
 staged={x["path"]:x for x in read(raw/(phase+"-STAGED.json"))["inputs"]}
 for path,row in i["source_hashes"].items():
  b=(p/"inputs"/path).read_bytes()
  assert sh(b)==row["sha256"]==staged[path]["sha256"] and len(b)==row["bytes"]
  expected=(r/path).read_bytes() if phase=="candidate01" and path==c["product"] else None
  if expected is not None:assert b==expected
  else:assert blob(b)==c["expectedBlobs"][path],path
  sources.append({"phase":phase,"path":path,"blob":blob(b),"sha256":sh(b),"bytes":len(b)})
 for path in ns["SOURCES"]:
  b=(p/"generated"/pathlib.Path(path).name).read_bytes()
  assert b==(p/"inputs"/path).read_bytes()
  assert sh(b)==i["generated_hashes"][pathlib.Path(path).name]
  derived.append({"phase":phase,"generated":pathlib.Path(path).name,"whole_original":path,"sha256":sh(b)})
 reuse=(p/"inputs"/ns["REFERENCES"][0]).read_text();window=(p/"inputs"/ns["REFERENCES"][1]).read_text()
 font=reuse[reuse.index("    static func bundledArabicFont("):reuse.index("    #if os(macOS)")].rstrip("\n")+"\n"
 setup=reuse[reuse.index("    static func setupSearchField("):reuse.index("    static func updateBuiltInRecents(")].rstrip("\n")+"\n"
 rtl=window[window.index("    static var rtl: Bool"):window.index("    override init(")].rstrip("\n")+"\n"
 members={"bundledArabicFont.swift":font,"setupSearchField.swift":setup,"rtl.swift":rtl}
 for name,body in members.items():
  assert (p/name).read_text()==body
  assert sh(body.encode())==i["member_hashes"][name]
 helper="import Cocoa\n@MainActor enum ReusableFunc {\n"+font+setup+"}\n@MainActor enum MainWindow {\n"+rtl+"}\n"
 for name,body,key in [("OriginalHelperMembers.swift",helper,"helper_sha256"),("UnusedApplicationPorts.swift",ns["PORTS"],"ports_sha256"),("Driver.swift",ns["DRIVER"],"driver_sha256")]:
  b=(p/"generated"/name).read_bytes();assert b==body.encode() and sh(b)==i[key]==i["generated_hashes"][name]
  derived.append({"phase":phase,"generated":name,"sha256":sh(b)})
 assert sh((p/"INPUTS.json").read_bytes())==v["inputs_sha256"]
 for name,digest in i["resource_hashes"].items():
  assert sh((p/"SidebarControls.app/Contents/Resources"/name).read_bytes())==digest
 assert sh((p/"SidebarControls.app/Contents/Info.plist").read_bytes())==i["bundle_plist_sha256"]
 for n in ["resource.stdout","resource.stderr","compile.stdout","compile.stderr"]:assert not (p/n).read_bytes(),n
 warning=(p/"runtime.stderr").read_text().splitlines()
 message="NSOutlineView Warning: Reentrant call to reloadData detected. This is not supported. (Break on reloadData to debug)."
 normalized=[{"line":n+1,"message":s.partition("] ")[2]} for n,s in enumerate(warning)]
 assert len(warning)==9 and all(s["message"]==message for s in normalized)
 wrap=read(raw/(phase+"-WRAPPER.json"));assert wrap["own_native_after"]==[]
 assert wrap["result_sha256"]==sh((p/"RESULT.json").read_bytes())
 assert v["resource_exit"]==v["compile_exit"]==0
 assert wrap["exit"]==v["runtime_exit"]==(1 if phase=="baseline01" else 0)
 assert read(raw/(phase+"-AFTER.json"))["own_native"]==[]
 assert read(raw/(phase+"-FIT.json"))["resource_fit"] is True
 phases[phase]={"passed":v["passed"],"failed":v["failed"],"checks":len(v["checks"]),"groups":dict(collections.Counter(x["group"] for x in v["checks"])),"setups":len(v["setups"]),"setup_predicates":171,"result_sha256":sh((p/"RESULT.json").read_bytes()),"inputs_sha256":sh((p/"INPUTS.json").read_bytes()),"cases_sha256":sh((p/"CASES.json").read_bytes()),"wrapper_sha256":sh((raw/(phase+"-WRAPPER.json")).read_bytes()),"resource_exit":v["resource_exit"],"compile_exit":v["compile_exit"],"runtime_exit":v["runtime_exit"],"wrapper_exit":wrap["exit"],"own_native_after":[],"runtime_stderr_sha256":sh((p/"runtime.stderr").read_bytes()),"warning_lines":normalized,"warnings_raw":warning}
a=read(raw/"baseline01/INPUTS.json");b=read(raw/"candidate01/INPUTS.json")
ac=read(raw/"baseline01/CASES.json")["checks"];bc=read(raw/"candidate01/CASES.json")["checks"]
assert [(x["group"],x["name"],x["expected"]) for x in ac]==[(x["group"],x["name"],x["expected"]) for x in bc]
assert (phases["baseline01"]["passed"],phases["baseline01"]["failed"])==(54,31)
assert (phases["candidate01"]["passed"],phases["candidate01"]["failed"])==(85,0)
stable=["runner_sha256","member_hashes","helper_sha256","ports_sha256","driver_sha256","compiler_sha256","ibtool_sha256","compiler_version","sdk_path","host","system","resource_hashes","bundle_plist_sha256","original_nib_search_actions","original_nib_autosave_names"]
assert all(a[k]==b[k] for k in stable)
changed=[k for k in a["source_hashes"] if a["source_hashes"][k]!=b["source_hashes"][k]]
assert changed==[c["product"]]
generated_changed=[k for k in a["generated_hashes"] if a["generated_hashes"][k]!=b["generated_hashes"][k]]
assert generated_changed==["SidebarVC.swift"]
def normalized_command(value,phase):return [x.replace(c["native"]+"/"+phase,c["native"]+"/PHASE").replace(c["native"]+"/source-"+phase,c["native"]+"/source-PHASE") for x in value]
for key in ["resource_command","compile_command","runtime_command"]:assert normalized_command(a[key],"baseline01")==normalized_command(b[key],"candidate01"),key
before=(raw/"baseline01/inputs"/c["product"]).read_bytes();after=(r/c["product"]).read_bytes()
addition=("        if isFiltering {\n            searchContents(searchField)\n            return\n        }\n").encode()
assert after.count(addition)==1 and after.replace(addition,b"",1)==before
out={"at":time.time(),"base":c["base"],"branch":c["branch"],"scope":"Original Sidebar active-query refresh via existing original action only","product":c["product"],"product_before_sha256":sh(before),"product_after_sha256":sh(after),"product_after_blob":blob(after),"product_delta":"+4 lines; exact inverse recovers all original bytes","whole_originals_per_phase":11,"source_reference_resource_inputs_per_phase":21,"unchanged_input_paths":20,"runner_sha256":sh(runner),"same_85_ordered_names_and_expected_values":True,"same_171_setup_predicates":True,"stable_metadata":{k:a[k] for k in stable},"phases":phases,"source_bindings":sources,"generated_reconstructions":derived,"compile_inputs_per_phase":14,"only_generated_delta":"Complete SidebarVC.swift original +4-line hook","archive":{"sha256":idx["archive_sha256"],"bytes":idx["archive_bytes"],"files":115,"all_unpacked_and_archive_bytes_verified":True},"runtime_warning_qualification":{"identical_message_and_positions":phases["baseline01"]["warning_lines"]==phases["candidate01"]["warning_lines"],"count_per_phase":9,"raw_prefixes_retained":True,"not_fixed_or_silenced":True,"no_stack_or_group_timestamp_attribution":True},"limits":["Complete original unmounted AppKit component and actual rows/actions/selection; not full App/native/device/foreground acceptance.","No original reader/provider/database operation or field editor/HID was run; unused application ports fail fast.","Unique fixture bundle; decoded original search recents autosave disabled before actions; original nib bytes unchanged and own defaults empty before/after.","Three original helper members in explicit containers, plus canonical macOS NSFont type alias.","The separate matched-parent/child duplicate semantics were neither changed nor claimed fixed.","Mac1 read-only fit failed before spawn; both actual qualified phases ran on the same Mac2. No rerun or cross-host performance claim."]}
dest=e/"PAIR-QUALIFICATION.json";assert not dest.exists();dest.write_text(json.dumps(out,ensure_ascii=False,indent=2)+chr(10))
print(json.dumps({"path":str(dest),"sha256":sh(dest.read_bytes()),"baseline":[54,31],"candidate":[85,0],"groups":9,"setup_predicates_each":171,"bound_snapshots":len(sources),"generated_exact":len(derived),"raw_files":115,"warnings_each":9,"product_sha256":sh(after),"product_blob":blob(after),"runner_sha256":sh(runner)}))
