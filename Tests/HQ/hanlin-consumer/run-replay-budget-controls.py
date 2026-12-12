#!/usr/bin/env python3
"""Source-bound replay/text admission controls; original text adapter and projection execute.
A2UI graph/Surface, live AgentSession, provider transport, SwiftUI views and app
are explicit unexecuted boundaries, never replaced production acceptance.
"""
from pathlib import Path
import argparse, hashlib, io, json, os, re, signal, subprocess, tarfile, time
BASE="41f268d7688b0691f71d275aae17c1725aeb901b"
SDK="50b69740252c519d46a46ec0e766b17cf25c8064"
SESSION="Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinChatSession.swift"
REPLAY="Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinStructuredReplay.swift"
STORE="Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinConversationStore.swift"
OLD="docs/hq-integration/20261207-hanlin-structured-answers"
TEST="Tests/HQ/hanlin-consumer/OtzariaHanlinReplayBudgetTests.swift"
PORTS="Tests/HQ/hanlin-consumer/ReplayBudgetBoundaryPorts.json"
EXTRA="Tests/HQ/hanlin-consumer/OriginalReplaySourceBindings.json"
def sha(b):return hashlib.sha256(b).hexdigest()
def save(p,o):p.write_text(json.dumps(o,indent=2,ensure_ascii=False)+"\n")
def declaration(s,prefix):
 found=list(re.finditer(r"(?m)^    "+re.escape(prefix),s));assert len(found)==1,prefix
 a=found[0].start();z=s.index("\n    }",a)+6;return s[a:z]
