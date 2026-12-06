#!/usr/bin/env python3
"""Mac runner storage supervisor. Runs as m1, never removes source or retained products."""
import storage_pressure_v4 as pressure_v4
import storage_retire_v4 as retire_v4
import argparse, collections, ctypes, datetime, fcntl, hashlib, json, os, pathlib, plistlib, re, shutil, signal, sqlite3, stat, subprocess, sys, time, uuid
P=pathlib.Path
HOME=P('/Users/m1')
ROOT=HOME/'builds'
CACHE=HOME/'caches'
STATE=HOME/'.local/state/mac-storage'
MANAGED=CACHE/'managed'
SHARED=MANAGED/'packages'
GIB=1024**3
WARN=100*GIB
URGENT=50*GIB
TARGET=200*GIB
LABEL='com.scaleway.mac-storage'
DENY=('preserv','retain','custody','backup','archive','handoff','evidence','receipt','sealed','pinned','keychain','credential','secret','signing','private_keys')
COMPILER={'Index.noindex','ModuleCache.noindex','SDKStatCaches.noindex','CompilationCache.noindex','SDKExplicitPrecompiledModules','Intermediates.noindex'}
PRUNE={'.git','node_modules','SourcePackages','Pods','vendor','Vendor','Products','Logs','TestResults','checkouts','repositories'}
PY='/opt/homebrew/opt/python@3.12/libexec/bin/python3'
def init():
 for p in (STATE,STATE/'leases',STATE/'locks',MANAGED,SHARED,MANAGED/'derived',MANAGED/'sources'):
  p.mkdir(mode=0o700,parents=True,exist_ok=True)
def free():return shutil.disk_usage(str(ROOT)).free
def utc():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def atomic(p,obj):
 p=P(p);tmp=p.with_name('.'+p.name+'.'+uuid.uuid4().hex)
 with tmp.open('w') as f:json.dump(obj,f,ensure_ascii=False);f.write('\n');f.flush();os.fsync(f.fileno())
 os.replace(tmp,p)
def log(row):
 row={'at':utc(),**row}
 with (STATE/'audit.jsonl').open('a') as f:f.write(json.dumps(row,ensure_ascii=False)+'\n')
def cmd(args,timeout=20):
 return subprocess.run(list(map(str,args)),capture_output=True,text=True,timeout=timeout)
def ok(args,timeout=20):
 r=cmd(args,timeout)
 if r.returncode:raise RuntimeError('command failed: '+str(args[0]))
 return r.stdout
def load(p):
 try:return json.loads(P(p).read_text())
 except (OSError,ValueError):return None
def alive(pid):
 try:os.kill(int(pid),0);return True
 except (ProcessLookupError,ValueError,TypeError):return False
 except PermissionError:return True
def leases():
 result=[]
 for p in (STATE/'leases').glob('*.json'):
  j=load(p)
  if isinstance(j,dict) and j.get('state')=='running' and (alive(j.get('pid')) or alive(j.get('child_pid'))):result.append(j)
 return result
def within(p,root):
 try:return os.path.commonpath((str(p),str(root)))==str(root)
 except ValueError:return False
def protected(p):
 return any(any(t in s.lower() for t in DENY) for s in P(p).parts)
def snapshot():
 p=cmd(['/bin/ps','-axww','-o','args='],15)
 l=cmd(['/usr/sbin/lsof','-nP','-F','n'],35)
 # lsof often exits 1 despite returning useful open-file records.
 if p.returncode or not p.stdout or not l.stdout or not any(s.startswith('n/') for s in l.stdout.splitlines()):
  raise RuntimeError('process/open-file inventory unavailable; fail closed')
 return p.stdout,l.stdout,leases()
def busy(path,snap,related=None):
 p=str(path);args,files,active=snap
 if p in args or ('n'+p+'\n') in files or ('n'+p+'/') in files:return True
 for j in active:
  for k in ('workspace','derived','sources','packages'):
   q=j.get(k)
   if q and (within(p,q) or within(q,p)):return True
 if related and related!=p and (related in args or ('n'+related+'/') in files):return True
 return False
def cache_owner(p):
 p=P(p)
 for root in (MANAGED/'derived',CACHE/'DerivedData',HOME/'Library/Developer/Xcode/DerivedData',ROOT):
  if within(p,root):
   parts=p.relative_to(root).parts
   return str(root/parts[0]) if parts else str(root)
 return str(p.parent)
def pinned(p):
 p=P(p)
 for q in (p,*p.parents):
  if q==HOME:break
  if any((q/n).exists() for n in ('.storage-pin','.storage-keep','.storage-active')):return True
 return False
def under_build(p):
 return within(p,ROOT) or within(p,CACHE) or within(p,HOME/'Library/Developer/Xcode/DerivedData')
