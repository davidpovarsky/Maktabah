import subprocess,pathlib,json,shutil,datetime
paths=['/Users/m1/Library/Caches','/Users/m1/.cache','/Users/m1/.npm','/Users/m1/.gradle','/Users/m1/Library/Developer/Xcode/Archives','/Users/m1/.local/share','/Users/m1/builds']
out={'utc':datetime.datetime.now(datetime.timezone.utc).isoformat(),'disk':dict(zip(['total','used','free'],shutil.disk_usage('/Users/m1'))),'paths':[]}
for p in paths:
 if not pathlib.Path(p).exists():continue
 r=subprocess.run(['/usr/bin/du','-k','-d','1',p],capture_output=True,text=True,timeout=100)
 rows=[]
 for l in r.stdout.splitlines():
  size,sep,name=l.partition('\t')
  if size.isdigit():rows.append({'allocated_kib':int(size),'path':name})
 out['paths'].append({'root':p,'returncode':r.returncode,'top':sorted(rows,key=lambda x:x['allocated_kib'],reverse=True)[:35],'stderr':r.stderr[:1000]})
print(json.dumps(out))