def run(args):
 repo=args.repo.resolve();out=args.output.resolve();out.mkdir(parents=True,exist_ok=False)
 head=subprocess.check_output(["git","rev-parse","HEAD"],cwd=repo,text=True).strip();assert head==args.expected_head
 def gitfile(rev,path):return subprocess.check_output(["git","show",rev+":"+path],cwd=repo)
 packet=gitfile(BASE,OLD+"/ORIGINAL-CONTRACTS.tgz")
 assert sha(packet)=="047d3f1bb75256321bd3ddca2de8de19524dee3d3003424c518526224f632de0"
 with tarfile.open(fileobj=io.BytesIO(packet),mode="r:gz") as t:
  assert all(m.isfile() and not Path(m.name).is_absolute() and ".." not in Path(m.name).parts for m in t.getmembers())
  files={m.name:t.extractfile(m).read() for m in t.getmembers()}
 manifest=json.loads(files["MANIFEST.json"]);assert manifest["sdk_revision"]==SDK
 for path,row in manifest["files"].items():
  assert len(files[path])==row["bytes"] and sha(files[path])==row["sha256"]
 lifetime=json.loads(gitfile(BASE,OLD+"/ORIGINAL-LIFETIME-CONTRACTS.json"));assert lifetime["sdk_revision"]==SDK
 for path,row in lifetime["files"].items():
  b=row["text"].encode();assert sha(b)==row["sha256"] and len(b)==row["bytes"]
  assert hashlib.sha1(("blob %d\0"%len(b)).encode()+b).hexdigest()==row["git_blob"]
 extra=json.loads((repo/EXTRA).read_text());assert extra["head"]==SDK
 for path,row in extra["files"].items():
  b=row["text"].encode();assert sha(b)==row["sha256"]
  assert hashlib.sha1(("blob %d\0"%len(b)).encode()+b).hexdigest()==row["blob"]
 package=out/"package";inputs={};excerpts=[]
 def put(name,b,origin):
  f=package/name;f.parent.mkdir(parents=True,exist_ok=True);f.write_bytes(b)
  inputs[name]={"bytes":len(b),"sha256":sha(b),"origin":origin}
 def exc(path,s,prefix,rev):
  text=declaration(s,prefix);excerpts.append({"path":path,"revision":rev,"prefix":prefix,"sha256":sha(text.encode()),"verbatim":True})
  return text
 for module,prefix in {
  "HanlinPlatformContracts":"Packages/HanlinPlatform/Sources/HanlinPlatformContracts",
  "HanlinHostContracts":"Packages/HanlinAgentSDK/Sources/HanlinHostContracts",
  "HanlinPresentationKit":"Packages/HanlinPresentationSDK/Sources/HanlinPresentationKit",
 }.items():
  for name in sorted(n for n in files if n.startswith("sdk/"+prefix+"/")):
   put("Sources/"+module+"/"+name[len("sdk/"+prefix+"/"):],files[name],manifest["files"][name])
 path="sdk/Packages/HanlinPlatform/Sources/HanlinChatCore/HanlinChatMessage.swift"
 put("Sources/HanlinChatCore/HanlinChatMessage.swift",files[path],manifest["files"][path])
 ports=json.loads((repo/PORTS).read_text())
 for module,text in ports.items():put("Sources/"+module+"/ExplicitBoundary.swift",text.encode(),{"scope":"Explicit unexecuted renderer/Session port; unexpected authority/Surface calls trap"})
 limits="Packages/HanlinPresentationSDK/Sources/HanlinA2UI/A2UI/HanlinA2UIContentLimits.swift"
 put("Sources/HanlinA2UI/OriginalContentLimits.swift",lifetime["files"][limits]["text"].encode(),{k:v for k,v in lifetime["files"][limits].items() if k!="text"})
 adapter="AI_HLY/Downstream/ChatPresentation/AgentSDK/HanlinA2UIAgentPresentationAdapter.swift"
 put("Sources/AI_Hanlin/OriginalPresentationAdapter.swift",lifetime["files"][adapter]["text"].encode(),{k:v for k,v in lifetime["files"][adapter].items() if k!="text"})
 originalSessionPath="sdk/Packages/HanlinAgentSDK/Sources/HanlinAgentCore/HanlinAgentSession.swift"
 sessionData=files[originalSessionPath].decode()
 eventData=sessionData[sessionData.index("public struct HanlinAgentEvent:"):sessionData.index("public struct HanlinAgentRunCancellation:")]
 put("Sources/HanlinAgentCore/OriginalEventData.swift",
     ("import Foundation\nimport HanlinChatCore\nimport HanlinHostContracts\nimport HanlinPlatformContracts\n"+eventData).encode(),
     {"original":manifest["files"][originalSessionPath],"scope":"Exact original Event and RunCompletion data declarations; live Session remains an unexecuted port"})
 consumer="sdk/AI_HLY/Downstream/ChatPresentation/AgentSDK/HanlinA2UIPresentationConsumer.swift"
 put("Sources/AI_Hanlin/OriginalPresentationConsumer.swift",files[consumer],manifest["files"][consumer])
 for source,module,name in [
  ("Packages/HanlinPresentationSDK/Sources/HanlinA2UI/A2UI/HanlinChatContentProjection.swift","HanlinA2UI","OriginalContentProjection.swift"),
  ("AI_HLY/Downstream/ChatPresentation/AgentSDK/HanlinA2UICompleteBatchValidator.swift","AI_Hanlin","OriginalCompleteBatchValidator.swift"),
 ]:
  row=extra["files"][source];put("Sources/"+module+"/"+name,row["text"].encode(),{k:v for k,v in row.items() if k!="text"})
 nativepath="sdk/Packages/HanlinPlatform/Sources/HanlinChatCore/HanlinNativeStructuredResponse.swift"
 native=files[nativepath].decode()
 enum=native[native.index("public enum HanlinNativeStructuredResponseError:"):native.index("\n/// An explicit MODEL")]
 header=native[native.index("public struct HanlinNativeStructuredResponse:"):native.index("    /// A capability query")]
 composed="import Foundation\nimport HanlinPlatformContracts\n\n"+enum+"\n"+header
 composed+=exc(nativepath,native,"func decodeComplete(_ text: String)",SDK)+"\n"
 composed+=exc(nativepath,native,"private static func decodeWire(_ bytes: Data)",SDK)+"\n}\n"
 put("Sources/HanlinChatCore/OriginalCompleteDecoder.swift",composed.encode(),{"scope":"Exact original fields/initializer/decodeComplete/decodeWire; provider specification/engine transport not included","original":manifest["files"][nativepath]})
 current=gitfile(head,SESSION);assert current==(repo/SESSION).read_bytes()
 baseline=gitfile(BASE,SESSION)
 store=gitfile(head,STORE);assert store==gitfile(BASE,STORE)==(repo/STORE).read_bytes(),"Persistence owner must remain unchanged"
 put("Sources/OtzariaReplayBoundary/OtzariaHanlinConversationStore.swift",store,{"path":STORE,"revision":head,"wholeOriginalFile":True})
 s=current.decode()
 replay_path=REPLAY if subprocess.check_output(["git","ls-tree","--name-only",head,"--",REPLAY],cwd=repo).strip() else SESSION
 replay_bytes=gitfile(head,replay_path);assert replay_bytes==(repo/replay_path).read_bytes()
 replay_text=replay_bytes.decode()
 a=replay_text.index("struct OtzariaHanlinStructuredReplayPlan {")
 z=(replay_text.index("\n/// Scene-owned presentation",a) if replay_path==SESSION else replay_text.rindex("\n#endif"))
 helper=replay_text[a:z]
 excerpts.append({"path":replay_path,"revision":head,"prefix":"struct OtzariaHanlinStructuredReplayPlan","sha256":sha(helper.encode()),"verbatim":True})
 imports="import Foundation\nimport AI_Hanlin\nimport HanlinA2UI\nimport HanlinChatCore\nimport HanlinHostContracts\nimport HanlinPlatformContracts\n"
 put("Sources/OtzariaReplayBoundary/OriginalHostReplayPlan.swift",(imports+helper).encode(),{"path":replay_path,"revision":head,"sourceSHA256":sha(replay_bytes)})
 for kind,text,rev in [("OriginalBaselineRestore",baseline.decode(),BASE),("RepairedRestore",s,head)]:
  body=exc(SESSION,text,"private func restoreStructuredAnswers(",rev)
  projection=exc(SESSION,text,"func structuredProjection(for message:",rev)
  wrapper=imports+"\n@MainActor final class "+kind+""" {
    let identity: HanlinHostSession
    var messages: [HanlinChatMessage]
    var structuredRuns: [UUID: UUID] = [:]
    var structuredConsumer: HanlinA2UIPresentationConsumer?
    var structuredHistory: HanlinA2UIPresentationConsumer?
    var closed = false
    init(history: OtzariaHanlinHistory, record: HanlinConversationRecord, identity: HanlinHostSession) throws {
        self.identity = identity; messages = history.messages
        try restoreStructuredAnswers(history, from: record)
    }
"""+body+"\n"+projection+"\n}\n"
  put("Sources/OtzariaReplayBoundary/"+kind+".swift",wrapper.encode(),{"scope":"Verbatim production restore/projection methods, explicit owner-field harness, original consumer executes text paths","revision":rev})
 # Source-bound actual native complete-batch callback must retain both validators.
 callback="try HanlinA2UIPresentationConsumer.validateCompleteParts(parts)\n                        try OtzariaHanlinStructuredReplayPlan.validateCompleteHostText(parts, messageID: answerID)"
 assert callback in s and s.count(callback)==1
 put("Tests/HanlinReplayBudgetTests/ReplayBudgetTests.swift",(repo/TEST).read_bytes(),{"path":TEST})
 pm="""// swift-tools-version: 6.2
import PackageDescription
let package = Package(name: "OtzariaOriginalReplayControls", platforms: [.macOS(.v26)], targets: [
 .target(name: "HanlinPlatformContracts", resources: [.process("Resources")]),
 .target(name: "HanlinHostContracts", dependencies: ["HanlinPlatformContracts"]),
 .target(name: "HanlinPresentationKit", dependencies: ["HanlinPlatformContracts"]),
 .target(name: "HanlinChatCore", dependencies: ["HanlinPlatformContracts"]),
 .target(name: "A2UICore"),
 .target(name: "HanlinA2UI", dependencies: ["A2UICore", "HanlinPlatformContracts"]),
 .target(name: "HanlinAgentCore", dependencies: ["HanlinHostContracts", "HanlinChatCore", "HanlinPlatformContracts"]),
 .target(name: "AI_Hanlin", dependencies: ["A2UICore", "HanlinA2UI", "HanlinAgentCore", "HanlinHostContracts", "HanlinPlatformContracts"], swiftSettings: [.define("HANLIN_A2UI_POC")]),
 .target(name: "OtzariaReplayBoundary", dependencies: ["AI_Hanlin", "HanlinA2UI", "HanlinChatCore", "HanlinHostContracts", "HanlinPlatformContracts", "HanlinPresentationKit"]),
 .testTarget(name: "HanlinReplayBudgetTests", dependencies: ["OtzariaReplayBoundary", "AI_Hanlin", "HanlinA2UI", "HanlinChatCore", "HanlinHostContracts", "HanlinPlatformContracts", "HanlinPresentationKit"])
], swiftLanguageModes: [.v6])
"""
 put("Package.swift",pm.encode(),{"scope":"Declared component boundaries only"})
 expected=sorted(re.findall(r"func (test\w+)\(",(repo/TEST).read_text()));assert len(expected)>=12
 if args.case_only:
  assert args.case_only in expected
  expected=[args.case_only]
 source={"product":head,"baseline":BASE,"sdk":SDK,"sessionSHA256":sha(current),"storeSHA256":sha(store),"inputs":inputs,"verbatimExcerpts":excerpts,"testNames":expected,"boundaries":["Original full text consumer/adapter/projection/replay and official complete-batch text validator execute","Original native complete decoder executes, provider streaming/transport and live AgentSession do not","Full original app persistence and exact restore/projection/plan code execute with explicit host fields","Renderer/Surface/graph/action ports trap if reached; no UI/A2UI/whole-app/SDK Release acceptance"]}
 save(out/"INPUTS.json",source)
 command=[args.swift,"test","--package-path",str(package),"--scratch-path",str(out/"build"),"-j","2","-Xswiftc","-strict-concurrency=complete","-Xswiftc","-warnings-as-errors","--filter",args.case_only or "HanlinReplayBudgetTests"]
 save(out/"COMMAND.json",command)
 start=time.monotonic()
 with (out/"native.log").open("xb") as log:
  child=subprocess.Popen(command,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
  save(out/"PROCESS.json",{"pid":child.pid,"started":start,"command":command})
  try:rc=child.wait(timeout=240)
  except subprocess.TimeoutExpired:
   os.killpg(child.pid,signal.SIGTERM)
   try:child.wait(timeout=5)
   except subprocess.TimeoutExpired:os.killpg(child.pid,signal.SIGKILL);child.wait(timeout=5)
   rc=124
 log=(out/"native.log").read_text(errors="replace")
 passed=sorted(set(re.findall(r"Test Case '-\[\S+ (test\w+)\]' passed",log)))
 warnings=[line for line in log.splitlines() if "warning:" in line]
 unchanged=gitfile(head,SESSION)==(repo/SESSION).read_bytes()==current and gitfile(head,STORE)==(repo/STORE).read_bytes()==store
 unchanged=unchanged and gitfile(head,replay_path)==(repo/replay_path).read_bytes()==replay_bytes
 for path,row in inputs.items():unchanged=unchanged and sha((package/path).read_bytes())==row["sha256"]
 success=rc==0 and passed==expected and not warnings and unchanged
 result={"status":"PASS" if success else "FAIL","exitCode":rc,"product":head,"sdk":SDK,"expected":expected,"passed":passed,"PASS":len(passed),"warnings":warnings,"unchangedInputs":unchanged,"elapsedSeconds":time.monotonic()-start,"logSHA256":sha(log.encode()),"sourceSHA256":sha((out/"INPUTS.json").read_bytes()),"fullAppOrRendererAcceptance":False,"caseOnly":args.case_only}
 save(out/"RESULT.json",result);print(json.dumps(result));return 0 if success else 1
if __name__=="__main__":
 p=argparse.ArgumentParser(description=__doc__);p.add_argument("--repo",type=Path,required=True);p.add_argument("--output",type=Path,required=True);p.add_argument("--expected-head",required=True);p.add_argument("--case-only");p.add_argument("--swift",default="/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swift")
 raise SystemExit(run(p.parse_args()))
