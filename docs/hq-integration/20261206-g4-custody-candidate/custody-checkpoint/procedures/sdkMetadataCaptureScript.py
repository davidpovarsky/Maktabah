import os,sys,pathlib,json,hashlib,ast,fcntl,argparse
os.nice(10);sys.dont_write_bytecode=True
b=pathlib.Path("/Users/m1/builds/otz-integration-sdk-82e3b3e5")
dist=b/"original-editor-producer/build/application50b-debug02-work/distribution"
o=b/"original-editor-cohort-review/debug-distribution-metadata-e4c21e0a-01"
o.mkdir(exist_ok=False)
sys.path.insert(0,"/Users/m1/.local/share/mac-storage");import mac_storage as s
s.init();plan=s.plan(argparse.Namespace(workspace=str(o),project="otzaria",profile="debug-sdk-readonly-metadata-custody",dependency_file=[]))
lk=(s.STATE/"locks"/plan["workspace_lock_key"]).open("a");fcntl.flock(lk,fcntl.LOCK_EX|fcntl.LOCK_NB)
peers=s.leases();growth=32*1024**2;free=s.free();peer=sum(int(x.get("estimate_incremental_bytes",0)) for x in peers)
assert free>=growth+peer+4*1024**3,("CAPACITY_HOLD",free,peer,growth)
lp=s.STATE/"leases"/(plan["job_key"]+".json")
lr={**plan,"state":"running","pid":os.getpid(),"started":s.utc(),"estimate_incremental_bytes":growth,"before_bytes":free,"ephemeral":False}
s.atomic(lp,lr)
result={"status":"RUNNING","source":str(dist),"lease":str(lp),"growth_budget_bytes":growth,"peer_bytes":peer,"free_before":free,"source_mutation":False}
def write(name,v):(o/name).write_text(json.dumps(v,indent=2,sort_keys=True)+"\n")
write("RESULT.json",result)
try:
 helper=b/"failed-export-sharing-20261206/metadata_observer_v2.py"
 original=helper.read_text()
 products=b/"original-editor-producer/Tools/OriginalEditor/framework_products.py"
 pbx=b/"original-editor-producer/Tools/OriginalEditor/pbx_source.py"
 def function(path,name):
  text=path.read_text();lines=text.splitlines(keepends=True)
  n=next(n for n in ast.parse(text).body if isinstance(n,ast.FunctionDef) and n.name==name)
  return "".join(lines[n.lineno-1:n.end_lineno])
 fn=function(products,"framework_extended_attributes");rq=function(pbx,"require")
 removed=['P=pathlib.Path("/Users/m1/builds/otz-integration-sdk-82e3b3e5/original-editor-producer")\n','sys.path.insert(0,str(P/"Tools/OriginalEditor"))\n','from framework_products import framework_extended_attributes\n']
 portable=original
 for text in removed:
  assert portable.count(text)==1;portable=portable.replace(text,"",1)
 portable=portable.replace("lib=ctypes.CDLL(None,use_errno=True)",rq+"\n"+fn+"\nlib=ctypes.CDLL(None,use_errno=True)",1)
 original_nodes={n.name:ast.dump(n,include_attributes=False) for n in ast.parse(original).body if isinstance(n,(ast.FunctionDef,ast.ClassDef))}
 portable_nodes={n.name:ast.dump(n,include_attributes=False) for n in ast.parse(portable).body if isinstance(n,(ast.FunctionDef,ast.ClassDef))}
 assert all(portable_nodes[k]==v for k,v in original_nodes.items())
 compile(portable,"metadata_observer_portable.py","exec")
 (o/"metadata_observer_portable.py").write_text(portable)
 (o/"metadata_observer_v2.original.py").write_text(original)
 sys.path.insert(0,str(helper.parent));from metadata_observer_v2 import snapshot,sha
 rows=snapshot(dist)
 expected=json.loads((b/"original-editor-cohort-review/debug-distribution-archive-qualification-e4c21e0a-02/FILE-INVENTORY.json").read_bytes())
 actual_files={k:v for k,v in rows.items() if v["kind"]=="file"}
 assert set(actual_files)=={x["path"] for x in expected}
 for old in expected:
  new=actual_files[old["path"]]
  assert all(new[k]==old[k] for k in ["bytes","sha256","inode","uid","gid","mode","mtime_ns","flags"]),old["path"]
 assert all(x["xattrs"]=={} and x["flags"]==0 for x in rows.values()),"Nonempty original attributes require separate exact restoration"
 assert all(x["nlink"]==1 for x in actual_files.values()),"Original hardlink needs explicit restoration"
 assert sha(dist/"QUALIFICATION.json")=="dd0a210540d3056170c30f07aa524012e5e906cad64ed98f1bc580ef9fd4198c"
 write("SOURCE-METADATA.json",{"source":str(dist),"observed_at":s.utc(),"files":rows,"restorable_metadata_excludes":["inode","allocated_bytes"]})
 (o/"FRAMEWORK-PAYLOAD.json").write_bytes((b/"original-editor-packet-host/build/original-editor-application50b-debug03/framework-distribution.json").read_bytes())
 adaptation={"original_metadata_helper_sha256":sha(helper),"original_products_helper_sha256":sha(products),"portable_helper_sha256":sha(o/"metadata_observer_portable.py"),"all_original_metadata_function_and_class_asts_unchanged":True,"changes":"Remove fixed SDK import path only; include exact original framework_extended_attributes and require functions; no original SDK helper or gate modified.","original_extended_attributes_function_sha256":hashlib.sha256(fn.encode()).hexdigest()}
 write("METADATA-HELPER-ADAPTATION.json",adaptation)
 result.update(status="READ_ONLY_FULL_METADATA_CAPTURE_PASS",files=len(actual_files),nodes=len(rows),logical_bytes=sum(v["bytes"] for v in actual_files.values()),source_metadata_sha256=sha(o/"SOURCE-METADATA.json"),acl_present_nodes=sum(v["acl"]["present"] for v in rows.values()),source_payload_matches_verified_original_zip=True,restoration_or_retirement_performed=False,original_qualification_sha256=sha(dist/"QUALIFICATION.json"))
except BaseException as e:
 result.update(status="FAIL",error=repr(e));raise
finally:
 result.update(finished=s.utc(),free_after=s.free());write("RESULT.json",result)
 lr.update(state="finished",finished=s.utc(),estimate_incremental_bytes=0,child_pid=None,exit_code=0 if result["status"]=="READ_ONLY_FULL_METADATA_CAPTURE_PASS" else 1);s.atomic(lp,lr)
print(json.dumps(result))