def tree_info(path):
 total=0;last=0;count=0
 d0=os.lstat(path).st_dev
 for r,ds,fs in os.walk(path,followlinks=False):
  s=os.lstat(r)
  if s.st_dev!=d0 or os.path.ismount(r):raise ValueError('mount')
  last=max(last,s.st_mtime_ns,s.st_ctime_ns);count+=1
  for d in ds:
   q=P(r)/d
   if q.is_symlink():raise ValueError('directory symlink')
  for f in fs:
   s=os.lstat(P(r)/f)
   if s.st_dev!=d0 or not (stat.S_ISREG(s.st_mode) or stat.S_ISLNK(s.st_mode)):raise ValueError('unexpected file')
   last=max(last,s.st_mtime_ns,s.st_ctime_ns)
   total+=s.st_blocks*512
   count+=1
 return total,last,count
def cache_candidates(roots,age,deadline,snap):
 now=time.time_ns();out=[]
 for top in roots:
  if time.monotonic()>deadline:break
  if not top.is_dir() or top.is_symlink():continue
  for r,ds,fs in os.walk(top,followlinks=False):
   if time.monotonic()>deadline:return out
   p=P(r)
   if len(p.relative_to(top).parts)>12:ds[:]=[];continue
   ds[:]=[d for d in ds if d not in PRUNE and not (p/d).is_symlink() and not d.endswith(('.app','.xcarchive','.xcresult','.framework','.xcframework','.dSYM')) and not protected(p/d)]
   for d in list(ds):
    if d not in COMPILER:continue
    q=p/d;ds.remove(d)
    if d=='Intermediates.noindex' and p.name!='Build' and p.name!='out':continue
    if not under_build(q) or protected(q) or q.is_symlink() or pinned(q) or busy(q,snap,cache_owner(q)):continue
    try:
     if now-max(q.stat().st_mtime_ns,q.stat().st_ctime_ns)<age*10**9:continue
     size,last,count=tree_info(q)
     if size>=16*1024**2 and now-last>=age*10**9:out.append((size,last,count,q))
    except (OSError,ValueError):pass
 return out
def clean_caches(roots,age,deadline,apply,events):
 snap=snapshot()
 rows=cache_candidates(roots,age,time.monotonic()+max(1,(deadline-time.monotonic())*0.48),snap)
 for size,last,count,p in sorted(rows,key=lambda v:v[0],reverse=True):
  if time.monotonic()>deadline or (apply and free()>=WARN):break
  if not apply:
   events.append({'action':'candidate-cache','path':str(p),'allocated_bytes':size});continue
  try:
   snap=snapshot()
   # A lease on any ancestor, current build arguments or open file protects this cache.
   # For legacy paths only allow known compiler-generated names; preserve all products/logs.
   if busy(p,snap,cache_owner(p)) or pinned(p) or tree_info(p)!=(size,last,count):continue
   if not under_build(p) or protected(p) or p.name not in COMPILER:continue
   b=free();shutil.rmtree(p)
   row={'action':'remove-regenerable-cache','path':str(p),'allocated_bytes':size,'free_delta':free()-b}
   events.append(row);log(row)
  except (OSError,ValueError,RuntimeError,subprocess.TimeoutExpired) as e:events.append({'action':'skip-cache','path':str(p),'reason':type(e).__name__})
# APFS copy-on-write cloning for immutable duplicates, preserving mode/flags/xattrs/ACL/mtime/birthtime.
lib=ctypes.CDLL(None,use_errno=True)
clone=lib.clonefile;clone.argtypes=[ctypes.c_char_p,ctypes.c_char_p,ctypes.c_int];clone.restype=ctypes.c_int
class AttrList(ctypes.Structure):
 _fields_=[('bitmapcount',ctypes.c_ushort),('reserved',ctypes.c_ushort),('commonattr',ctypes.c_uint32),('volattr',ctypes.c_uint32),('dirattr',ctypes.c_uint32),('fileattr',ctypes.c_uint32),('forkattr',ctypes.c_uint32)]
alist=AttrList(5,0,0x00000200,0,0,0,0)
lib.getattrlist.argtypes=[ctypes.c_char_p,ctypes.c_void_p,ctypes.c_void_p,ctypes.c_size_t,ctypes.c_ulong]
lib.setattrlist.argtypes=[ctypes.c_char_p,ctypes.c_void_p,ctypes.c_void_p,ctypes.c_size_t,ctypes.c_ulong]
def birth(p):
 b=ctypes.create_string_buffer(20)
 if lib.getattrlist(os.fsencode(p),ctypes.byref(alist),b,20,1):raise OSError(ctypes.get_errno(),'getattrlist')
 return b.raw[4:20]
def setbirth(p,b):
 v=ctypes.create_string_buffer(b,16)
 if lib.setattrlist(os.fsencode(p),ctypes.byref(alist),v,16,1):raise OSError(ctypes.get_errno(),'setattrlist')
def attrs(p):
 r=cmd(['/usr/bin/xattr','-lx',p],10)
 if r.returncode:raise OSError('xattr')
 return r.stdout
