#!/usr/bin/env python3
"""New caller controls only; native receiver and UI ports are synthetic.

The methods under test are exact slices of the hash-pinned prospective patch.
UIRouting/Core modules and receipt validator are original compiled code.
"""
import argparse, datetime, hashlib, json, os, pathlib, shutil, subprocess

parser = argparse.ArgumentParser()
parser.add_argument('--output', required=True, type=pathlib.Path)
parser.add_argument('--only', action='append', default=[])
args = parser.parse_args()
b = pathlib.Path('/mnt/development/projects/otzaria-portable-source-stage-20261201')
root = b / 'OTZ-PRO01-System-Caller-Portable-evidence'
out = args.output.resolve(); out.mkdir(parents=True, exist_ok=False)
tests = pathlib.Path(__file__).resolve().parent
env = dict(os.environ, GIT_NO_LAZY_FETCH='1', GIT_OPTIONAL_LOCKS='0')
base = '7da04c7494e440e66c3dfe7292be4e3403b781ca'
report = {'created_at': datetime.datetime.now(datetime.timezone.utc).isoformat(),
          'scope': 'prospective caller methods only', 'native_receiver': 'synthetic fixture boundary',
          'UIKit_executed': False, 'receiver_candidate05_used': False,
          'product_worktrees_modified': False, 'old_controls_rerun': False,
          'core_rebuilt': False, 'compiled_inputs': {}, 'method_slices': {},
          'original_sources': {}, 'source_transformations': [], 'commands': [], 'selected': args.only}
def sha(data): return hashlib.sha256(data).hexdigest()
def checked(path, expected):
    data = path.read_bytes(); assert sha(data) == expected, str(path)
    return data
def git(path):
    data = subprocess.check_output(['git', '--git-dir='+str(b/'Maktabah-portable.git'), 'show', base+':'+path], env=env)
    report['original_sources'][path] = sha(data); return data.decode()
def declaration(text, marker):
    assert text.count(marker) == 1, marker
    start=text.index(marker); brace=text.index('{',start); depth=0
    for end in range(brace,len(text)):
        if text[end]=='{': depth+=1
        elif text[end]=='}':
            depth-=1
            if depth==0: return text[start:end+1]
    raise ValueError(marker)
def write(name,data):
    if isinstance(data,str): data=data.encode()
    p=out/'inputs'/name; p.parent.mkdir(parents=True,exist_ok=True);p.write_bytes(data)
    report['compiled_inputs'][str(p)]=sha(data);return str(p)
def run(name,command):
    started=datetime.datetime.now(datetime.timezone.utc).isoformat()
    v=subprocess.run(command,capture_output=True,text=True,env=env)
    log=out/(name+'.log');log.write_text(v.stdout+v.stderr)
    report['commands'].append({'name':name,'command':command,'started_at':started,
                              'finished_at':datetime.datetime.now(datetime.timezone.utc).isoformat(),
                              'exit_code':v.returncode,'log_sha256':sha(log.read_bytes())})
    print(json.dumps({'name':name,'exit_code':v.returncode,'diagnostic':(v.stdout+v.stderr)[-10000:]}),flush=True)
    return v
