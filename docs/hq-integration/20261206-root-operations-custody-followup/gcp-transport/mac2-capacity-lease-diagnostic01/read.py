import sys,inspect,json,pathlib,collections
sys.dont_write_bytecode=True
sys.path.insert(0,'/Users/m1/.local/share/mac-storage')
import mac_storage as m,storage_pressure_v4 as p
print(json.dumps({'download_dedup':inspect.getsource(p.download_dedup),'load':inspect.getsource(m.load),'snapshot':inspect.getsource(m.snapshot),'leases':inspect.getsource(m.leases)}))
rows=[]
for f in (m.STATE/'leases').glob('*.json'):
 j=m.load(f)
 if not j or j.get('state')!='finished' or j.get('exit_code') is None:continue
 actual=m.STATE/'leases'/(str(j.get('job_key'))+'.json');current=m.load(actual)
 if current!=j:
  diff=sorted(k for k in set(j)|set(current or {}) if j.get(k)!=(current or {}).get(k))
  rows.append({'record_file':f.name,'canonical_file':actual.name,'canonical_exists':actual.exists(),'job_key':j.get('job_key'),'project':j.get('project'),'different_keys':diff,'canonical_state':(current or {}).get('state'),'record_state':j.get('state')})
print(json.dumps({'unequal_lease_record_count':len(rows),'rows':rows[:60]}))
