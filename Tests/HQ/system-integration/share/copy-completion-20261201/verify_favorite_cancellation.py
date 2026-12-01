#!/usr/bin/env python3
"""Actual source-method/genuine Swift Task cancellation control; not native acceptance."""
import argparse,datetime,hashlib,json,pathlib,subprocess
p=argparse.ArgumentParser()
p.add_argument("--source",required=True,type=pathlib.Path)
p.add_argument("--repository",required=True,type=pathlib.Path)
p.add_argument("--baseline",required=True)
p.add_argument("--output",required=True,type=pathlib.Path)
p.add_argument("--swiftc",required=True)
a=p.parse_args()
assert not a.output.exists(),"Reconcile existing control receipt; never overwrite or replay implicitly."
a.output.mkdir(parents=True)
source="Source/ChavrusaText/SystemIntegration/Share/Writes/MaktabahShareWriteSession.swift"
fixture=pathlib.Path(__file__).with_name("FavoriteCancellationFixtures.swift").read_text()
def extract(text,name):
    token="    func "+name+"() {"
    assert text.count(token)==1
    start=text.index(token);opening=text.index("{",start);depth=1;cursor=opening+1
    while depth:
        if text[cursor]=="{":depth+=1
        elif text[cursor]=="}":depth-=1
        cursor+=1
    return text[start:cursor]
def digest(b):return hashlib.sha256(b).hexdigest()
original=subprocess.run(["git","--git-dir="+str(a.repository),"show",a.baseline+":"+source],capture_output=True,check=True).stdout
candidate=(a.source/source).read_bytes()
record={"started_at":datetime.datetime.now(datetime.timezone.utc).isoformat(),"source":source,"baseline":a.baseline,
"fixture_sha256":digest(fixture.encode()),"scope":"Actual cancelPreparation and hostDidDisappear bodies, genuine Swift Task cancellation/continuations; explicit reader observer boundary. No Apple/SQLite/editor or NSItemProvider execution.","runs":[]}
for role,raw in [("baseline",original),("candidate",candidate)]:
    directory=a.output/role;directory.mkdir()
    methods=[extract(raw.decode(),name) for name in ["cancelPreparation","hostDidDisappear"]]
    generated=fixture.replace("__CANCEL_PREPARATION__",methods[0]).replace("__HOST_DID_DISAPPEAR__",methods[1])
    file=directory/"Control.swift";file.write_text(generated)
    command=[a.swiftc,"-swift-version","6","-parse-as-library",str(file),"-o",str(directory/"control")]
    compile=subprocess.run(command,capture_output=True,timeout=60)
    (directory/"compile.stdout").write_bytes(compile.stdout);(directory/"compile.stderr").write_bytes(compile.stderr)
    result={"role":role,"source_sha256":digest(raw),"methods_sha256":[digest(m.encode()) for m in methods],
            "fixture_sha256":digest(generated.encode()),"command":command,"compile_exit":compile.returncode}
    if compile.returncode==0:
        run=subprocess.run([str(directory/"control")],capture_output=True,timeout=15)
        (directory/"stdout.log").write_bytes(run.stdout);(directory/"stderr.log").write_bytes(run.stderr)
        result.update(exit=run.returncode,stdout=run.stdout.decode(),stdout_sha256=digest(run.stdout),stderr_sha256=digest(run.stderr))
    record["runs"].append(result)
baseline,candidate=record["runs"]
record["status"]="PASS_RED_GREEN" if (
    baseline["compile_exit"]==0 and baseline.get("exit")==1 and "FAIL pending favorite Task is cancelled" in baseline.get("stdout","")
    and "RESULT 5/6" in baseline.get("stdout","")
    and candidate["compile_exit"]==0 and candidate.get("exit")==0 and "RESULT 6/6" in candidate.get("stdout","")
) else "FAIL"
record["finished_at"]=datetime.datetime.now(datetime.timezone.utc).isoformat()
data=(json.dumps(record,indent=2)+"\n").encode();(a.output/"RESULT.json").write_bytes(data)
print(json.dumps({"status":record["status"],"receipt":str(a.output/"RESULT.json"),"sha256":digest(data),"runs":record["runs"]}))
raise SystemExit(0 if record["status"]=="PASS_RED_GREEN" else 1)
