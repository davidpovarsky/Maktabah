import contextlib,datetime,fcntl,hashlib,importlib.util,io,json,os,pathlib,stat,sys
sys.dont_write_bytecode=True
scope_id=int(sys.argv[1]);assert 1<=scope_id<=15
base=pathlib.Path("/Users/m1/builds/otzaria-system-integration-20261130/verification/storage-20261130")
group="legacy-products-staging-20261130" if scope_id<=6 else "legacy-additional-products-staging-20261130"
stage=base/group
stage_sha="7305e25acc7e2c61ca036c51ca4af199cb413ac261d772b75b0a61f0f7fe0d8e" if scope_id<=6 else "bf082d78e91f56ba904bf2b389c301fe96e62e47a026b9085cab1556b64d6dfd"
proposal_sha="9b5ecc85f696870f130d39a8ac55024aa48477a1f17301cbf04fdc18d212a4b8" if scope_id<=6 else "95a9a4a149f7787c519ab03d5b6dbcdbca63a25989b0d4dddec9d1afe4fea0b1"
def exact(path,expected):
 data=path.read_bytes()
 if hashlib.sha256(data).hexdigest()!=expected:raise RuntimeError("exact source/receipt changed: "+str(path))
 return data
assert os.getuid()==501 and base.resolve(strict=True)==base and all(not p.is_symlink() for p in [base,*base.parents])
s=json.loads(exact(stage/"STAGE.json",stage_sha));p=json.loads(exact(stage/"PROPOSAL.json",proposal_sha))
row=next(x for x in p["scopes"] if x["id"]==scope_id)
state=pathlib.Path(row["state"]);code=state/("code-"+row["controllerSHA256"][:16])
assert state==base/("legacy-products-%02d-controller-20261130"%scope_id)
exact(code/"controller.py",row["controllerSHA256"])
for name,h in p["helpers"].items():exact(code/name,h)
exact(state/"QUALIFIED_INVENTORY.json",row["inventorySHA256"])
assert not list(state.glob("plan-*")),"an earlier preparation already exists; retain and inspect it"
sys.path.insert(0,str(code))
spec=importlib.util.spec_from_file_location("qualified_products_controller_%02d"%scope_id,code/"controller.py")
mod=importlib.util.module_from_spec(spec);sys.modules[spec.name]=mod;spec.loader.exec_module(mod)
assert str(mod.SOURCE)==row["source"] and mod.STATE==state and mod.INVENTORY_SHA==row["inventorySHA256"]
started=datetime.datetime.now(datetime.timezone.utc).isoformat();out=io.StringIO()
with (state/"stream-owner.lock").open("a") as owner:
 fcntl.flock(owner.fileno(),fcntl.LOCK_EX|fcntl.LOCK_NB)
 with mod.maintenance_locks():
  before=mod.free_bytes();assert before>=2147483648+67108864,"insufficient space for bounded native preparation and 2GiB margin"
  with contextlib.redirect_stdout(out):mod.prepare(None)
  original=json.loads(out.getvalue());plan_path=pathlib.Path(original["plan"])
  assert plan_path.parent.parent==state and plan_path.name=="PLAN.json"
  plan=json.loads(exact(plan_path,original["sha256"]))
  assert plan["state"]=="PREPARED_NO_TRANSFER_OR_DELETION" and plan["units"]==["Debug-iphonesimulator"]
  assert plan["source"]==row["source"] and plan["logicalBytes"]==row["logicalWholeUnitBytes"]
  assert plan["sourceInventorySHA256"]==row["inventorySHA256"]
  after=mod.free_bytes();assert after>=2147483648,"native preparation depleted required margin"
print(json.dumps({"scope":scope_id,"state":"EXACT_ORIGINAL_NATIVE_PREPARE_COMPLETE_NO_TRANSFER_OR_DELETION","startedAt":started,"finishedAt":datetime.datetime.now(datetime.timezone.utc).isoformat(),"originalPrepare":original,"proposalSHA256":proposal_sha,"stageReceiptSHA256":stage_sha,"controllerSHA256":row["controllerSHA256"],"sourceInventorySHA256":row["inventorySHA256"],"sourceManifestSHA256":plan["sourceManifestSHA256"],"directoryMetadataSHA256":plan["directoryMetadataSHA256"],"preservedDescriptors":plan["preservedDescriptors"],"sourceAssociation":plan["sourceAssociation"],"restorationBudgetBytes":plan["restorationBudgetBytes"],"admissionReserveBytes":plan["admissionReserveBytes"],"wholeUnitLogicalBytes":plan["logicalBytes"],"entryCount":plan["entries"],"admittedAtPreparation":plan["admittedAtPreparation"],"freeBeforeBytes":before,"freeAfterBytes":after,"archiveCalls":0,"deletions":0,"bothLocksHeldDuringPrepare":True,"nativeOrSigningAcceptance":False},sort_keys=True))
