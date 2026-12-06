#!/usr/bin/env python3
"""New macOS restore-refusal delta; preserve prior valid-route evidence without replay."""
from pathlib import Path
import argparse, datetime, hashlib, json, os, platform, subprocess, tarfile, time, uuid

BASE = "f751b9ad09e3ad338f26aca6f5515fe3ff91c980"
MAC = "Source/Features/Reader/ViewModel/Extensions/Reader+macOS.swift"
FIXTURE = "Tests/HQ/reader/TOCStructureRestoreRefusalTests.swift"
DRIVER = "Tests/HQ/reader/TOCStructureRestoreRefusalControls.py"
PREVIOUS_FIXTURE = "Tests/HQ/reader/TOCStructureRestorationTests.swift"
PREVIOUS_DRIVER = "Tests/HQ/reader/TOCStructureRestorationControls.py"
DOC = "docs/hq-integration/20261206-reader-toc-restoration"
ARCHIVE_SHA = "94f307fd387f398361d3af150f8c6e27697f50c9d76af6781f2df2eabe862a7a"
PREP_SHA = "f4e2e662d2e3e14a1edb40a973da96fe64ec8b0ec778da0eee22fcc1a2a6c72b"
RESULT_SHA = "2f2337068b539eae63e3c1585b81a82492bc894499fce982ddfd2e58638d53a9"
def sha(b): return hashlib.sha256(b).hexdigest()
def witness(b): return {"bytes":len(b),"sha256":sha(b)}
def require(v,m):
    if not v: raise RuntimeError(m)
def now(): return datetime.datetime.now(datetime.timezone.utc).isoformat()
def write(p,v):
    p.parent.mkdir(parents=True,exist_ok=True)
    p.write_text(json.dumps(v,ensure_ascii=False,indent=2,sort_keys=True)+"\n")
def member(s,marker):
    require(s.count(marker)==1,"Original declaration not unique: "+marker)
    a=s.index(marker); opening=s.index("{",a); depth=0
    for i in range(opening,len(s)):
        if s[i]=="{":depth+=1
        elif s[i]=="}":
            depth-=1
            if depth==0:return s[a:i+1]
    raise RuntimeError("Unclosed original declaration")
