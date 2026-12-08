import pathlib,subprocess,json,hashlib,base64,copy,ast,sys
w=pathlib.Path('/Users/m1/builds/otz-original-namespace-475cf768/source')
packet=json.loads(sys.argv[1])
base='49f107bfcbaab2007eb7f1925fb96f658c35baaf'
assert subprocess.check_output(['git','-C',str(w),'rev-parse','HEAD'],text=True).strip()==base
assert not subprocess.check_output(['git','-C',str(w),'status','--porcelain'],text=True).strip()
subprocess.run(['git','-C',str(w),'switch','-c','otz/sdk-source-binding-475cf768'],check=True)
out=w.parent/'sdk-source-binding01';out.mkdir(exist_ok=False)
result_raw=base64.b64decode(packet['result_base64'],validate=True)
assert hashlib.sha256(result_raw).hexdigest()=='7a31d2884d01a9db4f05c9de22b8afb38b281157802c0ad4063a3dab5faaf1c3'
receipt=json.loads(result_raw)
(out/'ORIGINAL-API-REBIND-RESULT.json').write_bytes(result_raw)
paths={'contract':receipt['contract']['path'],'admission':receipt['admission']['path'],'review':'Scripts/CI/local-application-sdk-ownership-review-f34d0ffe.json','helper':'Scripts/CI/original_editor_application_ownership.py'}
old={k:(w/p).read_bytes() for k,p in paths.items()}
assert hashlib.sha256(old['contract']).hexdigest()==receipt['contract']['before_sha256']
assert hashlib.sha256(old['admission']).hexdigest()==receipt['admission']['before_sha256']
new={'contract':base64.b64decode(packet['contract_base64'],validate=True)}
d=packet['admission_exact_delta'];assert packet['postimages_physically_verified'] and d['occurrences']==1
assert old['admission'].count(d['old_digest'].encode())==1
new['admission']=old['admission'].replace(d['old_digest'].encode(),d['new_digest'].encode(),1)
for name in ['contract','admission']:
 assert hashlib.sha256(new[name]).hexdigest()==receipt[name]['after_sha256']
old_review=json.loads(old['review']);old_config=json.loads(old['admission']);config=json.loads(new['admission'])
sys.path.insert(0,str(w/'Scripts/CI'))
import original_editor_application_ownership as original
assert original.selected(old_config)
assert original.REVIEW==old_review
assert original.digest(w/paths['review'])==original.REVIEW_SHA256==hashlib.sha256(old['review']).hexdigest()
assert old_review['admission']['sha256']==hashlib.sha256(old['admission']).hexdigest()
assert old_review['admission']['bytes']==len(old['admission'])
assert old_review['admission']['canonical_sha256']==original.value_digest(old_config)
assert old_review['source_contract']==old_config['shared_runtime']['host_application_source_contract']
review=copy.deepcopy(old_review)
review['admission']['sha256']=hashlib.sha256(new['admission']).hexdigest()
review['admission']['bytes']=len(new['admission'])
review['admission']['canonical_sha256']=original.value_digest(config)
review['source_contract']['sha256']=hashlib.sha256(new['contract']).hexdigest()
new['review']=(json.dumps(review,sort_keys=True,indent=2)+'\n').encode()
before_pin=original.REVIEW_SHA256;after_pin=hashlib.sha256(new['review']).hexdigest()
assert old['helper'].count(before_pin.encode())==1
new['helper']=old['helper'].replace(before_pin.encode(),after_pin.encode(),1)
before_tree=ast.parse(old['helper']);after_tree=ast.parse(new['helper'])
for tree in (before_tree,after_tree):
 for node in tree.body:
  if isinstance(node,ast.Assign) and any(isinstance(x,ast.Name) and x.id=='REVIEW_SHA256' for x in node.targets):
   node.value=ast.Constant(value='REVIEWED_METADATA_DIGEST')
assert ast.dump(before_tree,include_attributes=False)==ast.dump(after_tree,include_attributes=False)
def delta(a,b,base=''):
 if isinstance(a,dict) and isinstance(b,dict):
  z=[]
  for k in sorted(a.keys()|b.keys()):
   if k not in a or k not in b:z.append(base+'/'+k)
   else:z+=delta(a[k],b[k],base+'/'+k)
  return z
 return [] if a==b else [base]
assert delta(json.loads(old['contract']),json.loads(new['contract']))==receipt['contract']['changed_fields']
assert delta(old_config,config)==receipt['admission']['changed_fields']
expected_review_delta=['/admission/canonical_sha256','/admission/sha256','/source_contract/sha256']
assert delta(old_review,review)==expected_review_delta
assert review['admission']['bytes']==old_review['admission']['bytes']
(out/'PREVIOUS-OWNERSHIP-REVIEW.json').write_bytes(old['review'])
(out/'PREVIOUS-OWNERSHIP-HELPER.py').write_bytes(old['helper'])
for name,path in paths.items():
 assert (w/path).read_bytes()==old[name]
 (w/path).write_bytes(new[name])
scope={'schema':'otzaria.current-shared-sdk-binding-review/1','status':'EXACT_CURRENT_METADATA_REBOUND_ORIGINAL_CONTROLS_PENDING','base_source':base,'original_api_packet_sha256':hashlib.sha256(result_raw).hexdigest(),'original_api_packet_path':'/Users/m1/builds/otz-integration-sdk-82e3b3e5/original-editor-cohort-review/release-first-475cf768-application-rebind01','files':{paths[k]:{'before_bytes':len(old[k]),'before_sha256':hashlib.sha256(old[k]).hexdigest(),'after_bytes':len(new[k]),'after_sha256':hashlib.sha256(new[k]).hexdigest()} for k in paths},'contract_changed_fields':receipt['contract']['changed_fields'],'admission_changed_fields':receipt['admission']['changed_fields'],'ownership_review_changed_fields':expected_review_delta,'helper_change':'Exactly one REVIEW_SHA256 literal; AST otherwise identical','unchanged_producer':old_review['configuration'],'unchanged_qualification_canonical_sha256':old_review['qualification_canonical_sha256'],'unchanged_ownership_canonical_sha256':old_review['ownership_canonical_sha256'],'unchanged_control_sha256':old_review['execution_control_sha256'],'unchanged_postbuild_sha256':old_review['postbuild_execution_sha256'],'native_acceptance':False,'new_sdk_runtime_acceptance':False,'application_compile':'NOT_RUN','consumer_written':False}
(out/'BINDING-REVIEW.json').write_text(json.dumps(scope,sort_keys=True,indent=2)+'\n')
print(json.dumps({'status':scope['status'],'review_sha256':after_pin,'admission_canonical_sha256':review['admission']['canonical_sha256'],'four_paths':scope['files'],'evidence':str(out)},indent=2))
