#!/usr/bin/env python3
import copy,datetime,hashlib,json,pathlib,runpy,subprocess,sys
ROOT=pathlib.Path('/Users/m1/builds/otz-resume-integration-e4c21e0a')
OUT=pathlib.Path('/Users/m1/builds/otz-release-provider-475cf768')
SOURCE='213cde7775f2142b106ab2daa3a50cc52fe159a9'
OLD_SOURCE='0e44d75bf72e4a751671ee186f7365e61fa34552'
MANIFEST='Scripts/CI/final-integration-source.inputs.json'
OLD=OUT/'REVIEW-0e44-ORIGINAL.json'
def require(v,m):
    if not v: raise ValueError(m)
def sha(b): return hashlib.sha256(b).hexdigest()
def git(*a): return subprocess.check_output(['git','-c','gc.auto=0','-C',str(ROOT),*a],timeout=120)
def text(*a): return git(*a).decode().strip()
def raw(p,revision=SOURCE): return git('show',revision+':'+p)
def write(path,value):
    b=(json.dumps(value,ensure_ascii=False,sort_keys=True,indent=2)+'\n').encode()
    require(not path.exists(),'Never overwrite existing review evidence')
    path.write_bytes(b)
    require(path.read_bytes()==b,'Review readback differs')
    return {'path':str(path),'bytes':len(b),'sha256':sha(b)}
old_raw=OLD.read_bytes()
require(sha(old_raw)=='8c5bcae5eadefb9990b54d57f93a7c0963bc0dd21e108a3e564516ffb478e3ba','Original review changed')
review=json.loads(old_raw)
require(review['application_source_sha']==OLD_SOURCE,'Unexpected predecessor')
require(text('rev-parse','HEAD')==SOURCE,'Read exact frozen candidate')
sys.path.insert(0,str(ROOT/'Scripts/CI'))
binding=runpy.run_path(str(ROOT/'Scripts/CI/final_integration_source.py'))
obj=lambda rev,path: binding['source_object'](ROOT,rev,path)
manifest=json.loads(raw(MANIFEST))
require(sha(raw(MANIFEST))==review['previous_manifest_sha256'],'Preceding source manifest changed')
roots=manifest['product_roots']
require(len(review['reviewed_product_delta'])==48,'Unexpected historical review')
for row in review['reviewed_product_delta']:
    require(row['before']==obj(manifest['application_source_sha'],row['path']),'Previous reviewed input changed: '+row['path'])
    require(row['after']==obj(SOURCE,row['path']),'Retained component changed: '+row['path'])
source_delta=text('diff','--name-only',OLD_SOURCE,SOURCE,'--',*roots).splitlines()
path='Source/Sefaria/Downloads/SefariaPackageManager.swift'
require(source_delta==[path],'Unexpected additional product delta')
require(sha(raw(path))=='dc4639eb97820030e4d3ddb6779e0c8394bd2397c8c6432105f103e8520e92f6','Accepted Sefaria source changed')
component='release_sefaria_install_cancellation_ab0863b0'
revision='ab0863b01dafcbd4923356688bc81a23756df458'
require(obj(revision,path)==obj(SOURCE,path),'Not exact accepted component')
require(component not in review['new_components'] and component not in manifest['accepted_components'],'Component attribution already exists')
review['new_components'][component]=revision
review['reviewed_product_delta'].append({'path':path,'before':obj(manifest['application_source_sha'],path),'after':obj(SOURCE,path),'component':component,'adoption':'UNCHANGED_COMPONENT_OBJECT','reason':'Exact integrated original Sefaria installer cancellation ownership leaf ab0863b0 (original f6325a7); forwards caller cancellation to the existing install task and checks before atomic publication without changing the commit/persist boundary. Previously accepted native component controls: 14/14 and 114 assertions, baseline 5 pass/9 fail; no native app or full UI acceptance is claimed.'})
review['reviewed_product_delta'].sort(key=lambda x:x['path'])
actual=text('diff','--name-only',manifest['application_source_sha'],SOURCE,'--',*roots).splitlines()
require([x['path'] for x in review['reviewed_product_delta']]==sorted(set(actual)),'Review differs from exact complete delta')
review['application_source_sha']=SOURCE
review['application_trees']={p:text('rev-parse',SOURCE+':'+p) for p in roots}
review['native_test_tree']=text('rev-parse',SOURCE+':Maktabah-iOSNativeTests')
require(review['reviewed_native_test_delta']==[] and text('diff','--name-only',manifest['application_source_sha'],SOURCE,'--','Maktabah-iOSNativeTests')=='','Native acceptance source unexpectedly changed')
for name,rev in review['new_components'].items():
    git('merge-base','--is-ancestor',rev,SOURCE)
    require(name not in manifest['accepted_components'],'Prior accepted attribution cannot be replaced')
