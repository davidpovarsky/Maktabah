"""Pressure-first maintenance. Only regenerable compiler caches or explicitly released verified objects."""
import collections, datetime, fcntl, hashlib, json, os, pathlib, re, shutil, stat, subprocess, tempfile, time
P=pathlib.Path
VERSION="4.0"
NAMES=("Build/Intermediates.noindex","out/Intermediates.noindex","SDKExplicitPrecompiledModules","out/SDKExplicitPrecompiledModules","ModuleCache.noindex","out/ModuleCache.noindex","Index.noindex","CompilationCache.noindex","SDKStatCaches.noindex")
SECRET_NAMES={".env","googleService-info.plist".lower(),"rclone.conf","id_rsa","id_ed25519"}
SECRET_SUFFIXES=(".p8",".p12",".pem",".key",".keychain-db")
MIN=64*1024**2
class Refuse(Exception):pass
def ts(value):
 if isinstance(value,(int,float)) and not isinstance(value,bool) and 1600000000 < value < 2000000000: return float(value)
 if not isinstance(value,str): raise ValueError("invalid lease timestamp")
 return datetime.datetime.fromisoformat(value.replace("Z","+00:00")).timestamp()
def canonical(p,root):
 return p!=root and p.is_absolute() and p.resolve()==p and os.path.commonpath((str(p),str(root)))==str(root) and not p.is_symlink()
def inventory(p,deadline):
 # Directory symlinks are inventoried as links and never followed or dereferenced.
 # ctime participates in mutation detection, not the age of a completed compilation.
 h=hashlib.sha256();total=0;latest=0;count=0
 base=p.lstat();dev=base.st_dev
 if not stat.S_ISDIR(base.st_mode) or base.st_uid!=os.getuid():raise Refuse("root ownership/type")
 def visit(q,s):
  nonlocal total,latest,count
  if s.st_dev!=dev or s.st_uid!=os.getuid():raise Refuse("foreign volume or owner")
  if not (stat.S_ISREG(s.st_mode) or stat.S_ISDIR(s.st_mode) or stat.S_ISLNK(s.st_mode)):raise Refuse("special file")
  n=q.name.lower()
  if n in SECRET_NAMES or n.startswith(".env.") or n.endswith(SECRET_SUFFIXES) or n in {".storage-pin",".storage-keep",".storage-active"}:raise Refuse("protected descendant")
  h.update(os.fsencode(str(q.relative_to(p)))+b"\0"+str((s.st_ino,s.st_mode,s.st_size,s.st_mtime_ns,s.st_ctime_ns,s.st_nlink)).encode()+b"\n")
  if stat.S_ISLNK(s.st_mode):h.update(os.fsencode(os.readlink(q))+b"\0")
  latest=max(latest,s.st_mtime_ns);total+=s.st_blocks*512;count+=1
 visit(p,base)
 def onerror(e):raise e
 for r,dirs,files in os.walk(p,followlinks=False,onerror=onerror):
  if time.monotonic()>deadline:raise Refuse("inventory budget")
  dirs.sort();files.sort()
  for n in dirs+files:
   q=P(r)/n;s=q.lstat()
   if stat.S_ISDIR(s.st_mode) and os.path.ismount(q):raise Refuse("mount")
   visit(q,s)
 return total,latest,count,h.hexdigest()
def locked(m,keys):
 # Always nonblocking. Existing build and cleanup locks have a single owner.
 from contextlib import ExitStack
 stack=ExitStack()
 try:
  for key in sorted(set(keys)):
   if not re.fullmatch(r"[a-f0-9]{24}\.workspace\.lock",key or ""):raise Refuse("unknown workspace lock")
   path=m.STATE/"locks"/key
   if not path.is_file() or path.is_symlink():raise Refuse("missing workspace lock")
   f=stack.enter_context(path.open("a"))
   try:fcntl.flock(f,fcntl.LOCK_EX|fcntl.LOCK_NB)
   except BlockingIOError:raise Refuse("workspace locked")
  return stack
 except BaseException:stack.close();raise
def blocked(m,p,snap,owner=None):
 if m.pinned(p) or m.protected(p) or m.busy(p,snap, str(owner) if owner else None):return True
 if owner and (m.pinned(owner) or m.protected(owner) or m.busy(owner,snap)):return True
 return False
def record(m,events,row,apply):
 events.append(row)
 if apply:m.log(row)
