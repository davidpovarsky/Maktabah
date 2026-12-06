from pathlib import Path
import sys,os,json,hashlib,subprocess,fcntl,importlib.util,types,re,time
sys.dont_write_bytecode=True
base=Path('/Users/m1/builds/otz-study-display-state-context02-e4c21e0a')
packet=base/'packet';inputs=packet/'inputs';out=base/'full-view-compile03'
assert not out.exists();out.mkdir()
prep=json.loads((packet/'PREPARATION.json').read_text())
assert hashlib.sha256((packet/'PREPARATION.json').read_bytes()).hexdigest()=='a727d55d70e38f6c7720af3e465c52004964c072081e663177db965f550e0ea9'
product='Source/LibraryBackend/StudyLayout/LibraryStudyLinkedTexts.swift'
production=[x for x in prep['productionInputs'] if not x.endswith('LibraryStudyLayoutController.swift')]
for rel in production:
 b=(inputs/rel).read_bytes();assert hashlib.sha256(b).hexdigest()==prep['productionInputs'][rel]['sha256']
fixture=(inputs/'Tests/HQ/study-layout/StudyLinkedTextSnapshotChecks.swift').read_text()
prefix=fixture[:fixture.index('struct NativeObservation:')]
stubs=r'''
import SwiftUI
struct CompileOnlyStudyPreferences { var commentaryFontSize: Double = 18 }
extension ReaderViewModel { var studyLayoutPreferences: CompileOnlyStudyPreferences { .init() } }
struct StudyWorkspaceText {
    let locale: Locale
    func callAsFunction(_ english: String, _ hebrew: String) -> String { english }
}
struct LibraryStudyColumns<Content: View>: View {
    let count: Int
    let content: Content
    init(count: Int, @ViewBuilder content: () -> Content) {
        self.count = count; self.content = content()
    }
    var body: some View { content }
}
struct LibraryStudyAnnotatedText: View {
    let context: LibraryStudyTextContext
    let reader: ReaderViewModel
    let fontSize: CGFloat
    let sourceIsCurrent: () -> Bool
    let onTap: ((Int) -> Void)?
    var body: some View { EmptyView() }
}
'''
(out/'UICompileBoundary.swift').write_text(prefix+stubs)
guard=Path('/Users/m1/.local/share/mac-storage');sys.path.insert(0,str(guard))
spec=importlib.util.spec_from_file_location('mac_storage',guard/'mac_storage.py');m=importlib.util.module_from_spec(spec);sys.modules[spec.name]=m;spec.loader.exec_module(m);m.init()
plan=m.plan(types.SimpleNamespace(workspace=str(base),project='Maktabah / Otzaria',profile='study-original-view-ios-compile03',dependency_file=[]))
lock=(m.STATE/'locks'/plan['workspace_lock_key']).open('a');fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
peers=[x for x in m.leases() if x.get('workspace')!=str(base)];own=512*1024**2;free=m.free();required=sum(int(x.get('estimate_incremental_bytes',0)) for x in peers)+own+4*1024**3
vm=subprocess.check_output(['vm_stat'],text=True);page=int(re.search(r'page size of (\d+) bytes',vm).group(1));ram=sum(int(re.search(r'^Pages '+n+r':\s+(\d+)\.',vm,re.M).group(1)) for n in ['free','inactive','speculative'])*page
admission={'at':m.utc(),'host':subprocess.check_output(['hostname'],text=True).strip(),'free_bytes':free,'required_bytes':required,'own_incremental_bytes':own,'reclaimable_ram_bytes':ram,'required_reclaimable_ram_bytes':1024**3,'vm_stat':vm,'peers':peers,'authorization':'core G4 compiler closed; original whole View compile-only diagnostic; no runtime or acceptance claim'}
(out/'ADMISSION.json').write_text(json.dumps(admission,indent=2)+'\n')
assert free>=required and ram>=1024**3,'Original fresh disk/peer/RAM admission failed'
lease={**plan,'state':'running','pid':os.getpid(),'child_pid':None,'started':m.utc(),'estimate_incremental_bytes':own,'before_bytes':free,'command_kind':'focused-original-ios-view-compile'}
lp=m.STATE/'leases'/(plan['job_key']+'.json');m.atomic(lp,lease);m.log(lease)
rc=2
try:
 env=os.environ.copy();env['DEVELOPER_DIR']='/Applications/Xcode.app/Contents/Developer';env['TMPDIR']=str((base/'tmp').resolve());env['PYTHONDONTWRITEBYTECODE']='1'
 sdk=subprocess.check_output(['/usr/bin/xcrun','--sdk','iphonesimulator','--show-sdk-path'],env=env,text=True).strip()
 result={'status':'COMPILER_DIAGNOSTIC_ONLY','startedAt':m.utc(),'sourceCommit':json.loads((packet/'SOURCE-COMMIT.json').read_text())['commit'],'preparationSHA256':hashlib.sha256((packet/'PREPARATION.json').read_bytes()).hexdigest(),'sdk':sdk,'swiftVersion':subprocess.check_output(['/usr/bin/xcrun','swiftc','--version'],env=env,text=True),'boundarySHA256':hashlib.sha256((out/'UICompileBoundary.swift').read_bytes()).hexdigest(),'productionInputs':prep['productionInputs'],'runtimeExecuted':False,'nativeUIAcceptance':False,'variants':{}}
 for variant in ['baseline','candidate']:
  value=(inputs/variant/product).read_bytes();assert hashlib.sha256(value).hexdigest()==prep[variant]['sha256']
  assert value.startswith(b'#if os(iOS)\n') and value.endswith(b'#endif\n')
  folder=out/variant;folder.mkdir()
  command=['/usr/bin/xcrun','swiftc','-swift-version','6','-parse-as-library','-Xfrontend','-strict-concurrency=complete','-enable-experimental-feature','DebugDescriptionMacro','-target','arm64-apple-ios27.0-simulator','-sdk',sdk,'-emit-library',*[str(inputs/x) for x in production],str(inputs/variant/'OriginalControllerIdentity.swift'),str(out/'UICompileBoundary.swift'),str(inputs/variant/product),'-o',str(folder/'libOriginalStudyView.dylib')]
  (folder/'COMMAND.json').write_text(json.dumps(command,indent=2)+'\n')
  started=time.monotonic()
  p=subprocess.Popen(command,env=env,stdout=(folder/'compile.stdout').open('wb'),stderr=(folder/'compile.stderr').open('wb'));lease['child_pid']=p.pid;m.atomic(lp,lease)
  code=p.wait(timeout=120)
  errors=(folder/'compile.stderr').read_text()
  result['variants'][variant]={'exitCode':code,'seconds':time.monotonic()-started,'source':prep[variant],'errors':errors,'errorsSHA256':hashlib.sha256(errors.encode()).hexdigest(),'originalWholeFileUnchanged':hashlib.sha256((inputs/variant/product).read_bytes()).hexdigest()==prep[variant]['sha256']}
 result['finishedAt']=m.utc();(out/'RESULT.json').write_text(json.dumps(result,indent=2)+'\n');print(json.dumps(result));rc=0
finally:
 lease.update(state='finished',finished=m.utc(),exit_code=rc,after_bytes=m.free(),estimate_incremental_bytes=0,child_pid=None);m.atomic(lp,lease);m.log(lease);(out/'LEASE-CLOSED.json').write_text(json.dumps(lease,indent=2)+'\n')
 fcntl.flock(lock,fcntl.LOCK_UN);lock.close()
