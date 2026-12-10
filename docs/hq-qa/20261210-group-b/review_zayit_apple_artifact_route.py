import pathlib,subprocess,json,hashlib,datetime,sys
BASE=pathlib.Path('/mnt/development/projects/otz-core-reader-study-04cf8e1a')
repo=BASE/'Maktabah-current.git';qa=BASE/'qa'
REF='33f6f451455accd433ee4210a90254da5738fac3'
ROOT='7f362fbe144773022783fa65feda1cb31768215f'
def g(*args):return subprocess.check_output(['git','--git-dir',str(repo),*args])
def raw(path,ref=REF):return g('show',ref+':'+path)
def identity(path,ref=REF):
 data=raw(path,ref)
 return {'bytes':len(data),'sha256':hashlib.sha256(data).hexdigest(),'gitObject':g('rev-parse',ref+':'+path).decode().strip()}
reviewpath='Scripts/CI/reviewed-local-engine-artifacts.inputs.json'
review=json.loads(raw(reviewpath));z=review['engines']['ios-build-zayit-xcframework']
assert hashlib.sha256(raw(reviewpath)).hexdigest()=='d9a63ce9c1be1c6a11ca88ec72eebf307cd045a95fe71331f4d117f10f409801'
paths=['Vendor/ZayitSearchPort/Scripts/build-ios-xcframework.sh',
'Vendor/ZayitSearchPort/README.md','Vendor/ZayitSearchPort/Upstream/UPSTREAM_COMMIT',
'Vendor/ZayitSearchPort/Upstream/UPSTREAM_MANIFEST.json',
'Vendor/ZayitSearchPort/Swift/ZayitSearchModels.swift',
'Vendor/ZayitSearchPort/Swift/ZayitSearchDataValidator.swift',
'Vendor/ZayitSearchPort/Swift/ZayitSearchEngineBridge.swift',
'Vendor/ZayitSearchPort/Swift/ZayitSearchRepository.swift',
'Source/ZayitSearch/ZayitSearchDistribution.swift','Source/ZayitSearch/ZayitSearchSessionController.swift',
'Source/Otzaria/SharedZayit/OtzariaSharedZayitRuntime.swift','Package.swift',
'Maktabah.xcodeproj/project.pbxproj','.github/workflows/ios-build.yml',
'Scripts/CI/verify-xcframework.sh','Scripts/CI/hq-stage2-focused-apple.py',
'Scripts/CI/hq-stage2-focused-apple.inputs.json','Scripts/CI/local_engine_artifacts.py',reviewpath]
rust=[p for p in g('ls-tree','-r','--name-only',REF,'--','Vendor/ZayitSearchPort/Rust').decode().splitlines()if'/tests/'not in p]
inventory={p:identity(p)for p in sorted(set(paths+rust))}
upstream=raw('Vendor/ZayitSearchPort/Upstream/UPSTREAM_COMMIT').decode().strip()
rootComparison={p:{'candidateObject':g('rev-parse',REF+':'+p).decode().strip(),'observedRootObject':g('rev-parse',ROOT+':'+p).decode().strip()}for p in ['Vendor/ZayitSearchPort/Rust','Vendor/ZayitSearchPort/Swift','Vendor/ZayitSearchPort/Scripts','Source/ZayitSearch','Scripts/CI/local_engine_artifacts.py','Scripts/CI/hq-stage2-focused-apple.py','Scripts/CI/hq-stage2-focused-apple.inputs.json','.github/workflows/ios-build.yml','Package.swift','Maktabah.xcodeproj/project.pbxproj']}
workflow=raw('.github/workflows/ios-build.yml').decode()
cache=next(line.strip()for line in workflow.splitlines()if'zayit-framework-v3' in line)
assert 'restore-keys'not in workflow[workflow.index('      - name: Cache Zayit framework'):workflow.index('      - name: Validate restored Zayit framework')]
assert all(s in raw('Vendor/ZayitSearchPort/Scripts/build-ios-xcframework.sh').decode()for s in ['aarch64-apple-ios','aarch64-apple-ios-sim','x86_64-apple-ios','--lib --release','xcodebuild -create-xcframework'])
assert all(s in raw('Vendor/ZayitSearchPort/Swift/ZayitSearchEngineBridge.swift').decode()for s in ['mzayit_engine_create','mzayit_engine_search','mzayit_engine_destroy','mzayit_string_free'])
candidateRust=rootComparison['Vendor/ZayitSearchPort/Rust']['candidateObject']
assert candidateRust!='5a031677b37d05f6777942f9f5b4bcd8322ac047'
compiledChanges=g('diff','--name-only',review['qualified_source'],REF,'--','Vendor/ZayitSearchPort/Rust').decode().splitlines()
r={
 'schema':'otzaria.qa.zayit-apple-artifact-route/1',
 'reviewedAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),
 'status':'SOURCE_ROUTE_REVIEWED_APPLE_EXECUTION_PENDING',
 'candidateSource':REF,'productSource':'5a32b3cdbec82f2e66fea3199e9c984f3306d232',
 'observedRootSource':ROOT,'upstreamCommitRecord':upstream,
 'upstreamScope':'Retained port ancestry record; compiled Apple route consumes checked-in Vendor/ZayitSearchPort/Rust, not an unqualified upstream binary.',
 'sourceInventory':inventory,'rootComparison':rootComparison,
 'originalAppleProducer':{
  'script':'Vendor/ZayitSearchPort/Scripts/build-ios-xcframework.sh',
  'targets':['aarch64-apple-ios','aarch64-apple-ios-sim','x86_64-apple-ios'],
  'commands':'Three cargo build --lib --release commands; lipo combines simulator libraries; xcodebuild -create-xcframework packages device plus simulator with original C headers.',
  'destination':'Vendor/ZayitSearchPort/build/MaktabahZayitSearch.xcframework',
  'lockQualification':'Original build script does not pass --locked. Focused runner checks pre/post Cargo.lock digest; any new original Apple receipt must bind actual committed dependency bytes and compiler.',
  'executionByQA':False,
 },
 'standardCI':{
  'workflow':'.github/workflows/ios-build.yml','cacheKeySource':cache,
  'restoreKeysInFrameworkStep':False,
  'newSourceImplication':'Corrected Cargo metadata, Rust source and schema change participate in cache key; a previously source-bound matching artifact may be reused, otherwise the original script produces the framework.',
  'artifactName':'ios-build-zayit-xcframework','artifactTar':'MaktabahZayitSearch.xcframework.tar',
  'consumerRestoresSameRunArtifact':True,
  'verifierBoundary':'verify-xcframework.sh checks plist presence/format, two static libraries with device/simulator architectures and original header presence. It does not alone prove new normalization or schema runtime behavior.'
 },
 'currentRetainedArtifactRoute':{
  'admissionModule':'Scripts/CI/local_engine_artifacts.py','review':reviewpath,
  'qualifiedSource':review['qualified_source'],'baselineProducer':review['baseline_engine_producer'],
  'expectedRustTree':review['source_trees']['Vendor/ZayitSearchPort/Rust'],
  'candidateRustTree':candidateRust,'compiledChanges':compiledChanges,
  'retainedArtifact':z['archive'],'retainedNativeProducerSource':z['native_producer_source'],
  'retainedStaticLibraries':{p:x for p,x in z['framework_files'].items()if p.endswith('.a')},
  'sourceGuard':'verify_source requires exact reviewed source tree and original declared compiled input closure; changed new Rust cannot claim this old artifact source qualification.',
  'defaultFocusedRouteGuard':'zayit_build_plan disallows any compiled Rust change without rebuild; rebuild=true currently allows only src/magic_dictionary_index.rs. Normalizer/schema3 is outside that existing reviewed overlay.',
  'requiredOwnerAction':'PRO01 must bind a genuinely rebuilt or independently source-qualified new Apple artifact and approve its exact source/intake route. No guard or approval rule was modified by QA.',
  'observedRootStillOriginalRust':rootComparison['Vendor/ZayitSearchPort/Rust']['observedRootObject']==review['source_trees']['Vendor/ZayitSearchPort/Rust']
 },
 'applicationConsumer':{
  'project':'Maktabah.xcodeproj/project.pbxproj',
  'link':'PBX file reference resolves the local MaktabahZayitSearch.xcframework and the existing app Frameworks build phase links it.',
  'swift':'Original source phase includes validator, bridge, repository and session controller; repository calls original Swift bridge, which calls mzayit_engine_create/search/destroy/string_free C ABI.',
  'sourceVersionBoundary':'Swift schema3 checks and cache stamp do not replace or rebuild the linked native static library.',
 },
 'sharedSDKConsumer':{
  'ownership':'PRO03 shared SDK; read-only route audit only.',
  'package':'Package.swift',
  'explicitBinaryEnvironment':'OTZARIA_ORIGINAL_ZAYIT_XCFRAMEWORK',
  'requirements':'Verified package-relative XCFramework path; Info.plist presence; binary target and original C header module only on iOS.',
  'absentBinaryBehavior':'OtzariaSharedZayitRuntime.isNativeArtifactAvailable false; init throws nativeArtifactUnavailable.',
  'actualRuntime':'Original managed validator, Core lease and repository validateReadOnly call actual native engine only when explicit original artifact is available.',
  'acceptanceLimit':'Package checks of path/plist cannot confer corrected binary source identity; build owner must supply the qualified new artifact.'
 },
 'acceptance':{
  'sourceRouteReviewed':True,'linuxSchema3PacketReviewed':'docs/hq-qa/20261210-group-b/ZAYIT-SCHEMA3-INDEPENDENT-REVIEW.json',
  'newAppleFrameworkBuild':False,'newAppleRuntime':False,'newFullProductionSchema3Index':False,
  'appOrSimulator':False,'physical':False,'sharedSDKNativeConsumer':False,
  'runtimeReplayedByQA':False,'guardChanged':False
 }
}
out=qa/'docs/hq-qa/20261210-group-b';out.mkdir(parents=True,exist_ok=True)
p=out/'ZAYIT-APPLE-ARTIFACT-ROUTE-REVIEW.json'
p.write_text(json.dumps(r,indent=2,ensure_ascii=False)+'\n')
script=out/'review_zayit_apple_artifact_route.py'
script.write_text(pathlib.Path(__file__).read_text())
print(json.dumps({'status':r['status'],'report':str(p),'bytes':p.stat().st_size,'sha256':hashlib.sha256(p.read_bytes()).hexdigest(),'sourceInventoryCount':len(inventory),'upstreamRecord':upstream,'candidateRustTree':candidateRust,'rootRustTree':rootComparison['Vendor/ZayitSearchPort/Rust']['observedRootObject'],'compiledChanges':compiledChanges},ensure_ascii=False))
