"""Synthetic fail-closed boundary regression; no native/SDK/app acceptance."""
import copy,json,sys,unittest
from pathlib import Path
ROOT=Path(sys.argv[1]).resolve()
sys.path.insert(0,str(ROOT/'Scripts/CI'))
import original_editor_local_admission as local
C9=json.loads((ROOT/'Tests/HQ/original-editor-external-debug-control-9e26543.json').read_bytes())
NATIVE02='local-b8279783-2661-4e9a-a366-035cfaf4ca9f'
class PostbuildBoundaryBaseline(unittest.TestCase):
    def setUp(self):
        self.before={'head_sha':local.ARCHIVED_APPLICATION_SOURCE,
            'source_inputs':{C9['original_source_runner']['path']:{'sha256':C9['original_source_runner']['sha256']}},
            'execution_identity':{'source_sha':local.ARCHIVED_APPLICATION_SOURCE,'run_id':NATIVE02,'run_attempt':'1',
                                 'local_execution_sha256':'a3c6c4a744b680a2705b59bc0157632ac3ad01e0b1e5ce360ac01f6983bce4c2'}}
        self.config={'source_sha':local.ARCHIVED_APPLICATION_SOURCE,'abi_provenance':local.ARCHIVED_APPLICATION_SCHEMA,
                     'configuration':'Debug','platform':'iphonesimulator','control_sha':C9['controller']['sha'],
                     'execution_control':copy.deepcopy(C9)}
        self.qualification=copy.deepcopy(self.config)
    def debug(self):
        return local.validate_debug_control_binding(self.config,self.qualification,self.before)
    def release(self):
        value={**self.before['execution_identity'],'observation':copy.deepcopy(C9)}
        self.config.pop('execution_control');self.qualification.pop('execution_control')
        self.config.update(configuration='Release',run_id='local-982ee038-3060-4af2-8c36-661e397317b7',
                           local_execution_sha256='b'*64,debug_execution_control=copy.deepcopy(value))
        self.qualification['debug_execution_control']=copy.deepcopy(value)
    def test_unknown_postbuild_cannot_be_ignored(self):
        self.config['postbuild_execution']={'schema':'UNREVIEWED_POSTBUILD'}
        self.qualification['postbuild_execution']=copy.deepcopy(self.config['postbuild_execution'])
        with self.assertRaises(RuntimeError):self.debug()
    def test_one_sided_postbuild_cannot_be_ignored(self):
        self.config['postbuild_execution']={'schema':'UNREVIEWED_POSTBUILD'}
        with self.assertRaises(RuntimeError):self.debug()
    def test_different_postbuild_bodies_cannot_be_ignored(self):
        self.config['postbuild_execution']={'schema':'ONE'}
        self.qualification['postbuild_execution']={'schema':'TWO'}
        with self.assertRaises(RuntimeError):self.debug()
    def test_failed_native02_owner_cannot_erase_continuation(self):
        with self.assertRaises(RuntimeError):self.debug()
    def test_release_cannot_accept_direct_postbuild_placement(self):
        self.release();self.config['postbuild_execution']={'schema':'UNREVIEWED_POSTBUILD'}
        with self.assertRaises(RuntimeError):
            local.validate_release_debug_control_binding(self.config,self.qualification,self.before)
    def test_release_native02_owner_cannot_erase_continuation(self):
        self.release()
        with self.assertRaises(RuntimeError):
            local.validate_release_debug_control_binding(self.config,self.qualification,self.before)
if __name__=='__main__':
    suite=unittest.defaultTestLoader.loadTestsFromTestCase(PostbuildBoundaryBaseline)
    result=unittest.TextTestRunner(verbosity=2).run(suite)
    print(json.dumps({'tests':result.testsRun,'failures':len(result.failures),'errors':len(result.errors),
                      'native_tests':0,'fixture':'SYNTHETIC_METADATA_ONLY'}))
    raise SystemExit(0 if result.wasSuccessful() else 1)