def completed(m,deadline,apply,events,urgent,quick=False):
 records=[];skips=collections.Counter()
 for f in (m.STATE/"leases").glob("*.json"):
  j=m.load(f)
  try:
   if not j or j.get("state")!="finished" or j.get("exit_code") is None:continue
   if quick and not j.get("ephemeral"):continue
   age=120 if j.get("ephemeral") else (1800 if urgent else 12*3600)
   if time.time()-ts(j["finished"])<age:skips["recent lease"]+=1;continue
   d=P(j["derived"]);w=P(j["workspace"])
   if d.parent!=m.MANAGED/"derived" or not canonical(d,m.MANAGED/"derived") or d.name!=j.get("job_key") or not canonical(w,m.ROOT) or not w.is_dir() or not d.is_dir():continue
   if m.pinned(d) or m.pinned(w) or m.protected(w):skips["pinned or protected"]+=1;continue
   for rel in NAMES:
    p=d/rel
    if p.is_dir() and not p.is_symlink() and canonical(p,d) and not m.pinned(p):
     records.append((p,w,j,age))
  except (OSError,ValueError,KeyError):skips["invalid lease"]+=1
 if not records:return {"candidates":0,"skips":dict(skips)}
 # Get sizes cheaply in a single du pass (largest first), avoid scanning old unrelated repos.
 snap=m.snapshot(); eligible=[]
 for p,w,j,age in records:
  if blocked(m,p,snap,w):skips["active or protected"]+=1;continue
  eligible.append((p,w,j,age))
 if not eligible:return {"candidates":0,"skips":dict(skips)}
 # Prioritize managed caches with large observed size; du timeout falls back to direct walk.
 sizes={}
 try:
  r=m.cmd(["/usr/bin/du","-sk",*[str(x[0]) for x in eligible]],max(2,min(12,int(deadline-time.monotonic())-1)))
  for line in r.stdout.splitlines():
   n,sep,path=line.partition("\t")
   if sep and n.isdigit():sizes[path]=int(n)*1024
 except (OSError,subprocess.TimeoutExpired):pass
 eligible.sort(key=lambda x:(sizes.get(str(x[0]),0), "Intermediates" in x[0].name),reverse=True)
 for p,w,j,age in eligible:
  if time.monotonic()>deadline-1 or (apply and m.free()>=m.WARN):break
  if str(p) in sizes and sizes[str(p)]<MIN:continue
  try:
   with locked(m,[j["workspace_lock_key"]]):
    if m.load(m.STATE/"leases"/(j["job_key"]+".json"))!=j:raise Refuse("lease changed")
    if blocked(m,p,m.snapshot(),w):raise Refuse("active owner or handle")
    a=inventory(p,deadline)
    if a[0]<MIN or time.time_ns()-a[1]<age*10**9:continue
    if not apply:
     record(m,events,{"action":"candidate-pressure-compiler","path":str(p),"allocated_bytes":a[0],"project":j.get("project")},False);continue
    if not shutil.rmtree.avoids_symlink_attacks:raise Refuse("unsafe rmtree")
    if inventory(p,deadline)!=a or blocked(m,p,m.snapshot(),w) or m.load(m.STATE/"leases"/(j["job_key"]+".json"))!=j or not canonical(p,P(j["derived"])):raise Refuse("source or activity changed")
    before=m.free();shutil.rmtree(p)
    record(m,events,{"action":"pressure-remove-compiler-cache","project":j.get("project"),"job_key":j["job_key"],"path":str(p),"allocated_bytes":a[0],"free_delta":m.free()-before,"files":a[2]},True)
  except (Refuse,OSError,ValueError,KeyError,RuntimeError,subprocess.TimeoutExpired) as e:skips[str(e) if isinstance(e,Refuse) else type(e).__name__]+=1
 return {"candidates":len(eligible),"skips":dict(skips)}
def go_process(snap):
 return bool(re.search(r"(?:^|[ /])(?:go|gomobile|gobind|compile|link)(?: |$)",snap[0],re.M))
def go_caches(m,deadline,apply,events,urgent):
 skips=collections.Counter();n=0
 for p in sorted(m.CACHE.iterdir()):
  if time.monotonic()>deadline-2 or (apply and m.free()>=m.WARN):break
  if not p.is_dir() or p.is_symlink() or not canonical(p,m.CACHE) or not re.fullmatch(r"(?:[a-zA-Z0-9._-]*go[0-9.]*-build|go-build[0-9.]*)",p.name):continue
  try:
   if not (p/"trim.txt").is_file() or any(not re.fullmatch(r"[0-9a-f]{2}",x.name) and x.name not in ("README","trim.txt") for x in p.iterdir()):continue
   snap=m.snapshot()
   if go_process(snap) or blocked(m,p,snap):raise Refuse("active Go or cache")
   a=inventory(p,deadline);age=3*3600 if urgent else 24*3600
   if a[0]<MIN or time.time_ns()-a[1]<age*10**9:continue
   n+=1
   if not apply:record(m,events,{"action":"candidate-pressure-go","path":str(p),"allocated_bytes":a[0]},False);continue
   if inventory(p,deadline)!=a:raise Refuse("source changed")
   snap=m.snapshot()
   if go_process(snap) or blocked(m,p,snap) or not canonical(p,m.CACHE) or not shutil.rmtree.avoids_symlink_attacks:raise Refuse("active Go or unsafe path")
   before=m.free();shutil.rmtree(p)
   record(m,events,{"action":"pressure-remove-go-cache","path":str(p),"allocated_bytes":a[0],"free_delta":m.free()-before},True)
  except (Refuse,OSError,ValueError,RuntimeError,subprocess.TimeoutExpired) as e:skips[str(e) if isinstance(e,Refuse) else type(e).__name__]+=1
 return {"candidates":n,"skips":dict(skips)}
