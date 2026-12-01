import hashlib,json,os,pathlib,stat
state=pathlib.Path('/Users/m1/builds/otzaria-system-integration-20261130/verification/storage-20261130/legacy-products-01-controller-20261130')
base=state/'plan-gc-durable-8956e39e698a4c6785f146f2fdf3c113/attempt-2e3a3c8648f24505af4d4ce634a63fef'
def read(p,limit):
 s=p.lstat();assert stat.S_ISREG(s.st_mode) and s.st_size<=limit
 b=p.read_bytes();assert len(b)==s.st_size
 return json.loads(b),{'path':str(p),'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest()}
v,ref=read(base/'RESULT.json',400000)
assert ref['sha256']=='9070afa1af9a402efc9a19f2998a30b52e7b9a0e40a2f27bbd2d351270d297de'
out={k:x for k,x in v.items() if k!='absenceReconciliation'}
out['result']=ref
out['absenceReconciliation']={k:{'unitAbsent':x['unitAbsent'],'presentCount':len(x['expectedEntriesPresent']),'absentCount':len(x['expectedEntriesAbsent'])} for k,x in v['absenceReconciliation'].items()}
p=base/'products'
proof,pref=read(p/'VERIFIED.json',6*1024**2)
records=proof.pop('restoreManifest')
out['verified']={'reference':pref,**proof,'restoredEntries':len(records)}
for name in ('RESTORE.json','CIPHER_DURABILITY.json','REUSED_PROOFS.json'):
 x,r=read(p/name,65536)
 out[name]={'reference':r,'value':x}
x,r=read(base/'FAILED_RESTORE_CLEANUP.json',10000)
out['scratchCleanup']={'reference':r,'value':x}
x,r=read(state/'INDEX.json',65536)
out['index']={'reference':r,'capsule':x['capsule'],'batches':x['batches']}
source=pathlib.Path(x['source'])
out['currentSourceDescriptors']=[z.name for z in source.iterdir()]
out['currentAbsence']={'originalUnitAbsent':not os.path.lexists(source/'Debug-iphonesimulator'),
 'freshRestoreContainerAbsent':not os.path.lexists(p/'native-restore'),
 'failedRestoreContainerAbsent':not os.path.lexists(base.parent/'attempt-0370e1ddc0e54fbabb03ddcf7b191ccd/products/native-restore')}
out['preservedSourcePointer']=read(source.parent/'Products.archive-index.json',65536)[1]
print(json.dumps(out,sort_keys=True))
