import pathlib,json,hashlib,tarfile,stat,datetime,os
root=pathlib.Path('/Users/m1/builds/otz-editor-unavailable-observation01-e4c21e0a')
ev=root/'evidence';dest=ev/'receipt-export-01';assert not dest.exists();dest.mkdir()
admittedForLease=json.loads((ev/'ADMITTED01.json').read_text())
(ev/'LEASE-FINAL.json').write_bytes(pathlib.Path(admittedForLease['lease']).read_bytes())
(ev/'PRIOR46-LEASE-FINAL.json').write_bytes(pathlib.Path('/Users/m1/.local/state/mac-storage/leases/55641a8e90c31f85aceaec94.json').read_bytes())
paths=[p for p in ev.rglob('*') if p.is_file() and 'module-cache' not in p.parts and dest not in p.parents]
packet=root/'source/Tests/HQ/unified-editors/unavailable-close/observation-inputs-01'
paths += [p for p in packet.rglob('*') if p.is_file()]
rows=[]
for p in sorted(paths):
 s=p.stat();rows.append({'path':str(p.relative_to(root)),'bytes':s.st_size,'mode':stat.S_IMODE(s.st_mode),'sha256':hashlib.sha256(p.read_bytes()).hexdigest()})
manifest={'schema':'otzaria-native-raw-evidence/v1','source':'e3376a4ebd1b7bcf5136145ff2307e6727d5a40b','files':rows,
'exclusions':['Only regenerated compiler module-cache; all source packets, raw logs, binary, leases and original supervisor included'],'retirementEligible':False}
mp=dest/'NATIVE-RAW-MANIFEST.json';mp.write_text(json.dumps(manifest,indent=2)+'\n')
archive=dest/'editor-unavailable-observation01-e4c21e0a.tar.gz'
with tarfile.open(archive,'w:gz') as t:
 for row in rows:t.add(root/row['path'],arcname=row['path'],recursive=False)
 t.add(mp,arcname='NATIVE-RAW-MANIFEST.json',recursive=False)
with tarfile.open(archive,'r:gz') as t:
 for row in rows:
  m=t.getmember(row['path']);b=t.extractfile(m).read()
  assert len(b)==row['bytes'] and hashlib.sha256(b).hexdigest()==row['sha256']
  assert m.mode==row['mode']
result=json.loads((ev/'native-attempt01/RESULT.json').read_text())
admission=json.loads((ev/'ADMISSION01.json').read_text());admitted=json.loads((ev/'ADMITTED01.json').read_text())
lease=json.loads(pathlib.Path(admitted['lease']).read_text())
out={'status':'LOCAL_RAW_ARCHIVE_VERIFIED','archive':str(archive),'bytes':archive.stat().st_size,'sha256':hashlib.sha256(archive.read_bytes()).hexdigest(),
 'manifest':str(mp),'manifestSHA256':hashlib.sha256(mp.read_bytes()).hexdigest(),'fileCount':len(rows),'logicalBytes':sum(x['bytes'] for x in rows),
 'result':{k:result.get(k) for k in ['status','PASS','FAIL','assertions','startedAt','endedAt','elapsedSeconds','inputFilesUnchanged','NOT_RUN','SKIP']},
 'commands':[{k:r.get(k) for k in ['phase','exit','elapsedSeconds']} for r in result['commands'][:2]],
 'admitted':admitted,'leaseTerminal':{k:lease.get(k) for k in ['state','exit_code','finished','estimate_incremental_bytes','child_pid']},
 'admission':{k:admission.get(k) for k in ['before_bytes','required_with_live_peers','peers','observed_free_inactive_speculative_bytes','actual_native_processes','active_compilers','process_inventory_exit']}}
(dest/'LOCAL-READBACK.json').write_text(json.dumps(out,indent=2)+'\n')
print(json.dumps(out))