def download_dedup(m,deadline,apply,events):
 # Only immutable downloaded archives with identical name, size, content and metadata.
 # The donor remains intact; APFS COW preserves separate files.
 groups=collections.defaultdict(list);skips=collections.Counter();count=0
 snap=m.snapshot()
 for root in (m.MANAGED/"packages",m.MANAGED/"sources"):
  for d in root.iterdir():
   if time.monotonic()>deadline-2:break
   a=d/"artifacts"
   if not a.is_dir() or not canonical(a,root) or blocked(m,a,snap):continue
   for p in a.iterdir():
    try:
     if not p.name.startswith("https___") or not p.name.endswith(("_zip","_tar_gz")) or p.is_symlink() or not p.is_file():continue
     s=p.lstat()
     if s.st_uid!=os.getuid() or s.st_nlink!=1 or s.st_size<16*1024**2 or time.time()-s.st_mtime<3600:continue
     groups[(p.name,s.st_size)].append((p,m.identity(s)))
    except OSError:pass
 for k,items in sorted(groups.items(),key=lambda v:v[0][1]*len(v[1]),reverse=True):
  if len(items)<2 or time.monotonic()>deadline-2 or (apply and m.free()>=m.WARN):continue
  try:
   src,si=items[0]
   if blocked(m,src,m.snapshot()):continue
   sha=m.sha(src)
   for dst,di in items[1:]:
    if time.monotonic()>deadline-2:break
    if m.sha(dst)!=sha:continue
    # Existing clone inventory avoids repeating work on already-cloned files.
    db=m.db_open()
    try:
     if db.execute("SELECT signature FROM seen WHERE path=?",(str(dst),)).fetchone()==(m.sig(dst.lstat()),):continue
     if not apply:record(m,events,{"action":"candidate-pressure-download-duplicate","path":str(dst),"bytes":k[1]},False);continue
     before=m.free()
     def guard():
      s=m.snapshot()
      return not blocked(m,src,s) and not blocked(m,dst,s)
     if guard() and m.clone_exact(src,dst,si,di,sha,guard):
      count+=1
      for q in (src,dst):db.execute("INSERT OR REPLACE INTO seen VALUES (?,?)",(str(q),m.sig(q.lstat())))
      db.commit()
      record(m,events,{"action":"pressure-clone-download","path":str(dst),"canonical":str(src),"bytes":k[1],"sha256":sha.hex(),"free_delta":m.free()-before},True)
    finally:db.close()
  except (OSError,ValueError,RuntimeError,subprocess.TimeoutExpired):skips["verification or activity"]+=1
 return {"groups":len(groups),"clones":count,"skips":dict(skips)}
def run(m,deadline,apply,events,quick):
 urgent=m.free()<m.URGENT
 # A build's quick maintenance must not contend with lengthy archive/dedup tasks.
 result={}
 if not quick:
  result["compiler"]=completed(m,min(deadline,time.monotonic()+max(10,(deadline-time.monotonic())*.72)),apply,events,urgent)
  if time.monotonic()<deadline-4:result["go"]=go_caches(m,min(deadline,time.monotonic()+18),apply,events,urgent)
  if time.monotonic()<deadline-4:result["downloads"]=download_dedup(m,deadline,apply,events)
 else:
  result["compiler"]=completed(m,deadline,apply,events,urgent,True)
 return result
def self_test(m):
 # Local synthetic fixtures only, never a live cache.
 with tempfile.TemporaryDirectory(prefix="pressure-selftest-",dir=str(m.STATE)) as t:
  p=P(t)/"Intermediates.noindex";p.mkdir();outside=P(t)/"outside";outside.mkdir()
  (outside/"must-survive").write_text("keep");(p/"generated").write_bytes(b"x"*4096)
  (p/"headers").symlink_to(outside,target_is_directory=True)
  a=inventory(p,time.monotonic()+10);assert a[2]==3
  (p/"generated").write_bytes(b"z"*4096)
  assert inventory(p,time.monotonic()+10)!=a
  (p/".storage-pin").touch()
  try:inventory(p,time.monotonic()+10);raise AssertionError("pin bypass")
  except Refuse:pass
  (p/".storage-pin").unlink()
  (p/"secret.p8").touch()
  try:inventory(p,time.monotonic()+10);raise AssertionError("secret bypass")
  except Refuse:pass
  (p/"secret.p8").unlink()
  assert shutil.rmtree.avoids_symlink_attacks
  shutil.rmtree(p);assert (outside/"must-survive").read_text()=="keep"
  assert not canonical(outside,P(t)/"other")
 return {"pass":True,"version":VERSION,"tests":["symlink no-follow","mutation fingerprint","nested pin","secret protection","safe rmtree","path containment"]}
