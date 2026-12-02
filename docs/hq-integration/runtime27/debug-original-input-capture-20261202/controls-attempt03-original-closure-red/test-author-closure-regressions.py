#!/usr/bin/env python3
"""Two new author closure controls; actual source methods, synthetic platform boundary."""
import importlib.util,json,pathlib,sys,unittest
root=pathlib.Path(__file__).resolve().parents[3]
ci=root/'Scripts/CI'
sys.path.insert(0,str(ci))
spec=importlib.util.spec_from_file_location('actual_new_capture_controls',ci/'test-runtime27-debug-consumer.py')
controls=importlib.util.module_from_spec(spec);spec.loader.exec_module(controls)
driver=controls.driver
class OriginalClosureControls(unittest.TestCase):
 def setUp(self):
  self.f=controls.OriginalDebugInputFixture();self.addCleanup(self.f.temporary.cleanup)
 def test_original_external_pod_privacy_body_is_not_rejected_as_foreign(self):
  f=self.f;row=f.build['generated_configuration'][0]['added_reasons'][0]['dependency_inputs'][0]
  name='node_modules/original-external-pod/PrivacyInfo.xcprivacy'
  f.write(name,(f.root/row['path']).read_bytes());row.update(path=name,pod_source='OriginalExternalPod')
  lock=b'EXTERNAL SOURCES:\n  OriginalExternalPod:\n    :path: node_modules/original-external-pod\n'
  for path in ('Podfile.lock','Pods/Manifest.lock','build/hq-stage2/resolved-Podfile.lock'):f.write(path,lock)
  f.build['native_context']['pod_lock_sha256']=f.sha('Podfile.lock')
  f.write(driver.BUILD_RESULT,f.build)
  original=f.modules['original_editor_mac_projection.py']['verify_privacy'](f.root,f.build)
  self.assertEqual(original['original_semantic_validator'],'PASS')
  self.assertEqual(original['added_reason_count'],1)
  result=f.selection()
  self.assertEqual(result['members'][name]['sha256'],f.sha(name))
 def test_modified_hq_body_after_original_sdk_verification_cannot_be_captured(self):
  f=self.f
  f.verification['binding']={'path':driver.SDK_EVIDENCE+'/distribution-admission.json',
    'sha256':f.sha(driver.SDK_EVIDENCE+'/distribution-admission.json'),'evidence':driver.SDK_EVIDENCE,
    'admission_path':f.admission,'admission_sha256':f.sha(f.admission),'scope':driver.SCHEMA,
    'build_receipt_sha256':f.sha(driver.BUILD_RESULT),**driver.NO_CREDIT}
  f.write(f.verification['verification_evidence']+'/RESULT.json',f.verification)
  f.build['artifact_inputs']={'changed_after_sdk_verification':True}
  f.write(driver.BUILD_RESULT,f.build)
  with self.assertRaisesRegex(RuntimeError,'binding|verification'):
   f.snapshot()
if __name__=='__main__':unittest.main(verbosity=2)