def acl(p):
 r=cmd(['/bin/ls','-lde',p],10)
 if r.returncode:raise OSError('acl')
 return r.stdout.splitlines()[1:]
def identity(s):return (s.st_ino,s.st_size,s.st_mtime_ns,s.st_ctime_ns,s.st_mode,s.st_uid,s.st_gid,s.st_flags)
def meta(s):return (s.st_size,s.st_mode,s.st_uid,s.st_gid,s.st_flags)
def sha(p):
 h=hashlib.sha256()
 with open(p,'rb') as f:
  for b in iter(lambda:f.read(8*1024**2),b''):h.update(b)
 return h.digest()
def sample(p,n):
 with open(p,'rb') as f:
  a=f.read(65536);f.seek(max(0,n//2-32768));b=f.read(65536);f.seek(-min(n,65536),2);c=f.read(65536)
 return hashlib.sha256(a+b+c).digest()
def clone_exact(src,dst,srcid,dstid,digest,guard=lambda:True):
 s=os.lstat(dst);c=os.lstat(src)
 if identity(s)!=dstid or identity(c)!=srcid or meta(s)!=meta(c) or attrs(dst)!=attrs(src) or acl(dst)!=acl(src):return False
 btime=birth(dst);tmp=dst.with_name(dst.name+'.storageclone-'+uuid.uuid4().hex[:10])
 try:
  if clone(os.fsencode(src),os.fsencode(tmp),0):raise OSError(ctypes.get_errno(),'clonefile')
  if birth(tmp)!=btime:setbirth(tmp,btime)
  if sha(tmp)!=digest or attrs(tmp)!=attrs(dst) or acl(tmp)!=acl(dst) or birth(tmp)!=btime:raise OSError('verification failed')
  os.utime(tmp,ns=(s.st_atime_ns,s.st_mtime_ns),follow_symlinks=False)
  if meta(os.lstat(tmp))!=meta(s) or os.lstat(tmp).st_mtime_ns!=s.st_mtime_ns:raise OSError('metadata mismatch')
  if identity(os.lstat(dst))!=dstid or identity(os.lstat(src))!=srcid or not guard():return False
  os.replace(tmp,dst);return True
 finally:
  if tmp.exists():tmp.unlink()
def db_open():
 db=sqlite3.connect(STATE/'clones.sqlite3')
 db.execute('CREATE TABLE IF NOT EXISTS seen (path TEXT PRIMARY KEY, signature TEXT NOT NULL)')
 db.execute('CREATE TABLE IF NOT EXISTS imported (path TEXT PRIMARY KEY, stamp INTEGER)')
 db.execute('CREATE TABLE IF NOT EXISTS scan_queue (id INTEGER PRIMARY KEY, category TEXT NOT NULL, path TEXT NOT NULL, UNIQUE(category,path))')
 db.execute('CREATE INDEX IF NOT EXISTS scan_queue_category ON scan_queue(category,id)')
 db.execute('CREATE TABLE IF NOT EXISTS scan_generation (category TEXT PRIMARY KEY, generation INTEGER NOT NULL)')
 db.execute('CREATE TABLE IF NOT EXISTS inventory (category TEXT NOT NULL,path TEXT NOT NULL,group_key TEXT NOT NULL,size INTEGER NOT NULL,signature TEXT NOT NULL,generation INTEGER NOT NULL,PRIMARY KEY(category,path))')
 db.execute('CREATE INDEX IF NOT EXISTS inventory_groups ON inventory(category,group_key)')
 db.commit()
 return db
def sig(s):return json.dumps(identity(s))
def import_history(db):
 # Old runs already verified these exact paths. Import only if their inode has not
 # changed after the historical receipt file's final modification.
 for f in (HOME/'disk-relief-20261126').glob('*dedup-*.jsonl'):
  try:
   stamp=f.stat().st_mtime_ns
   if db.execute('SELECT stamp FROM imported WHERE path=?',(str(f),)).fetchone()==(stamp,):continue
   for line in f.open():
    try:
     j=json.loads(line);p=P(j['path']);s=p.lstat()
     if s.st_ctime_ns<=stamp and stat.S_ISREG(s.st_mode) and s.st_size==j['bytes']:
      db.execute('INSERT OR IGNORE INTO seen VALUES (?,?)',(str(p),sig(s)))
    except (OSError,ValueError,KeyError):pass
   db.execute('INSERT OR REPLACE INTO imported VALUES (?,?)',(str(f),stamp))
  except OSError:pass
 db.commit()
def sim_states():
 r=cmd(['/usr/bin/xcrun','simctl','list','devices','-j'],20)
 if r.returncode:raise RuntimeError('simulator state unavailable')
 return {d['udid']:d['state'] for ds in json.loads(r.stdout)['devices'].values() for d in ds}
SIM=HOME/'Library/Developer/CoreSimulator/Devices'
def inventory_scan(db,category,roots,deadline,elig,descend,isbusy,snap,cut):
 # Breadth-first traversal persisted in SQLite; a time budget cannot starve later
 # workspaces.  Unfinished scans resume at their exact directory on the next run.
 allowed=[p for p in roots if p.is_dir() and not p.is_symlink()]
 def in_scope(p):
  return any(within(p,r) for r in allowed)
 pending=db.execute('SELECT COUNT(*) FROM scan_queue WHERE category=?',(category,)).fetchone()[0]
 prior=db.execute('SELECT generation FROM scan_generation WHERE category=?',(category,)).fetchone()
 generation=prior[0] if prior else 0
 if not pending:
  generation+=1
  db.execute('INSERT OR REPLACE INTO scan_generation VALUES (?,?)',(category,generation))
  db.executemany('INSERT OR IGNORE INTO scan_queue(category,path) VALUES (?,?)',[(category,str(p)) for p in allowed])
  db.commit()
 visited=0
 while time.monotonic()<deadline:
  row=db.execute('SELECT id,path FROM scan_queue WHERE category=? ORDER BY id LIMIT 1',(category,)).fetchone()
  if row is None:break
  rowid,name=row;p=P(name)
  try:
   # Revalidate queued paths in case an old directory was moved or replaced by a symlink.
   if not in_scope(p) or p.resolve()!=p or not p.is_dir() or p.is_symlink():
    db.execute('DELETE FROM scan_queue WHERE id=?',(rowid,));continue
   children=[];files=[]
   with os.scandir(p) as entries:
    for e in entries:
     q=P(e.path)
     try:
      if e.is_dir(follow_symlinks=False) and descend(q):
       children.append((category,str(q)));continue
      if not e.is_file(follow_symlinks=False) or not elig(q):continue
      s=e.stat(follow_symlinks=False)
      if s.st_nlink!=1 or s.st_size<4*1024**2 or max(s.st_mtime,s.st_ctime)>cut:continue
      # Busy is checked again before acting. Indexing does not alter any build.
      key=json.dumps(meta(s)+(q.name if category=='pack' else '',))
      files.append((category,str(q),key,s.st_size,sig(s),generation))
     except OSError:continue
   db.executemany('INSERT OR IGNORE INTO scan_queue(category,path) VALUES (?,?)',children)
   db.executemany('INSERT OR REPLACE INTO inventory VALUES (?,?,?,?,?,?)',files)
  except (OSError,RuntimeError):pass
  db.execute('DELETE FROM scan_queue WHERE id=?',(rowid,));visited+=1
  if visited%128==0:db.commit()
 db.commit()
 pending=db.execute('SELECT COUNT(*) FROM scan_queue WHERE category=?',(category,)).fetchone()[0]
 if not pending:
  db.execute('DELETE FROM inventory WHERE category=? AND generation<>?',(category,generation))
  db.commit()
 count=db.execute('SELECT COUNT(*) FROM inventory WHERE category=?',(category,)).fetchone()[0]
 return {'directories_scanned':visited,'directories_pending':pending,'indexed_files':count,'generation':generation,'complete':pending==0}
def dedup(category,deadline,apply,events):
 db=db_open()
 # Dry runs do not advance the durable inventory or record any cloning actions.
 if not apply:
  mem=sqlite3.connect(':memory:');db.backup(mem);db.close();db=mem
 import_history(db)
 seen=dict(db.execute('SELECT path,signature FROM seen'))
 snap=snapshot();cut=time.time()-6*3600;sims={}
 if category=='sim':
  sims=sim_states()
  roots=[SIM/u/rel for u,state in sims.items() if state=='Shutdown' for rel in ('data/private/var/MobileAsset/AssetsV2','data/Library/Application Support/PRBPosterExtensionDataStore','data/Library/Caches')]
 else:
  roots=[ROOT,CACHE,HOME/'Library/Caches/org.swift.swiftpm'] if category=='pack' else [ROOT]
 def elig(p):
  n=p.name
  if category=='pack':return not protected(p) and p.parent.name=='pack' and p.parent.parent.name=='objects' and n.startswith('pack-') and n.endswith('.pack')
  if category=='sim':return not n.lower().endswith(('.db','.sqlite','.sqlite3','.wal','.shm','.plist','.json'))
  return not protected(p) and ('Products' in p.parts or 'Build' in p.parts or any(s.endswith('.app') for s in p.parts)) and not n.lower().endswith(('.db','.sqlite','.sqlite3','.wal','.shm','.plist','.json'))
 def descend(p):
  d=p.name
  if d in ('node_modules','Pods','__pycache__','Index.noindex','ModuleCache.noindex','Intermediates.noindex') or p.is_symlink():return False
  if category!='pack' and protected(p):return False
  if category=='pack' and (d.endswith(('.app','.xcarchive','.xcresult','.framework','.xcframework')) or d=='Products'):return False
  if category=='products' and (d in ('.git','SourcePackages','checkouts','repositories','Logs','TestResults') or d.endswith(('.xcarchive','.xcresult','.dSYM'))):return False
  return True
 def isbusy(p,snap):
  if busy(p,snap) or pinned(p):return True
  if category=='products' and busy(p,snap,cache_owner(p)):return True
  if category=='sim':
   u=p.relative_to(SIM).parts[0]
   return sims.get(u)!='Shutdown' or u in snap[0]
  return False
 try:
  scan=inventory_scan(db,category,roots,min(deadline-10,time.monotonic()+65),elig,descend,isbusy,snap,cut)
  total=0;count=0;errors=0
  # Skip known-verified groups and stale identities.  Keep candidates from previous
  # inventory generations so equal files in distant workspaces can be compared.
  keys=db.execute('SELECT group_key,MAX(size),COUNT(*) FROM inventory WHERE category=? GROUP BY group_key HAVING COUNT(*)>1 ORDER BY MAX(size)*(COUNT(*)-1) DESC',(category,)).fetchall()
  for keyjson,size,_ in keys:
   if time.monotonic()>deadline or count>=180 or (apply and free()>=WARN):break
   items=[]
   for name,stamp in db.execute('SELECT path,signature FROM inventory WHERE category=? AND group_key=?',(category,keyjson)):
    try:
     p=P(name);s=p.lstat()
     if p.resolve()!=p or not any(within(p,r) for r in roots) or not elig(p) or not stat.S_ISREG(s.st_mode) or s.st_nlink!=1 or s.st_size!=size or sig(s)!=stamp or max(s.st_mtime,s.st_ctime)>cut or isbusy(p,snap):continue
     items.append((p,identity(s),seen.get(name)==stamp))
    except (OSError,ValueError):continue
   if len(items)<2 or all(x[2] for x in items):continue
   bucket=collections.defaultdict(list)
   for p,i,k in items:
    if time.monotonic()>deadline:break
    try:bucket[sample(p,size) if category!='pack' else b'pack'].append((p,i,k))
    except OSError:pass
   for v in bucket.values():
    if len(v)<2 or all(x[2] for x in v):continue
    exact=collections.defaultdict(list)
    for p,i,k in v:
     if time.monotonic()>deadline:break
     try:exact[sha(p)].append((p,i,k))
     except OSError:pass
    for digest,rows in exact.items():
     if len(rows)<2:continue
     rows.sort(key=lambda x:(not x[2],len(str(x[0]))))
     src,si,_=rows[0]
     for dst,di,known in rows[1:]:
      if known or time.monotonic()>deadline or count>=180:continue
      try:
       if count%10==0:snap=snapshot()
       if isbusy(src,snap) or isbusy(dst,snap):continue
       if not apply:
        events.append({'action':'candidate-duplicate','category':category,'path':str(dst),'bytes':size});count+=1;continue
       def guard():
        if category=='sim':
         st=sim_states()
         return all(st.get(x.relative_to(SIM).parts[0])=='Shutdown' for x in (src,dst))
        return True
       b=free()
       if clone_exact(src,dst,si,di,digest,guard):
        count+=1;total+=size
        row={'action':'clone-identical','category':category,'path':str(dst),'canonical':str(src),'sha256':digest.hex(),'bytes':size,'free_delta':free()-b}
        log(row);events.append(row)
        for q in (dst,src):
         stamp=sig(q.lstat())
         db.execute('INSERT OR REPLACE INTO seen VALUES (?,?)',(str(q),stamp))
         db.execute('UPDATE inventory SET signature=? WHERE category=? AND path=?',(stamp,category,str(q)))
         seen[str(q)]=stamp
        db.commit()
      except (OSError,ValueError,RuntimeError,subprocess.TimeoutExpired):errors+=1
  return {'category':category,'files':count,'logical_bytes':total,'skipped_errors':errors,'inventory':scan}
 finally:db.close()

def completed_cache_cleanup(deadline,apply,events):
 # Explicitly disposable finished managed jobs only. Products, logs and evidence stay.
 records=[]
 for f in (STATE/'leases').glob('*.json'):
  j=load(f)
  if not j or j.get('state')!='finished' or not j.get('ephemeral') or j.get('exit_code') is None:continue
  try:
   finished=datetime.datetime.fromisoformat(j['finished']).timestamp()
   if time.time()-finished<60:continue
   derived=P(j['derived']).resolve()
   if not within(derived,MANAGED/'derived') or derived.parent!=MANAGED/'derived':continue
   records.append((finished,j,derived))
  except (KeyError,ValueError,TypeError):continue
 for _,j,d in sorted(records,key=lambda x:x[0]):
  if time.monotonic()>deadline:break
  try:
   lock=(STATE/'locks'/(j.get('workspace_lock_key') or j['job_key']+'.lock')).open('a')
   # Workspace lock is shared by all profiles. Never block useful work.
   try:fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
   except BlockingIOError:lock.close();continue
   try:
    snap=snapshot()
    if pinned(d) or busy(d,snap,j['workspace']):continue
    for q in [d/n for n in COMPILER if n!='Intermediates.noindex']+[d/'Build/Intermediates.noindex']:
     if time.monotonic()>deadline:break
     if not q.is_dir() or q.is_symlink() or protected(q) or pinned(q) or busy(q,snap):continue
     try:
      size,last,count=tree_info(q)
      if size==0 or tree_info(q)!=(size,last,count):continue
      if not apply:events.append({'action':'candidate-completed-cache','path':str(q),'allocated_bytes':size});continue
      b=free();shutil.rmtree(q)
      row={'action':'remove-completed-ephemeral-cache','path':str(q),'allocated_bytes':size,'free_delta':free()-b,'job_key':j['job_key']}
      events.append(row);log(row)
     except (OSError,ValueError):continue
   finally:lock.close()
  except (OSError,RuntimeError,KeyError,subprocess.TimeoutExpired):continue
def status():

 b=free();level='urgent' if b<URGENT else 'warning' if b<WARN else 'ok'
 return {'schema':1,'maintenance_version':'4.1','host':'scaleway-mac','at':utc(),'available_bytes':b,'level':level,'warning_bytes':WARN,'urgent_bytes':URGENT,'aspirational_bytes':TARGET,'active_managed_jobs':len(leases()),'last_maintenance':load(STATE/'last.json')}
def maintain(apply=True,budget=180,quick=False):
 init();lock=(STATE/'maintenance.lock').open('a')
 try:fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
 except BlockingIOError:lock.close();return {'state':'busy','available_bytes':free()}
 legacy_lock=(CACHE/'.scaleway-cache-maintenance.lock').open('a')
 try:fcntl.flock(legacy_lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
 except BlockingIOError:legacy_lock.close();lock.close();return {'state':'busy-existing-cleanup-owner','available_bytes':free()}
 before=free();start=time.monotonic();deadline=start+budget;events=[];errors=[];summary={}
 # Warnings are not build-admission thresholds. No system-level or evidence deletion.
 pressure={}
 queue_pending=0 if quick else retire_v4.queue_status(sys.modules[__name__])['pending']
 if before<WARN:
  try:
   pressure=pressure_v4.run(sys.modules[__name__],min(deadline,time.monotonic()+(min(12,budget//2) if quick else max(15,min(45,budget*0.30)) if queue_pending else max(15,budget*0.65))),apply,events,quick)
  except Exception as e:errors.append('pressure-v4:'+type(e).__name__+':'+str(e)[:200])
 if before<WARN and time.monotonic()<deadline and not queue_pending:
  try:
   completed_cache_cleanup(min(deadline,time.monotonic()+min(8,max(1,budget//6))),apply,events)
  except Exception as e:errors.append('completed-cache:'+str(e))
  try:
   roots=[CACHE/'DerivedData',MANAGED/'derived',HOME/'Library/Developer/Xcode/DerivedData']
   # Only legacy compiler directories, not protected artifacts or mutable package caches.
   if not quick:
    legacy=sorted((p for p in ROOT.iterdir() if p.is_dir() and not p.is_symlink() and not p.name.startswith('_') and not protected(p)),key=lambda p:p.stat().st_mtime)
    cursor=int((load(STATE/'legacy-cursor.json') or {}).get('next',0));n=len(legacy)
    if n:
     cursor%=n;roots += (legacy+legacy)[cursor:cursor+min(24,n)]
     if apply:atomic(STATE/'legacy-cursor.json',{'next':(cursor+24)%n})
   clean_caches(roots,24*3600 if before<URGENT else 72*3600,min(deadline,time.monotonic()+(min(10,max(1,budget-5)) if quick else 25)),apply,events)
  except (OSError,RuntimeError,ValueError,subprocess.TimeoutExpired) as e:errors.append('cache:'+str(e))
  if not quick and time.monotonic()<deadline:
   # Round-robin, so no repeated large scans of already-deduplicated categories.
   prior=load(STATE/'cycle.json') or {};cats=('pack','products','sim');i=int(prior.get('next',0))%3
   try:summary=dedup(cats[i],deadline,apply,events)
   except (OSError,RuntimeError,ValueError,subprocess.TimeoutExpired) as e:errors.append('dedup:'+str(e))
   if apply:atomic(STATE/'cycle.json',{'next':(i+1)%3})
 if before<WARN and queue_pending and time.monotonic()<deadline-6:
  try:pressure['retirement']=retire_v4.process(sys.modules[__name__],deadline,apply,events)
  except Exception as e:errors.append('retire-v4:'+type(e).__name__)
 after=free();r={'state':'completed' if not errors else 'completed-with-skips','at':utc(),'dry_run':not apply,'before_bytes':before,'after_bytes':after,'net_bytes':after-before,'actions':len(events),'dedup':summary,'pressure_v4':pressure,'deleted_allocated_bytes':sum(e.get('allocated_bytes',0) for e in events if 'remove' in e.get('action','')),'action_free_delta_bytes':sum(e.get('free_delta',0) for e in events),'errors':errors,'seconds':round(time.monotonic()-start,2),'details':events[:250]}
 if apply:atomic(STATE/'last.json',r);log({k:v for k,v in r.items() if k!='details'});atomic(STATE/'status.json',status())
 legacy_lock.close();lock.close();return r
def pressure_report():
 now=datetime.datetime.now(datetime.timezone.utc)
 result={}
 for hours in (1,6,24):
  counts=collections.Counter();deleted=0;observed=0;clone_delta=0;net=0;cycles=0
  for line in (STATE/'audit.jsonl').open():
   try:
    e=json.loads(line);when=datetime.datetime.fromisoformat(e['at'].replace('Z','+00:00'))
    if (now-when).total_seconds()>hours*3600:continue
    act=e.get('action','')
    if act.startswith('pressure-remove-'):
     counts[act]+=1;deleted+=e.get('allocated_bytes',0);observed+=e.get('free_delta',0)
    elif act.startswith('pressure-clone-'):
     counts[act]+=1;clone_delta+=e.get('free_delta',0)
    if 'pressure_v4' in e and e.get('state','').startswith('completed'):
     cycles+=1;net+=e.get('net_bytes',0)
   except (ValueError,KeyError,TypeError):continue
  result[str(hours)+'h']={'action_counts':dict(counts),'deleted_allocated_bytes':deleted,'observed_delete_free_delta_bytes':observed,'observed_clone_free_delta_bytes':clone_delta,'maintenance_cycle_net_bytes':net,'cycles':cycles}
 return {'maintenance_version':'4.1','at':utc(),'available_bytes':free(),'windows':result,'retirement_queue':retire_v4.queue_status(sys.modules[__name__])}
def key_for(workspace,project,profile,dep_files=()):
 tool=ok(['/usr/bin/xcodebuild','-version'],15)
 pieces=[]
 for f in dep_files:
  p=P(f).resolve()
  if not within(p,workspace) or not p.is_file():raise ValueError('dependency file must be in workspace')
  pieces.append((p.name,sha(p).hex()))
 if not pieces:
  # Discover shallow lockfiles; avoid recursing through caches and generated dependencies.
  for r,ds,fs in os.walk(workspace,followlinks=False):
   here=P(r)
   if len(here.relative_to(workspace).parts)>5:ds[:]=[];continue
   ds[:]=[d for d in ds if d not in ('.git','node_modules','build','.build','DerivedData','SourcePackages','Pods','Vendor','vendor') and not (here/d).is_symlink()]
   for n in fs:
    if n in ('Package.resolved','Package.swift','Podfile.lock'):
     p=here/n
     if not p.is_symlink() and p.stat().st_size<8*1024**2:pieces.append((n,sha(p).hex()))
 # No known dependency lock: isolate by workspace rather than assuming compatibility.
 raw=json.dumps([tool,os.uname().machine,sorted(pieces) if pieces else [str(workspace)]],sort_keys=True)
 pkg=hashlib.sha256(raw.encode()).hexdigest()[:24]
 job=hashlib.sha256(json.dumps([str(workspace),project,profile,tool,os.uname().machine]).encode()).hexdigest()[:24]
 return job,pkg
def plan(args):
 w=P(args.workspace).resolve()
 if not w.is_dir() or not within(w,ROOT) or w==ROOT:raise ValueError('workspace must be an existing isolated path under ~/builds')
 job,pkg=key_for(w,args.project,args.profile,args.dependency_file or [])
 return {'workspace':str(w),'workspace_lock_key':hashlib.sha256(str(w).encode()).hexdigest()[:24]+'.workspace.lock','project':args.project,'profile':args.profile,'job_key':job,'package_key':pkg,'derived':str(MANAGED/'derived'/job),'sources':str(MANAGED/'sources'/job),'packages':str(SHARED/pkg)}
def run_build(args):
 p=plan(args);argsv=list(args.command)
 if argsv and argsv[0]=='--':argsv=argsv[1:]
 if not argsv:raise ValueError('supply xcodebuild arguments after --')
 if argsv[0] in ('xcodebuild','/usr/bin/xcodebuild'):argsv=argsv[1:]
 if not argsv:raise ValueError('xcodebuild arguments required')
 for name in ('-derivedDataPath','-clonedSourcePackagesDirPath','-packageCachePath'):
  if any(a==name or a.startswith(name+'=') for a in argsv):raise ValueError('managed wrapper owns '+name+'; use manual legacy command only when necessary')
 if args.need_gib<0 or args.margin_gib<0:raise ValueError('negative disk estimate')
 # Same-workspace writer is serialized; different workspaces remain independent.
 lock=(STATE/'locks'/p['workspace_lock_key']).open('a')
 try:fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
 except BlockingIOError:raise RuntimeError('workspace already has a managed writer')
 before=free();needed=int((args.need_gib+args.margin_gib)*GIB)
 if before<needed:
  maintain(True,35,True);before=free()
 if before<needed:raise RuntimeError('next phase cannot fit: available_bytes=%s required_bytes=%s'%(before,needed))
 for k in ('derived','sources','packages'):P(p[k]).mkdir(parents=True,exist_ok=True)
 rec={**p,'state':'running','pid':os.getpid(),'started':utc(),'estimate_incremental_bytes':int(args.need_gib*GIB),'before_bytes':before,'ephemeral':args.ephemeral}
 lease=STATE/'leases'/(p['job_key']+'.json');atomic(lease,rec)
 print(json.dumps({'managed_build':p,'available_bytes':before}),flush=True)
 child=None;rc=125
 try:
  final=['/usr/bin/xcodebuild']+argsv+['-derivedDataPath',p['derived'],'-clonedSourcePackagesDirPath',p['sources'],'-packageCachePath',p['packages']]
  child=subprocess.Popen(final,cwd=p['workspace'])
  rec['child_pid']=child.pid;atomic(lease,rec)
  def stop(signum,frame):
   if child and child.poll() is None:child.send_signal(signum)
  for sig0 in (signal.SIGTERM,signal.SIGINT):signal.signal(sig0,stop)
  rc=child.wait()
 finally:
  if child is not None and child.poll() is None:child.wait()
  rec.update(state='finished',finished=utc(),exit_code=rc,after_bytes=free())
  atomic(lease,rec);log({'action':'managed-build-finished',**rec})
  lock.close()
  if free()<WARN:
   try:maintain(True,30,True)
   except Exception as exc:log({'action':'post-build-maintenance-error','error':str(exc),'job_key':p['job_key']})
 return rc if rc>=0 else 128-rc
def self_test():
 # Copy-on-write contents and metadata; never test with real build data.
 t=STATE/'selftest';t.mkdir(exist_ok=True)
 a=t/'a.bin';b=t/'b.bin'
 a.write_bytes(b'abc'*65536);b.write_bytes(a.read_bytes());os.chmod(a,0o600);os.chmod(b,0o600)
 before=sha(b);s=b.stat();assert clone_exact(a,b,identity(a.lstat()),identity(b.lstat()),before)
 assert sha(b)==before and a.stat().st_ino!=b.stat().st_ino and b.stat().st_mtime_ns==s.st_mtime_ns
 with b.open('r+b') as f:f.write(b'xyz')
 assert a.read_bytes().startswith(b'abc') and b.read_bytes().startswith(b'xyz')
 a.unlink();b.unlink();t.rmdir()
 assert protected(ROOT/'test-retained'/'Build'/'Intermediates.noindex')
 assert not protected(ROOT/'ordinary'/'Build'/'Intermediates.noindex')
 assert not under_build(HOME/'Library/Keychains')
 return {'pass':True,'tests':['APFS clone SHA256 + metadata','copy-on-write independence','protected path exclusion','out-of-scope path exclusion']}
def main():
 init()
 parser=argparse.ArgumentParser(prog='mac-storage')
 sub=parser.add_subparsers(dest='mode',required=True)
 sub.add_parser('status');sub.add_parser('self-test');sub.add_parser('pressure-self-test');sub.add_parser('retire-self-test');sub.add_parser('retire-queue-status');sub.add_parser('pressure-report')
 m=sub.add_parser('maintain');m.add_argument('--dry-run',action='store_true');m.add_argument('--quick',action='store_true');m.add_argument('--seconds',type=int,default=180);m.add_argument('--daemon',action='store_true')
 for name in ('plan','build'):
  p=sub.add_parser(name);p.add_argument('--workspace',required=True);p.add_argument('--project',required=True);p.add_argument('--profile',default='default');p.add_argument('--dependency-file',action='append')
  if name=='build':
   p.add_argument('--need-gib',type=float,required=True);p.add_argument('--margin-gib',type=float,default=2);p.add_argument('--ephemeral',action='store_true',help='retire only generated intermediates/index/module caches after job finishes under disk pressure');p.add_argument('command',nargs=argparse.REMAINDER)
 a=parser.parse_args()
 if a.mode=='build':return run_build(a)
 if a.mode=='status':r=status()
 elif a.mode=='self-test':r=self_test()
 elif a.mode=='pressure-self-test':r=pressure_v4.self_test(sys.modules[__name__])
 elif a.mode=='retire-self-test':r=retire_v4.self_test(sys.modules[__name__])
 elif a.mode=='retire-queue-status':r=retire_v4.queue_status(sys.modules[__name__])
 elif a.mode=='pressure-report':r=pressure_report()
 elif a.mode=='plan':r=plan(a)
 else:r=maintain(not a.dry_run,max(15,min(a.seconds,240)),a.quick)
 if a.mode=='maintain' and a.daemon:r={k:v for k,v in r.items() if k!='details'}
 print(json.dumps(r,ensure_ascii=False,indent=2));return 0
if __name__=='__main__':
 try:sys.exit(main())
 except Exception as exc:print('mac-storage:',type(exc).__name__,str(exc),file=sys.stderr);sys.exit(2)
