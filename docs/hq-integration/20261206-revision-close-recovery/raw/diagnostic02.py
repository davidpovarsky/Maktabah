from pathlib import Path
import argparse,json,subprocess,hashlib,datetime
ap=argparse.ArgumentParser();ap.add_argument('--output',type=Path,required=True);a=ap.parse_args()
out=a.output;out.mkdir(exist_ok=False)
prior=out.parent/'native-attempt01/generated/baseline.swift'
bindings=json.loads((prior.parent/'SOURCE-BINDINGS.json').read_text())
original=prior.read_bytes()
assert hashlib.sha256(original).hexdigest()==bindings['variants']['baseline']['sha256']
prefix=original.decode().split('struct CheckFailure: Error, CustomStringConvertible {')[0]
tail=r'''
@main
struct Diagnose {
    @MainActor
    static func main() async throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        let f = try Fixture(root: root, name: "original-directory")
        var findings: [String: Any] = ["witness_exists": FileManager.default.fileExists(atPath: f.witnessURL.path)]
        do {
            try FileManager.default.createDirectory(at: f.witnessURL.deletingLastPathComponent(),
                withIntermediateDirectories: false,
                attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
            findings["same_directory_result"] = "success"
        } catch {
            let e = error as NSError
            findings["same_directory_result"] = ["domain": e.domain, "code": e.code, "description": String(describing: error)]
        }
        f.publish()
        do {
            let outcome = try await f.history.durableOutcome()
            findings["original_history_result"] = ["kind": outcome.kind.rawValue, "url": outcome.url.path]
        } catch {
            let e = error as NSError
            findings["original_history_result"] = ["domain": e.domain, "code": e.code, "description": String(describing: error)]
        }
        findings["linked_completion_calls"] = f.probe.snapshot().calls
        findings["result_exists"] = FileManager.default.fileExists(atPath: f.resultURL.path)
        let data = try JSONSerialization.data(withJSONObject: findings, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
        print(String(decoding: data, as: UTF8.self))
    }
}
'''
source=out/'diagnostic.swift';source.write_text(prefix+tail)
sdk=subprocess.check_output(['/usr/bin/xcrun','--sdk','macosx','--show-sdk-path'],text=True).strip()
commands=[]
for label,command in [
 ('compile',['/usr/bin/xcrun','swiftc','-swift-version','6','-strict-concurrency=complete','-warnings-as-errors','-parse-as-library','-sdk',sdk,'-module-cache-path',str(out/'module-cache'),str(source),'-o',str(out/'diagnostic')]),
 ('runtime',[str(out/'diagnostic'),str(out/'owned'),str(out/'FIRST-ERROR.json')])]:
 start=datetime.datetime.now(datetime.timezone.utc).isoformat()
 p=subprocess.run(command,text=True,capture_output=True,timeout=60)
 commands.append({'label':label,'command':command,'started':start,'exit':p.returncode})
 (out/(label+'.stdout')).write_text(p.stdout);(out/(label+'.stderr')).write_text(p.stderr)
 (out/'COMMANDS.json').write_text(json.dumps(commands,indent=2)+'\n')
 assert p.returncode==0,label
report={'status':'DIAGNOSTIC_CAPTURED_NOT_ACCEPTANCE','source_unchanged':prior.read_bytes()==original,
        'original_generated_sha256':hashlib.sha256(original).hexdigest(),
        'diagnostic_sha256':hashlib.sha256(source.read_bytes()).hexdigest(),
        'findings':json.loads((out/'FIRST-ERROR.json').read_text()),
        'original_case_predicates_changed':False,'accepted_cases_replayed':0}
(out/'RESULT.json').write_text(json.dumps(report,indent=2)+'\n')
print(json.dumps(report))