def prepare(args):
    root,out=args.repo.resolve(),args.output.resolve()
    require(not out.exists(),"Use a new owned packet")
    def git(*a):return subprocess.check_output(["git","-C",str(root),*a])
    head=git("rev-parse","HEAD").decode().strip()
    require(not git("status","--porcelain").strip(),"Require exact clean source")
    archive=(root/DOC/"RAW-EVIDENCE.tgz").read_bytes()
    require(sha(archive)==ARCHIVE_SHA,"Original complete archived proof changed")
    prior_mac=git("show",BASE+":"+MAC).decode(); current_mac=git("show",head+":"+MAC).decode()
    content=member(prior_mac,"    func beginMacBackendContent(")
    require(content==member(current_mac,"    func beginMacBackendContent("),"Original content admission changed")
    guard=content[content.index("        guard let work = book.backendLocator,"):content.index("        currentBook = book")]
    require(guard.count("return nil")==1 and "locator.map(" in guard,"Only original pre-adoption return")
    require(content[:content.index("        guard let work")].count("return")==0,"Unexpected pre-adoption return")
    copied=guard.replace("locator.map(","state.currentLocator.map(")
    old_restore=member(prior_mac,"    func beginMacBackendRestore(")
    new_restore=member(current_mac,"    func beginMacBackendRestore(")
    require(new_restore.count(copied)==1 and new_restore.replace(copied,"")==old_restore,"Only exact copied pre-adoption guard may change")
    require(current_mac.replace(new_restore,old_restore)==prior_mac,"Unrelated macOS source changed")
    legacy=member(prior_mac,"    func restore(from state:")
    require(legacy==member(current_mac,"    func restore(from state:"),"Legacy restore changed")
    out.mkdir(parents=True); generated={}; bound={}
    import io
    with tarfile.open(fileobj=io.BytesIO(archive),mode="r:gz") as t:
        old_prep_raw=t.extractfile("native03/packet/PREPARATION.json").read()
        require(sha(old_prep_raw)==PREP_SHA,"Original source preparation changed")
        prior=json.loads(old_prep_raw)
        for path,old in prior["boundInputs"].items():
            b=git("show",head+":"+path)
            if path!=MAC:require(witness(b)=={k:old[k] for k in ("bytes","sha256")},"Unrelated source changed: "+path)
            else:require(b.decode()==current_mac,"Current original macOS source")
            bound[path]=witness(b)
        fixture=git("show",head+":"+FIXTURE)
        previous_fixture=git("show",BASE+":"+PREVIOUS_FIXTURE)
        require(git("show",head+":"+PREVIOUS_FIXTURE)==previous_fixture,"Prior valid-route assertions changed")
        for path in [MAC,FIXTURE,DRIVER,PREVIOUS_FIXTURE,PREVIOUS_DRIVER]:
            p=out/"source"/path;p.parent.mkdir(parents=True,exist_ok=True)
            b=git("show",head+":"+path);p.write_bytes(b);bound[path]=witness(b)
        (out/"source"/"PREVIOUS-MAC.swift").write_text(prior_mac)
        for variant in ("baseline","candidate"):
            folder=out/"inputs"/variant;folder.mkdir(parents=True)
            generated[variant]={}
            for name,meta in prior["generated"]["candidate"].items():
                raw=t.extractfile("native03/packet/inputs/candidate/"+name).read()
                require(witness(raw)=={k:meta[k] for k in ("bytes","sha256")},"Retained prepared unit changed: "+name)
                if name=="Controls.swift":raw=fixture
                elif name=="ReaderRestorationBoundary.swift":
                    text=raw.decode()
                    require(text.count(old_restore)==1,"Exact source-extracted original restore")
                    if variant=="candidate":text=text.replace(old_restore,new_restore)
                    raw=text.encode()
                (folder/name).write_bytes(raw)
                generated[variant][name]=witness(raw)
            require(len(generated[variant])==43,"Complete unchanged original source closure")
        for source,name in [
            ("native03/native03/RESULT.json","PREVIOUS-RESULT.json"),
            ("native03/native03/SOURCE-BOUND-REUSE.json","PREVIOUS-SOURCE-BOUND-REUSE.json"),
            ("native03/native03/baseline/SOURCE-SCOPED-COVERAGE.json","PREVIOUS-COVERAGE-baseline.json"),
            ("native03/native03/candidate/SOURCE-SCOPED-COVERAGE.json","PREVIOUS-COVERAGE-candidate.json")]:
            (out/name).write_bytes(t.extractfile(source).read())
    old_result=json.loads((out/"PREVIOUS-RESULT.json").read_text())
    require(sha((out/"PREVIOUS-RESULT.json").read_bytes())==RESULT_SHA and old_result["status"]=="PASS","Original valid-route result changed")
    require(old_result["variants"]["candidate"]["freshChecks"]=={"failed":0,"passed":21,"total":21},"Original21 scope changed")
    require(old_result["variants"]["candidate"]["retainedUnaffectedChecks"]=={"failed":0,"passed":270},"Original270 scope changed")
    reuse={"originalResultSHA256":RESULT_SHA,"originalArchiveSHA256":ARCHIVE_SHA,
        "originalSource":old_result["sourceHead"],"validRouteFresh21RetainedWithoutReplay":True,
        "unaffected270RetainedWithoutReplay":True,"originalFailed02RemainsFailed":True,
        "noSingle384FreshRunClaimed":True,"originalValidFixture":witness(previous_fixture),
        "sourceDelta":witness(copied.encode()),"sourceQualification":
        "Only the exact existing pre-adoption nil-backend/optional-locator predicate moves ahead of seeding in restore; all original valid-route inputs already satisfy that same predicate. Original content entry, legacy restore, provider/state/TOC implementations and prior predicates are byte-identical."}
    write(out/"PRIOR-VALID-EVIDENCE-REUSE.json",reuse)
    prep={"schema":1,"preparedAt":now(),"sourceHead":head,"baseline":BASE,
        "toolchain":old_result["toolchain"],"boundInputs":bound,"generated":generated,
        "guardBinding":{"original":witness(guard.encode()),"copied":witness(copied.encode()),
            "substitution":"locator.map( -> state.currentLocator.map(",
            "beforeAdoptionReturns":1,"contentMethod":witness(content.encode()),"legacyRestore":witness(legacy.encode())},
        "priorEvidence":reuse,"scope":"New original macOS restore-refusal host component only; original43-unit closure, controlled UI/provider boundaries; no mounted UI/app/Study22.",
        "packetFiles":{str(p.relative_to(out)):witness(p.read_bytes()) for p in out.rglob("*") if p.is_file()},
        "nativeExecuted":False}
    write(out/"PREPARATION.json",prep)
    print(json.dumps({"source":head,"preparationSHA256":sha((out/"PREPARATION.json").read_bytes()),"generatedFiles":43,"nativeExecuted":False}))
def command(argv,folder,label,env,timeout):
    start=time.monotonic()
    try:
        p=subprocess.run(argv,env=env,capture_output=True,timeout=timeout)
        code,stdout,stderr=p.returncode,p.stdout,p.stderr
    except subprocess.TimeoutExpired as e:
        code,stdout,stderr=None,e.stdout or b"",(e.stderr or b"")+b"\nTIMEOUT\n"
    (folder/(label+".stdout")).write_bytes(stdout);(folder/(label+".stderr")).write_bytes(stderr)
    return {"argv":argv,"exitCode":code,"seconds":time.monotonic()-start,"stdout":witness(stdout),"stderr":witness(stderr)}
