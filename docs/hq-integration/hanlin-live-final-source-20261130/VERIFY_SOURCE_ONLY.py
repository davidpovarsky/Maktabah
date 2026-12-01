import ast,copy,datetime,hashlib,json,pathlib,runpy,subprocess
root=pathlib.Path('/home/ubuntu/otzaria-wave3-hanlin-live-binding-20261130');out=pathlib.Path('/home/ubuntu/otzaria-hanlin-live-source-controls-20261130-r1');name='Scripts/CI/runtime27-hanlin-live.py';base='72e1d346e0e2e07b0ee5c6957d0c9f6b98f8863f'
old=subprocess.check_output(['git','show',base+':'+name],cwd=root);new=(root/name).read_bytes();a=ast.parse(old);b=ast.parse(new)
def defs(t):return {x.name:x for x in t.body if isinstance(x,(ast.FunctionDef,ast.ClassDef))}
x,y=defs(a),defs(b);added=sorted(y.keys()-x.keys());changed=sorted(k for k in x.keys()&y.keys() if ast.dump(x[k])!=ast.dump(y[k]))
assert added==['application_source_admission','invocation_options'];assert changed==['bind_original_build','main','source_context'];assert not x.keys()-y.keys()
main=copy.deepcopy(y['main']);idx=[p.arg for p in main.args.kwonlyargs].index('final_product_source');main.args.kwonlyargs.pop(idx);main.args.kw_defaults.pop(idx)
for n in ast.walk(main):
 if isinstance(n,ast.Call) and isinstance(n.func,ast.Name) and n.func.id=='source_context':n.keywords=[k for k in n.keywords if k.arg!='final_product_source']
assert ast.dump(main)==ast.dump(x['main'])
bind=copy.deepcopy(y['bind_original_build'])
for n in ast.walk(bind):
 if isinstance(n,ast.Tuple):n.elts=[e for e in n.elts if not (isinstance(e,ast.Constant) and e.value=='final_product_source')]
assert ast.dump(bind)==ast.dump(x['bind_original_build'])
old_for=next(n for n in x['source_context'].body if isinstance(n,ast.For));new_if=next(n for n in y['application_source_admission'].body if isinstance(n,ast.If));new_for=next(n for n in new_if.body if isinstance(n,ast.For));assert ast.dump(old_for)==ast.dump(new_for)
old_constants=[ast.dump(n) for n in a.body if isinstance(n,(ast.Assign,ast.AnnAssign,ast.Import,ast.ImportFrom))];new_constants=[ast.dump(n) for n in b.body if isinstance(n,(ast.Assign,ast.AnnAssign,ast.Import,ast.ImportFrom))];assert old_constants==new_constants
receipt={'schema':'otzaria.live-source-only-preservation.v1','status':'PASS_SOURCE_AST_PRESERVATION','baseline':base,'baseline_sha256':hashlib.sha256(old).hexdigest(),'candidate_sha256':hashlib.sha256(new).hexdigest(),'added_definitions':added,'changed_definitions':changed,'unchanged_definitions':sorted(k for k in x if k not in changed),'main_delta_only_selected_source_flag':True,'retained_build_delta_only_final_proof_equality':True,'historical_four_tree_predicate_unchanged':True,'imports_and_constants_unchanged':True,'model_and_selector_unchanged':True,'native_provider_or_sdk_execution':False}
(out/'SOURCE_PRESERVATION.json').write_text(json.dumps(receipt,sort_keys=True,indent=2)+'\n')
live=runpy.run_path(str(root/name));head=subprocess.check_output(['git','rev-parse','HEAD'],cwd=root,text=True).strip()
probe={'schema':'otzaria.current-live-source-refusal-observation.v1','observed_utc':datetime.datetime.now(datetime.timezone.utc).isoformat(),'checkout_sha':head,'actual_unchanged_verifier_sha256':hashlib.sha256((root/'Scripts/CI/final_integration_source.py').read_bytes()).hexdigest(),'current_final_manifest_sha256':hashlib.sha256((root/'Scripts/CI/final-integration-source.inputs.json').read_bytes()).hexdigest(),'final_pin_generation':False,'provider_requests':0,'credential_values_read':False,'native_tests':0}
try:
 live['application_source_admission'](head,final_product_source=True)
except Exception as e:
 probe.update(status='ACTUAL_CURRENT_STALE_PROFILE_REFUSED',error_type=type(e).__name__,error=str(e))
else:probe.update(status='UNEXPECTED_CURRENT_PROFILE_ADMITTED')
(out/'CURRENT_STALE_PROFILE_REFUSAL.json').write_text(json.dumps(probe,sort_keys=True,indent=2)+'\n')
print(json.dumps({'preservation':receipt,'current_profile':probe}));assert probe['status']=='ACTUAL_CURRENT_STALE_PROFILE_REFUSED' and probe['error']=='Current product or XCTest trees differ from the reviewed integrated source'
