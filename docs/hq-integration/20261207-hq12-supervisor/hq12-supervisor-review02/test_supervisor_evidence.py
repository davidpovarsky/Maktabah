"""Physical one-file custody and fresh-observation tests; no app or SDK acceptance."""
import hashlib,json,pathlib,runpy,tempfile,unittest,os,sys,time,signal,subprocess
from unittest import mock
HERE=pathlib.Path(__file__).resolve().parent
SOURCE=HERE/'supervise-original-hq-debug-app.py'
assert hashlib.sha256(SOURCE.read_bytes()).hexdigest()=='8f71bb440245c9e65cdeb58424ed9992665e1772aeb66701e9a1c091e2b139ad'
M=runpy.run_path(str(SOURCE))
G=M['preserve_capacity_observation'].__globals__
ORIGINAL=pathlib.Path('/Users/m1/builds/otz-integration-sdk-82e3b3e5/sdk15-published-consumer/build/hq11-preserved-9227dcfc04/hq-evidence/compiler-capacity-observations.jsonl')
RAW=ORIGINAL.read_bytes()
assert hashlib.sha256(RAW).hexdigest()=='c7c05ad58008f6b994e129b2c6805f6a0380ee2dd95a3e33cdd56430e7b9c50f'
class EvidenceControls(unittest.TestCase):
 def setUp(self):
  self.temp=tempfile.TemporaryDirectory(prefix='hq12-trace-control-',dir=HERE)
  self.addCleanup(self.temp.cleanup)
  self.root=pathlib.Path(self.temp.name).resolve()
  self.out=self.root/'owner-output';self.out.mkdir()
  self.live=self.root/'build/hq-stage2/compiler-capacity-observations.jsonl';self.live.parent.mkdir(parents=True);self.live.write_bytes(RAW)
  self.saved_name='build/hq11-preserved/hq-evidence/compiler-capacity-observations.jsonl'
  self.saved=self.root/self.saved_name;self.saved.parent.mkdir(parents=True);self.saved.write_bytes(RAW)
  self.capture={'prior_evidence':'build/hq11-preserved/hq-evidence','evidence_inventory':{self.saved_name:{'kind':'file','bytes':len(RAW),'mode':0o644,'sha256':hashlib.sha256(RAW).hexdigest()}}}
  self.cap=self.root/'build/new-capacity';self.cap.mkdir()
  self.plan=self.cap/'0001.json';self.plan.write_text('{"revision":1}\n')
  self.row={'checkout_sha':'2bf288ebceb5a6e4e8c2e6818de964462d2ea18e','plan':str(self.plan),'plan_sha256':hashlib.sha256(self.plan.read_bytes()).hexdigest()}
 def observe(self):
  return M['current_capacity_observation'](self.live,self.root,self.row['checkout_sha'],self.cap)
 def test_retains_original_trace_exact_inode_and_bytes(self):
  before=M['identity'](self.live)
  result=M['preserve_capacity_observation'](self.root,self.out,self.capture)
  self.assertEqual(result['status'],'ORIGINAL_OBSERVATION_RETAINED_EXACT_INODE')
  self.assertEqual(M['identity'](pathlib.Path(result['historical_path'])),before)
  self.assertFalse(self.live.exists())
  self.assertEqual(self.saved.read_bytes(),RAW)
  self.assertEqual(json.loads((self.out/'PRIOR-CAPACITY-OBSERVATION-AFTER.json').read_text())['retained_identity'],before)
 def test_foreign_changed_trace_is_preserved_without_mutation(self):
  self.live.write_bytes(b'foreign changed trace\n');before=M['identity'](self.live)
  with self.assertRaisesRegex(RuntimeError,'Live original observation differs'):M['preserve_capacity_observation'](self.root,self.out,self.capture)
  self.assertEqual(M['identity'](self.live),before)
  self.assertFalse((self.out/'prior-compiler-capacity-observation').exists())
 def test_existing_custody_is_not_overwritten(self):
  custody=self.out/'prior-compiler-capacity-observation';custody.mkdir();foreign=custody/'foreign';foreign.write_bytes(b'keep')
  before=M['identity'](self.live)
  with self.assertRaises(FileExistsError):M['preserve_capacity_observation'](self.root,self.out,self.capture)
  self.assertEqual(M['identity'](self.live),before);self.assertEqual(foreign.read_bytes(),b'keep')
 def test_redirected_trace_ancestor_is_rejected(self):
  original_parent=self.live.parent;retained=original_parent.with_name('kept-hq-stage2');original_parent.rename(retained)
  foreign=self.root/'foreign';foreign.mkdir();(foreign/self.live.name).write_bytes(RAW);original_parent.symlink_to(foreign,target_is_directory=True)
  before=M['identity'](foreign/self.live.name)
  with self.assertRaises(AssertionError):M['preserve_capacity_observation'](self.root,self.out,self.capture)
  self.assertEqual(M['identity'](foreign/self.live.name),before);self.assertTrue((retained/self.live.name).exists())
 def test_empty_or_partial_first_observation_waits(self):
  for raw in [b'',b'{"checkout_sha":']:
   self.live.write_bytes(raw);self.assertIsNone(self.observe())
 def test_complete_current_observation_survives_partial_next_row(self):
  self.live.write_bytes(json.dumps(self.row).encode()+b'\n'+b'{"checkout_sha":')
  self.assertEqual(self.observe(),self.row)
 def test_old_checkout_and_changed_plan_do_not_authorize(self):
  old={**self.row,'checkout_sha':'7e9909992589ce51a06dc3937a110fb9235f3a84'}
  self.live.write_bytes(json.dumps(old).encode()+b'\n')
  with self.assertRaises(AssertionError):self.observe()
  self.live.write_bytes(json.dumps(self.row).encode()+b'\n')
  self.plan.write_text('{"revision":2}\n')
  with self.assertRaises(AssertionError):self.observe()

 def test_destination_inserted_at_atomic_move_is_not_overwritten(self):
  before=M['identity'](self.live);actual=G['rename_exclusive']
  def race(source_parent,source_name,target_parent,target_name):
   fd=os.open(target_name,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600,dir_fd=target_parent)
   with os.fdopen(fd,'wb') as stream:stream.write(b'foreign destination')
   return actual(source_parent,source_name,target_parent,target_name)
  with mock.patch.dict(G,rename_exclusive=race):
   with self.assertRaises(FileExistsError):M['preserve_capacity_observation'](self.root,self.out,self.capture)
  self.assertEqual(M['identity'](self.live),before)
  self.assertEqual((self.out/'prior-compiler-capacity-observation'/self.live.name).read_bytes(),b'foreign destination')
 def test_parent_alias_inserted_at_move_cannot_redirect_file(self):
  before=M['identity'](self.live);actual=G['rename_exclusive']
  foreign=self.root/'race-foreign';foreign.mkdir();foreign_file=foreign/self.live.name;foreign_file.write_bytes(b'foreign outside node')
  foreign_before=M['identity'](foreign_file)
  held_parent=self.live.parent.with_name('original-parent-retained')
  def race(source_parent,source_name,target_parent,target_name):
   self.live.parent.rename(held_parent)
   self.live.parent.symlink_to(foreign,target_is_directory=True)
   return actual(source_parent,source_name,target_parent,target_name)
  with mock.patch.dict(G,rename_exclusive=race):
   with self.assertRaises((OSError,RuntimeError)):M['preserve_capacity_observation'](self.root,self.out,self.capture)
  self.assertEqual(M['identity'](foreign_file),foreign_before)
  self.assertEqual(M['identity'](self.out/'prior-compiler-capacity-observation'/self.live.name),before)
  self.assertEqual(self.saved.read_bytes(),RAW)
 def test_same_bytes_foreign_source_at_move_is_retained_and_rejected(self):
  before=M['identity'](self.live);actual=G['rename_exclusive']
  saved_name='physical-original-held-by-racing-writer'
  foreign=[]
  def race(source_parent,source_name,target_parent,target_name):
   actual(source_parent,source_name,source_parent,saved_name)
   fd=os.open(source_name,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o644,dir_fd=source_parent)
   with os.fdopen(fd,'wb') as stream:stream.write(RAW)
   foreign.append(G['descriptor_identity'](source_parent,source_name))
   return actual(source_parent,source_name,target_parent,target_name)
  with mock.patch.dict(G,rename_exclusive=race):
   with self.assertRaisesRegex(RuntimeError,'Another physical source'):M['preserve_capacity_observation'](self.root,self.out,self.capture)
  self.assertEqual(M['identity'](self.live.parent/saved_name),before)
  self.assertEqual(M['identity'](self.out/'prior-compiler-capacity-observation'/self.live.name),foreign[0])
  self.assertNotEqual(foreign[0]['inode'],before['inode'])
 def launch_interruption(self,signum):
  record={'state':'running','estimate_incremental_bytes':128*1024**2}
  published=[];delivered=[];owner=M['OwnedChild'](record,lambda:published.append(dict(record)))
  ready=self.root/'child-ready.json'
  code="import signal,time,os,json,pathlib,sys\nsignal.signal(signal.SIGINT,lambda *args:sys.exit(37))\nsignal.signal(signal.SIGTERM,lambda *args:sys.exit(37))\nmask=signal.pthread_sigmask(signal.SIG_BLOCK,set())\npathlib.Path(sys.argv[1]).write_text(json.dumps({'blocked_int':signal.SIGINT in mask,'blocked_term':signal.SIGTERM in mask,'pgid':os.getpgrp()}))\ntime.sleep(30)\n"
  real_popen=subprocess.Popen
  old={n:signal.getsignal(n) for n in (signal.SIGINT,signal.SIGTERM)}
  def parent_handler(n,frame):
   delivered.append({'signal':n,'group':owner.group,'published':bool(published),'record_child':record.get('child_pid')})
   owner.forward(signal.SIGINT)
  for n in old:signal.signal(n,parent_handler)
  def race(*args,**kwargs):
   child=real_popen(*args,**kwargs)
   deadline=time.monotonic()+5
   while not ready.exists() and time.monotonic()<deadline:
    if child.poll() is not None:raise AssertionError('Child died before cancellation boundary')
    time.sleep(0.01)
   assert ready.exists(),'Child readiness timeout'
   os.kill(os.getpid(),signum)
   return child
  try:
   with (self.root/'child.log').open('wb') as log:
    with mock.patch.object(subprocess,'Popen',side_effect=race):
     child=owner.launch([sys.executable,'-B','-c',code,str(ready)],self.root,os.environ.copy(),log)
    self.assertEqual(child.wait(timeout=5),37)
   observed=json.loads(ready.read_text())
   self.assertFalse(observed['blocked_int']);self.assertFalse(observed['blocked_term'])
   self.assertEqual(observed['pgid'],child.pid)
   self.assertEqual(delivered,[{'signal':signum,'group':child.pid,'published':True,'record_child':child.pid}])
   self.assertEqual(owner.remaining(),[])
  finally:
   owner.stop()
   for n,h in old.items():signal.signal(n,h)
 def test_sigint_during_popen_is_forwarded_after_registration(self):
  self.launch_interruption(signal.SIGINT)
 def test_sigterm_during_popen_is_forwarded_after_registration(self):
  self.launch_interruption(signal.SIGTERM)
 def test_owned_descendant_is_closed_after_leader_exit(self):
  record={'state':'running','estimate_incremental_bytes':128*1024**2}
  owner=M['OwnedChild'](record,lambda:None)
  ready=self.root/'descendant-ready.json';pid_path=self.root/'descendant-pid.txt'
  descendant="import pathlib,sys,time,signal,os\nsignal.signal(signal.SIGINT,lambda *args:sys.exit(0))\npathlib.Path(sys.argv[1]).write_text(str(os.getpid()))\ntime.sleep(30)\n"
  parent="import subprocess,sys,pathlib,time\np=subprocess.Popen([sys.executable,'-B','-c',sys.argv[1],sys.argv[2]])\npathlib.Path(sys.argv[3]).write_text(str(p.pid))\ndeadline=time.monotonic()+5\nwhile not pathlib.Path(sys.argv[2]).exists() and time.monotonic()<deadline:time.sleep(.01)\nassert pathlib.Path(sys.argv[2]).exists()\n"
  try:
   with (self.root/'descendant.log').open('wb') as log:
    leader=owner.launch([sys.executable,'-B','-c',parent,descendant,str(ready),str(pid_path)],self.root,os.environ.copy(),log)
    self.assertEqual(leader.wait(timeout=5),0)
    child_pid=int(pid_path.read_text())
    self.assertIn(child_pid,owner.remaining())
    self.assertEqual(owner.stop(),[])
    self.assertEqual(record['remaining_owned_child_pids'],[])
  finally:owner.stop()

if __name__=='__main__':unittest.main(verbosity=2)