try:
    receipt=b/'OTZ-PRO01-Spotlight-Reading-evidence/default32-core-fix-focused-attempt1/RESULT.json'
    retained=json.loads(checked(receipt,'d5268e14bc40da710978191a74aa414718cdb77833537cc612b1507454aed032'))
    report['reading_receipt_sha256']=sha(receipt.read_bytes())
    assert retained['commands'][0]['exit_code']==0
    core=b/'handoff/OTZ-PRO01-ActionSectionContract-20261202/core-build-01/CoreBuild/out/Products/Debug-linux-x86_64'
    ui=root/'uirouting-dependency-01/Products'
    pins={core/'OtzariaActionCore.o':'dedf26a556bbf2f601bb72a5762bb2e00055e136ffe9b02401a3ce89f0865197',
          core/'OtzariaActionCore.swiftmodule/x86_64-unknown-linux-gnu.swiftmodule':'cb0738e5b096c2e69195d8828536bd5567a0fbc8da3c520716567f94f8404ca0',
          ui/'OtzariaUIRouting.o':'e043814c8040867479c1d02246db230cafd81b04e163490b84ed6ae7436d718c',
          ui/'OtzariaUIRouting.swiftmodule':'7d39857b3b167ab3d1c412f73ce8b4958b5a50fbeb2ea452f3d741f7c86d10c8',
          b/'OTZ-PRO01-Spotlight-evidence/ModuleBuild/out/Products/Debug-linux-x86_64/MaktabahBackgroundCore.o':'2169527552a4661103c1f220567c8efb4b80509495029c271651845e5302b465'}
    for p,h in pins.items(): checked(p,h)
    report['reused_compiled_inputs']={str(k):v for k,v in pins.items()}
    report['uirouting_build_result_sha256']=sha(checked(root/'uirouting-dependency-01/RESULT.json','925be54f405b8eeab771f2d5f497e784c4c034d67538737511525ebb27a5ee86'))
    excluded={'ReadingConsumerAcceptance.swift','ReadingActionPublicationBoundary.swift','MaktabahBackgroundLibraryService.swift'}
    copied={}
    for path,expected in retained['compiled_source_sha256'].items():
        p=pathlib.Path(path); data=checked(p,expected)
        if p.name in excluded: continue
        relative=p.relative_to(receipt.parent/'inputs')
        if p.name=='ReadingSourceBoundary.swift':
            s=data.decode()
            old='    func observeResourceWitness(_ value: ResourceWitness, for backend: BackendID) {\n'
            assert s.count(old)==1
            s=s.replace(old,old+'        CallerFixture.resourceWitnessReads += 1 // test boundary counter only\n')
            old='    func catalog(for backend: BackendID) async throws -> [LibraryCatalogNode] {\n'
            assert s.count(old)==1
            s=s.replace(old,old+'        if let override = CallerFixture.catalogOverride { return override } // synthetic category fixture\n')
            data=s.encode()
            report['source_transformations'].append({'path':path,'input_sha256':expected,'output_sha256':sha(data),
                 'change':'Existing explicit BackendCoordinator boundary only: resource witness read counter; synthetic category catalog override.'})
        copied[path]=write(pathlib.Path('reading-dependency')/relative,data)
    extra=[]
    menu_path='Source/ChavrusaText/SystemIntegration/Menus/MaktabahSystemMenuActions.swift'
    router_path='Source/ChavrusaText/SystemIntegration/Spotlight/Routing/MaktabahSpotlightRouter.swift'
    menu=checked(root/'source-projection'/menu_path,'c9abd098f962dfd7ec26d6dd3bc9bb3b0828ebbc6e22276a6b89d0780224514b').decode()
    router=checked(root/'source-projection'/router_path,'cee4c705f2b2e68e27eb22ee6be24a499b7a2437a46f82f063cb774159e3d320').decode()
    report['caller_full_sources']={menu_path:sha(menu.encode()),router_path:sha(router.encode())}
    menu_markers=['    @MainActor private struct ReaderRequest']
    menu_slices=[declaration(menu,m) for m in menu_markers]
    for m,s in zip(menu_markers,menu_slices):report['method_slices'][m]=sha(s.encode())
    menu_hook='''
    static func callerControlNavigate(_ intent: PublicNavigationSpecV2, source: MaktabahSystemMenuSource,
                                     isCurrent: @escaping @MainActor () -> Bool) async throws {
        let request = try ReaderRequest(source: source, isCurrent: isCurrent)
        CallerFixture.expectedInvocation = request.invocation
        try await request.navigate(intent)
    }
'''
    extra.append(write('ActualMenuCaller.swift','import Foundation\nimport OtzariaActionCore\nimport OtzariaUIRouting\n@MainActor enum MaktabahSystemMenuActions {\n'+'\n'.join(menu_slices)+menu_hook+'\n}\n'))
    router_markers=['    func cancel()', '    private func requireCurrent(', '    private func navigate(']
    router_slices=[declaration(router,m) for m in router_markers]
    for m,s in zip(router_markers,router_slices):report['method_slices'][m]=sha(s.encode())
    router_hook='''
    func callerControlNavigate(_ identity: SpotlightLibraryIdentity, request: UUID,
                               manager: iOSNavigationManager, until end: UInt64) async throws {
        current = request
        try await navigate(identity.searchableIdentifier, request: request, manager: manager, until: end)
    }
'''
    router_storage=router[router.index('    private var current = UUID()'):router.index('    func receive(')]
    error=declaration(router,'private enum SpotlightNavigationError')
    extra.append(write('ActualSpotlightCaller.swift','import Foundation\nimport OtzariaActionCore\nimport OtzariaUIRouting\n@MainActor final class MaktabahSpotlightRouter {\n'+router_storage+'\n'.join(router_slices)+router_hook+'\n}\n'+error+'\n'))
    report['source_transformations'] += [
       {'path':menu_path,'change':'Exact ReaderRequest declaration extracted; iOS-only entry/display methods excluded. Same-file test hook constructs original ReaderRequest, records invocation, invokes its unchanged navigate.'},
       {'path':router_path,'change':'Exact storage, cancel, requireCurrent, navigate and error declaration extracted; CoreSpotlight activity/Combine scheduling/error UI excluded. Same-file hook selects current request and invokes original navigate.'}]
    service_path='Source/ChavrusaText/SystemIntegration/Background/Integration/MaktabahBackgroundLibraryService.swift'
    service=(receipt.parent/'inputs'/service_path).read_text()
    helpers=declaration(service,'@MainActor\nenum MaktabahOriginalReadingUnit')+'\n'+declaration(service,'enum MaktabahBackgroundLibraryError')
    extra.append(write('OriginalReadingHelper.swift','import Foundation\nimport OtzariaActionCore\n'+helpers+'\n'))
    report['source_transformations'].append({'path':service_path,'input_sha256':sha(service.encode()),'change':'Two unchanged helper/error declarations only. Not exercised as new reading controls.'})
    originals=['Source/ChavrusaText/SystemIntegration/Spotlight/SpotlightLibraryIdentity.swift',
               'Source/ChavrusaText/SystemIntegration/Spotlight/Routing/SpotlightCatalogDestination.swift',
               'Source/ChavrusaText/UIRoutingHost/Sources/ChavrusaUIRoutingHost/NativeIntentOutcome.swift',
               'Source/ChavrusaText/UIRoutingHost/Sources/ChavrusaUIRoutingHost/NativeLibraryQueryIntentService.swift']
    for path in originals:extra.append(write(pathlib.Path('original')/path,git(path)))
    window_path='Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeWindowObservation.swift'
    window=git(window_path)
    window=window.replace('#if os(iOS)\n','').replace('import UIKit\n','').replace('#endif\n','')
    extra.append(write('OriginalWindowObservation.swift',window))
    report['source_transformations'].append({'path':window_path,'change':'Remove only iOS conditional wrapper and UIKit import; unchanged original weak-owner observation executes against an explicitly synthetic UIWindow object.'})
    dest=declaration(git('Source/ChavrusaText/UIRoutingHost/Sources/ChavrusaUIRoutingHost/NativeIntentService.swift'),'    public struct Destination:')
    lookup=declaration(git('Source/ChavrusaText/UIRoutingHost/Sources/ChavrusaUIRoutingHost/NativeLibrarySelectionIntentService.swift'),'    public enum Lookup:')
    ident=declaration(git('Source/ChavrusaText/UIRoutingHost/Sources/ChavrusaUIRoutingHost/NativeReaderIntentService.swift'),'enum NativeReaderEntityIdentifier')
    extra.append(write('OriginalHostValueDeclarations.swift','import Foundation\nimport OtzariaActionCore\nimport OtzariaUIRouting\n@MainActor public enum NativeIntentService {\n'+dest+'\n}\n@MainActor public enum NativeLibrarySelectionIntentService {\n'+lookup+'\n}\n'+ident+'\n'))
    report['source_transformations'].append({'change':'NativeIntentService.Destination, NativeLibrarySelectionIntentService.Lookup and NativeReaderEntityIdentifier extracted unchanged; same-name shells contain only those original value declarations.'})
    extra.append(write('CallerNativeBoundary.swift',(tests/'CallerNativeBoundary.swift').read_bytes()))
    extra.append(write('CallerControls.swift',(tests/'CallerControls.swift').read_bytes()))
    old=retained['commands'][0]['command'];command=[];skip=False
    for index,value in enumerate(old):
        if skip:skip=False;continue
        if value in ['-o','-module-cache-path']:
            command += [value,str(out/('caller-controls' if value=='-o' else 'ModuleCache'))];skip=True
        elif value=='-D' and old[index+1]=='FIXED_READING_UNIT':skip=True
        elif value.startswith('-fmodules-cache-path='):command.append('-fmodules-cache-path='+str(out/'ModuleCache'))
        elif value in retained['compiled_source_sha256']:
            if value in copied:command.append(copied[value])
        else:command.append(value)
    command += ['-I',str(ui),str(ui/'OtzariaUIRouting.o')]+extra
    for bundle in receipt.parent.glob('OtzariaActionCore_OtzariaActionCore.*'):
        if bundle.is_dir():shutil.copytree(bundle,out/bundle.name)
    database=receipt.parent/'reading-source.sqlite';checked(database,retained['fixture_database_sha256'])
    target=out/database.name;shutil.copyfile(database,target);report['fixture_database_sha256']=sha(target.read_bytes())
    compiled=run('compile-caller-controls',command)
    if compiled.returncode:report['exit_code']=compiled.returncode;raise SystemExit(compiled.returncode)
    report['executable_sha256']=sha((out/'caller-controls').read_bytes())
    v=run('new-caller-controls',[str(out/'caller-controls'),str(target)]+args.only)
    marker=v.stdout.rfind('\n{\n')+1
    report['result']=json.loads(v.stdout[marker:])
    assert sha(target.read_bytes())==report['fixture_database_sha256'],'Source fixture changed'
    report['exit_code']=v.returncode
    raise SystemExit(v.returncode)
finally:
    report['runner_sha256']=sha(pathlib.Path(__file__).read_bytes())
    report['finished_at']=datetime.datetime.now(datetime.timezone.utc).isoformat()
    (out/'RESULT.json').write_text(json.dumps(report,indent=2,sort_keys=True)+'\n')
