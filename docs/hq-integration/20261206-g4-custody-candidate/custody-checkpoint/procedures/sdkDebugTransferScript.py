import pathlib,subprocess,json,time,datetime
out=pathlib.Path("/mnt/development/projects/evidence/otz-resume-e4c21e0a/sdk-debug-custody-transfer-01");out.mkdir(parents=True,exist_ok=False)
base=["sudo","-n","-u","ubuntu","-H"]
ssh=base+["ssh","-T","-oBatchMode=yes","-oConnectTimeout=10"]
scp=base+["scp","-3","-B","-oBatchMode=yes","-oConnectTimeout=10"]
source="/Users/m1/builds/otz-integration-sdk-82e3b3e5"
dest="/Users/m1/builds/otz-sdk-debug-custody-e4c21e0a"
commands=[]
def run(name,args,stdin=None,timeout=300):
 start=time.time();p=subprocess.run(args,input=stdin,text=True,stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=timeout)
 (out/(name+".stdout")).write_text(p.stdout);(out/(name+".stderr")).write_text(p.stderr)
 commands.append({"name":name,"argv":args,"rc":p.returncode,"elapsed":time.time()-start})
 (out/"COMMANDS.json").write_text(json.dumps(commands,indent=2)+"\n")
 assert p.returncode==0,(name,p.returncode,p.stderr[-1000:])
 return p.stdout
probe='import pathlib,json; p=pathlib.Path("'+dest+'"); assert (p/"inputs").is_dir(); assert not (p/"inputs/framework.zip.partial").exists(); print((p/"RESULT.json").read_text())\n'
run("destination-owned-waiter",ssh+["scaleway-mac","exec /usr/bin/python3 -"],probe,45)
run("framework-transfer",scp+["scaleway-mac-2:"+source+"/original-editor-packet-host/build/original-editor-application50b-debug03/framework.zip","scaleway-mac:"+dest+"/inputs/framework.zip.partial"],timeout=600)
metadata=source+"/original-editor-cohort-review/debug-distribution-metadata-e4c21e0a-01/"
names=["SOURCE-METADATA.json","FRAMEWORK-PAYLOAD.json","METADATA-HELPER-ADAPTATION.json","metadata_observer_portable.py","metadata_observer_v2.original.py","RESULT.json"]
run("metadata-transfer",scp+["scaleway-mac-2:"+metadata+n for n in names]+["scaleway-mac:"+dest+"/inputs/"],timeout=180)
signal='import pathlib,json,datetime; p=pathlib.Path("'+dest+'"); f=p/"UPLOAD-COMPLETE.json"; assert not f.exists(); f.write_text(json.dumps({"transferred_at":datetime.datetime.now(datetime.timezone.utc).isoformat(),"source_host":"scaleway-mac-2","source_original_sdk_host_unchanged":True,"native_acceptance_transferred":False})); print("READY_SIGNALLED_FOR_INDEPENDENT_HASH_AND_METADATA_RESTORE")\n'
run("ready-signal",ssh+["scaleway-mac","exec /usr/bin/python3 -"],signal,45)
result={"status":"TRANSFER_COMPLETED_RESTORE_PENDING","source_host":"scaleway-mac-2","destination_host":"scaleway-mac","destination":dest,"framework_expected_sha256":"2aa4fc08a95fe10522dd743b285566f6f647fb06884728d486d9175106069be0","metadata_expected_sha256":"e9694a82af35d3ebbd7106add4f0d365398675ebcb060b5ea3865519950eee47","files":1+len(names),"source_mutation":False,"verification_owner_job":"job_03dae573980c","finished_at":datetime.datetime.now(datetime.timezone.utc).isoformat()}
(out/"RESULT.json").write_text(json.dumps(result,indent=2)+"\n");print(json.dumps(result))
