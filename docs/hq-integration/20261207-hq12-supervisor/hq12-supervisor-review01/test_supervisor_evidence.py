"""Physical one-file custody and fresh-observation tests; no app or SDK acceptance."""
import hashlib,json,pathlib,runpy,tempfile,unittest
HERE=pathlib.Path(__file__).resolve().parent
SOURCE=HERE/'supervise-original-hq-debug-app.py'
assert hashlib.sha256(SOURCE.read_bytes()).hexdigest()=='87b3a4b92d138add5f41fcf2c52a22b37ac9b9dbd145ae0bb96148da41259a92'
M=runpy.run_path(str(SOURCE))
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
  self.assertEqual(json.loads((self.out/'PRIOR-CAPACITY-OBSERVATION.json').read_text())['retained_identity'],before)
 def test_foreign_changed_trace_is_preserved_without_mutation(self):
  self.live.write_bytes(b'foreign changed trace\n');before=M['identity'](self.live)
  with self.assertRaises(AssertionError):M['preserve_capacity_observation'](self.root,self.out,self.capture)
  self.assertEqual(M['identity'](self.live),before)
  self.assertFalse((self.out/'prior-compiler-capacity-observation').exists())
 def test_existing_custody_is_not_overwritten(self):
  custody=self.out/'prior-compiler-capacity-observation';custody.mkdir();foreign=custody/'foreign';foreign.write_bytes(b'keep')
  before=M['identity'](self.live)
  with self.assertRaises(AssertionError):M['preserve_capacity_observation'](self.root,self.out,self.capture)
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
if __name__=='__main__':unittest.main(verbosity=2)