transition=binding['application_vendor_transition'](ROOT,SOURCE,review['reviewed_vendor_source'])
provenance=['Scripts/CI/final_integration_source.py','Scripts/CI/reviewed_system_vendor.py','Scripts/CI/reviewed-system-vendor.inputs.json']
for p in transition['profile_input_paths']:
    if p not in provenance: provenance.append(p)
require(review['profile_input_additions']==provenance and len(provenance)==118,'Original ordered provenance contract changed')
for p in provenance: raw(p)
review['project_review_scope']='Original R5 continuation from retained 77a8 manifest/application 2c6. Preserve the preceding 48 exact reviewed product rows and all accepted components; additionally adopt exact Sefaria cancellation leaf ab0863b0 with original 14/14 component evidence. Full product delta from previous binding is 49 rows. Canonical project, Vendor and native/UI test trees are unchanged. Fresh original three-recipe provider derivation for the current Sefaria tree was published in c32fbbb/7b0f7db and intaken into this candidate; no provider recipes or assertion controls changed. Retain the exact 118 ordered profile provenance paths emitted by the original selected15 transition. HQ12 original cold/retry bundle-order repair is committed and the retry helper checks its own committed bytes; no alternate provider, editor, SDK, catalogue, generated project, source whitelist or verifier change. This review authorizes only original source metadata regeneration for frozen 213cde. Actual original cold preparation must preserve predecessor outputs and physical DerivedData; it cannot reuse absent npm/SPM physical inputs or historical capture identities. Native app, Study22, data safety, three editors, extensions, Release, Archive, IPA and TestFlight require actual current execution.'
require(review['build_input_updates']=={},'Unexpected build policy update')
provider=json.loads(raw('Scripts/CI/study-original-provider-derivation.inputs.json'))
review_path=OUT/'REVIEW-213cde7775f2.json'
record=write(review_path,review)
evidence={'schema':'otzaria.release-first-source-review-validation/1','at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'status':'REVIEWED_SOURCE_READY_FOR_ORIGINAL_PREPARER','candidate':SOURCE,'source_review':record,'original_review':{'path':str(OLD),'sha256':sha(old_raw)},'retained_product_rows':48,'added_product_rows':1,'total_product_rows':49,'native_test_delta':[],'new_component_count':len(review['new_components']),'ordered_profile_provenance_count':len(provenance),'application_trees':review['application_trees'],'native_test_tree':review['native_test_tree'],'previous_manifest_sha256':review['previous_manifest_sha256'],'source_provider_contract_sha256':sha(raw('Scripts/CI/study-original-provider-derivation.inputs.json')),'hq12_dispatcher_sha256':sha(raw('Scripts/CI/hq-stage2-focused-apple.py')),'hq12_retry_adapter_sha256':sha(raw('Scripts/CI/prepared_embedded_bundle.py')),'product_source_matches_latest_92ae':text('diff','--name-only','92ae5ec5da219425e263dabd96199913cd42cd6b',SOURCE,'--',*roots)=='','original_preparer_run':False,'consumer_mutated':False,'native_ui_executed':False,'archive':False,'upload':False}
evidence_record=write(OUT/'REVIEW-213cde7775f2-VALIDATION.json',evidence)
print(json.dumps({'review':record,'validation':evidence_record,'status':evidence['status'],'product_rows':49,'profile_provenance_count':118,'consumer_mutated':False},ensure_ascii=False))