def execute(args):
    packet,out=args.packet.resolve(),args.output.resolve()
    require(platform.system()=="Darwin" and not out.exists(),"Original bounded Mac execution only/new output")
    prep_raw=(packet/"PREPARATION.json").read_bytes()
    require(sha(prep_raw)==args.preparation_sha256,"Prepared source identity")
    prep=json.loads(prep_raw)
    for name,meta in prep["packetFiles"].items():require(witness((packet/name).read_bytes())==meta,"Packet changed: "+name)
    env=dict(os.environ);env["DEVELOPER_DIR"]="/Applications/Xcode_27.2.app/Contents/Developer";env.pop("SDKROOT",None)
    env["SDKROOT"]=subprocess.check_output(["/usr/bin/xcrun","--sdk","macosx","--show-sdk-path"],env=env,text=True).strip()
    toolchain={"DEVELOPER_DIR":env["DEVELOPER_DIR"],"SDKROOT":env["SDKROOT"],
        "swift":subprocess.check_output(["/usr/bin/xcrun","swiftc","--version"],env=env,text=True),
        "xcode":subprocess.check_output(["/usr/bin/xcodebuild","-version"],env=env,text=True)}
    require(toolchain==prep["toolchain"],"Actual original27.2/6.4.2/macOS27.2 identity changed")
    out.mkdir(parents=True);(out/"PREPARATION.json").write_bytes(prep_raw)
    report={"status":"RUNNING","startedAt":now(),"sourceHead":prep["sourceHead"],"baseline":BASE,"preparationSHA256":sha(prep_raw),
        "scope":prep["scope"],"toolchain":toolchain,"variants":{},"priorValidEvidence":prep["priorEvidence"],"nativeUIExecuted":False}
    expected={(b+".refusal-"+p+"-"+k,n) for b in ("otzaria","sefaria","sefariaEmbedded") for p in ("pending","live")
              for k in ("no-backend","wrong-backend","wrong-work") for n in (
              "rejection preserves the complete exported live selection and state",
              "the prior current or pending owner still resolves and exports its alternate")}
    report["expectedBaselineFailures"]=sorted(expected)
    try:
        for variant in ("baseline","candidate"):
            folder=out/variant;folder.mkdir();fixture=folder/"fixture";fixture.mkdir()
            runenv=dict(env);runenv["OTZ_TOC_RESTORE_ROOT"]=str(fixture)
            runenv["OTZ_TOC_RESTORE_SUITE"]="org.otzaria.component.toc.restore."+uuid.uuid4().hex
            sources=[str(packet/"inputs"/variant/name) for name in sorted(prep["generated"][variant])]
            binary=folder/"toc-restore-refusal-controls"
            argv=["/usr/bin/xcrun","swiftc","-j","1","-swift-version","6","-strict-concurrency=complete",
                "-warnings-as-errors","-parse-as-library","-D","OTZ_IOS_RESTORE_PROJECTION",
                "-module-cache-path",str(out/"module-cache"),*sources,"-o",str(binary)]
            item={"compile":command(argv,folder,"compile",runenv,240),"registrySuite":runenv["OTZ_TOC_RESTORE_SUITE"]}
            report["variants"][variant]=item;write(out/"RESULT.json",report)
            require(item["compile"]["exitCode"]==0,variant+" original closure compilation failed")
            item["binary"]=witness(binary.read_bytes())
            observed=folder/"OBSERVATION.json"
            item["run"]=command([str(binary),str(observed),str(fixture)],folder,"runtime",runenv,60)
            require(observed.is_file(),variant+" original runtime produced no observation")
            raw=observed.read_bytes();o=json.loads(raw);item["observation"]=witness(raw)
            require(not o["setupErrors"] and len(o["checks"])==93,variant+" setup or assertion accounting")
            ids=[(c["group"],c["name"]) for c in o["checks"]]
            require(len(set(ids))==93,"Duplicate assertion identity")
            failed={(c["group"],c["name"]) for c in o["checks"] if not c["passed"]}
            marked={(c["group"],c["name"]) for c in o["checks"] if c["expectedBaselineFailure"]}
            require(marked==expected,"Preregistered baseline predicates changed")
            item["checks"]={"total":93,"passed":93-len(failed),"failed":len(failed)}
            require(failed==(expected if variant=="baseline" else set()),variant+" refusal assertions differ")
            require(item["run"]["exitCode"]==(1 if variant=="baseline" else 0),variant+" runtime exit differs")
            write(out/"RESULT.json",report)
        report["status"]="PASS"
    except Exception as e:
        report.update(status="FAIL",error=str(e));raise
    finally:
        report["finishedAt"]=now();write(out/"RESULT.json",report)
        print(json.dumps({"status":report["status"],"error":report.get("error"),"variants":{k:{"compile":v["compile"]["exitCode"],"checks":v.get("checks")} for k,v in report["variants"].items()}}))
def main():
    p=argparse.ArgumentParser();subs=p.add_subparsers(dest="cmd",required=True)
    q=subs.add_parser("prepare");q.add_argument("--repo",type=Path,required=True);q.add_argument("--output",type=Path,required=True)
    q=subs.add_parser("execute");q.add_argument("--packet",type=Path,required=True);q.add_argument("--output",type=Path,required=True);q.add_argument("--preparation-sha256",required=True)
    a=p.parse_args();prepare(a) if a.cmd=="prepare" else execute(a)
if __name__=="__main__":main()
