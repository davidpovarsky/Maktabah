"""Read one completed original two-host Debug SDK without reassigning its owners.

The actual producer qualification, source observations, native ABI and return
receipts are immutable inputs. This adds transport provenance to the original
local admission; binary/API/resource/shared-ownership gates remain unchanged.
"""
import hashlib
import json
from pathlib import Path
import subprocess
import sys

SOURCE = '917570b6e00a86235f62261ea31e4f0277f0a42d'
BRANCH = 'otz/original-editor-app-successor-475cf768'
CONTROL = '3d6309af1e184636303017c0089cae33b6967b94'
SCHEMA = 'otzaria.original-editor.local-split-host/1'
ABI_SCHEMA = 'otzaria.original-archived-native-application-input/1'
PROFILE_SHA256 = '6dd324fb6e398dbdafe8d1c534ff1fe501d1e357d5cc76978d30725237573215'
PROFILE_PATH = Path(__file__).with_name('original-editor-split-debug-917570b6.provenance.json')
EXTRA_ROLES = {
    'split_compiler_execution', 'split_compiler_handoff', 'split_consumer_execution',
    'split_consumer_result', 'split_finalization_execution', 'split_ownership',
}


def require(value, reason):
    if not value:
        raise RuntimeError(reason)


def digest(path):
    with Path(path).open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def canonical(value):
    return hashlib.sha256(json.dumps(value, sort_keys=True,
                                    separators=(',', ':')).encode()).hexdigest()


def profile():
    require(PROFILE_PATH.is_file() and not PROFILE_PATH.is_symlink()
            and digest(PROFILE_PATH) == PROFILE_SHA256,
            'Completed split Debug provenance profile changed')
    value = json.loads(PROFILE_PATH.read_bytes())
    require(value['schema'] == 'otzaria.original-editor.split-debug-provenance/1'
            and value['source']['sha'] == SOURCE and value['source']['branch'] == BRANCH
            and value['control_sha'] == CONTROL
            and value['native_acceptance_added'] is False
            and value['editor_ui_acceptance_added'] is False
            and value['release_acceptance_added'] is False,
            'Unreviewed split Debug provenance scope')
    return value


def selected(value):
    return value.get('source_sha') == SOURCE


def exact_file(row):
    path = Path(row['producer_path'])
    require(path.is_absolute() and path.resolve(strict=True) == path
            and path.is_file() and not path.is_symlink()
            and path.stat().st_size == row['bytes'] and digest(path) == row['sha256'],
            'Original split producer receipt changed: ' + str(path))
    return path


def require_qualification(value):
    p = profile()
    require(selected(value) and value.get('control_sha') == CONTROL
            and canonical(value) == p['qualification']['canonical_sha256'],
            'Original completed split qualification changed or was substituted')
    return p


def producer_paths(root, evidence, execution, qualification):
    """Select real existing compiler/finalizer paths; never synthesize evidence."""
    p = require_qualification(qualification)
    require(str(root) == p['producer_root'] and str(evidence) == p['finalization_evidence'],
            'Split packet must use its actual original compiler and finalizer')
    require(canonical(execution) == p['receipts']['split_finalization_execution']['canonical_sha256'],
            'Split finalization execution differs from its actual receipt')
    exact_file(p['qualification'])
    for row in p['receipts'].values():
        exact_file(row)
    return {
        'source_before': exact_file(p['receipts']['source_before']),
        'source_after': exact_file(p['receipts']['source_after']),
        'execution': exact_file(p['receipts']['execution']),
        'manifest': exact_file(p['distribution_manifest']),
        'hanlin': exact_file(p['hanlin_snapshot']),
    }


def expected_observation(p, heart):
    return {
        'schema': 'otzaria.archived-native-split-debug-verification/1',
        'status': 'CURRENT_ORIGINAL_ARCHIVED_NATIVE_AND_SPLIT_PHASE_VERIFIERS_PASS',
        'returncode': 0, 'producer_source_sha': SOURCE,
        'source_observation_sha256': p['receipts']['source_before']['sha256'],
        'abi_sha256': p['receipts']['abi']['sha256'],
        'component_sha256': p['receipts']['abi_archived_component']['sha256'],
        'verifier_sources': p['source_verifiers'],
        'observed_heart': heart, 'source_unchanged': True,
        'new_native_tests': 0, 'new_sdk_or_ui_credit': False,
        'original_split_controller': CONTROL,
        'original_qualification_sha256': p['qualification']['sha256'],
    }


def collect(root, abi_path, source_before, qualification):
    """Use original read-only native and two-host phase validators, once."""
    p = require_qualification(qualification)
    require(str(root) == p['producer_root']
            and abi_path == exact_file(p['receipts']['abi'])
            and source_before == exact_file(p['receipts']['source_before']),
            'Split native verifier must consume its actual source and ABI')
    git = ['git', '--no-replace-objects', '-C', str(root)]
    require(subprocess.check_output(git + ['rev-parse', 'HEAD'], text=True).strip() == SOURCE
            and subprocess.check_output(git + ['rev-parse', 'HEAD^{tree}'], text=True).strip() == p['source']['tree']
            and not subprocess.check_output(git + ['diff', '--name-only', 'HEAD']),
            'Original split source changed before packaging')
    before = json.loads(source_before.read_bytes())
    for name, checksum in p['source_verifiers'].items():
        path = root / name
        require(path.resolve(strict=True) == path and not path.is_symlink()
                and digest(path) == checksum
                and hashlib.sha256(subprocess.check_output(git + ['show', 'HEAD:' + name])).hexdigest() == checksum
                and before['source_inputs'][name]['sha256'] == checksum,
                'Original split native verifier source changed: ' + name)
    control = qualification['execution_control']['controller']
    require(control['sha'] == CONTROL and control['root'] == p['control_root'],
            'Original Debug controller was replaced by another controller')
    control_root = Path(p['control_root'])
    require(subprocess.check_output(['git', '-C', str(control_root), 'rev-parse', 'HEAD'],
                                    text=True).strip() == CONTROL
            and not subprocess.check_output(['git', '-C', str(control_root), 'diff', '--name-only', 'HEAD']),
            'Original Debug controller source changed')
    for name, row in control['files'].items():
        path = control_root / name
        require(path.resolve(strict=True) == path and path.is_file() and not path.is_symlink()
                and path.stat().st_size == row['bytes'] and digest(path) == row['sha256'],
                'Original split controller closure changed: ' + name)
    script = """import json,sys
from pathlib import Path
source,control,abi,before,qualification,handoff,result,executed=map(Path,sys.argv[1:])
sys.path[:0]=[str(control/'Tools/OriginalEditor/ApplicationRelease'),str(source/'Tools/OriginalEditor')]
from application_native_sdk_input import verify,sha
from application_split_transport import validate_phase_pair
q=json.loads(qualification.read_bytes())
observed=verify(source,abi,sha(abi),json.loads(before.read_bytes()))
h=json.loads(handoff.read_bytes())
r=json.loads(result.read_bytes())
e=json.loads(executed.read_bytes())
contract=q['split_host_execution']['contract']
validate_phase_pair(h,r,contract)
validate_phase_pair(h,e,contract)
print(json.dumps(observed,sort_keys=True))
"""
    result = subprocess.run(
        [sys.executable, '-I', '-B', '-c', script, str(root), str(control_root), str(abi_path),
         str(source_before), str(exact_file(p['qualification'])),
         str(exact_file(p['receipts']['split_compiler_handoff'])),
         str(exact_file(p['receipts']['split_consumer_result'])),
         str(exact_file(p['receipts']['split_consumer_execution']))],
        capture_output=True, text=True, timeout=600)
    require(result.returncode == 0,
            'Original split/native verifier failed: ' + result.stderr[-4000:])
    observed = json.loads(result.stdout)
    require(observed == qualification['heart'], 'Original native ABI verification differs')
    for row in p['receipts'].values():
        exact_file(row)
    require_qualification(json.loads(exact_file(p['qualification']).read_bytes()))
    require(not subprocess.check_output(git + ['diff', '--name-only', 'HEAD']),
            'Original split source changed during packaging')
    paths = {name: exact_file(p['receipts'][name])
             for name in EXTRA_ROLES | {'abi_archived_component'}}
    return paths, expected_observation(p, observed)


def validate_configuration(config):
    p = profile()
    require(config.get('schema') == 3 and config.get('producer_kind') == 'local-mac'
            and config.get('abi_provenance') == ABI_SCHEMA
            and config.get('configuration') == 'Debug' and config.get('platform') == 'iphonesimulator'
            and config.get('source_sha') == SOURCE and config.get('control_sha') == CONTROL
            and config.get('qualification_sha256') == p['qualification']['sha256']
            and 'postbuild_execution' not in config and 'debug_execution_control' not in config,
            'Unreviewed split Debug source, controller, variant or qualification')
    for key in ['execution_control', 'split_host_execution', 'packaging_continuation']:
        require(canonical(config.get(key)) == p['canonical_fields'][key],
                'Original split Debug provenance field changed: ' + key)
    for name, row in p['receipts'].items():
        actual = config.get('local_receipts', {}).get(name, {})
        require(actual.get('bytes') == row['bytes'] and actual.get('sha256') == row['sha256'],
                'Original split receipt identity changed: ' + name)


def validate_control(config, qualification, before):
    p = require_qualification(qualification)
    validate_configuration(config)
    require(canonical(before) == p['receipts']['source_before']['canonical_sha256'],
            'Original split compiler source observation changed')
    for name in ['control_sha', 'execution_control', 'split_host_execution', 'packaging_continuation']:
        require(config[name] == qualification[name], 'Split Debug qualification/configuration drift: ' + name)
    return {
        'schema': SCHEMA, 'source_sha': SOURCE, 'controller_sha': CONTROL,
        'compiler': qualification['split_host_execution']['compiler'],
        'consumer': qualification['split_host_execution']['consumer'],
        'qualification_sha256': p['qualification']['sha256'],
        'new_native_or_release_acceptance': False,
    }


def controller_fields(root, before, qualification, execution):
    p = require_qualification(qualification)
    require(str(root) == p['producer_root']
            and canonical(before) == p['receipts']['source_before']['canonical_sha256']
            and canonical(execution) == p['receipts']['split_finalization_execution']['canonical_sha256'],
            'Original split controller paths or execution differ')
    return {key: qualification[key] for key in
            ['control_sha', 'execution_control', 'split_host_execution', 'packaging_continuation']}


def validate_abi(values, config, heart, before, *, source_before_role='source_before'):
    p = profile()
    validate_configuration(config)
    require(source_before_role == 'source_before'
            and canonical(before) == p['receipts']['source_before']['canonical_sha256']
            and canonical(heart) == p['canonical_fields']['heart'],
            'Split native provenance cannot replace another source or Release ABI')
    for name, row in p['receipts'].items():
        require(canonical(values[name]) == row['canonical_sha256'],
                'Original split receipt content changed: ' + name)
    abi, component = values['abi'], values['abi_archived_component']
    require(abi['native_component'] == component
            and abi['consumer_source_sha'] == SOURCE
            and abi['consumer_execution_sha256'] == config['local_execution_sha256']
            and abi['native_receipts_modified'] is False and abi['native_builds_replayed'] == 0,
            'Split native input changed or borrowed another compiler owner')
    require(heart == {
        'schema': ABI_SCHEMA, 'receipt_sha256': p['receipts']['abi']['sha256'],
        'app_source_sha': SOURCE, 'producer_kind': 'local-mac', **component,
        'status': 'PASS', 'original_component_status': component['status'],
    }, 'Split SDK did not consume the exact archived native component')
    observation = values['abi_archived_verification']
    require(observation == expected_observation(p, heart)
            and type(observation['returncode']) is int and observation['returncode'] == 0
            and type(observation['new_native_tests']) is int and observation['new_native_tests'] == 0,
            'Original split/native validators were not preserved')
    split = config['split_host_execution']
    executed = values['split_consumer_execution']
    result = values['split_consumer_result']
    compiler = values['split_compiler_execution']
    require(compiler['status'] == 'COMPILER_EXPORT_READY_RUNTIME_NOT_RUN'
            and compiler['external_consumer_build'] == 'NOT_RUN'
            and compiler['original_framework_build'] == 'PASS'
            and split['compiler_handoff_sha256'] == p['receipts']['split_compiler_handoff']['sha256']
            and split['consumer_result_sha256'] == p['receipts']['split_consumer_result']['sha256']
            and split['consumer_receipt'] == result
            and split['consumer_execution'] == executed['split_execution']
            and result['execution_sha256'] == p['receipts']['split_consumer_execution']['sha256']
            and result['retained_signed_consumer'] == executed['retained_signed_consumer']
            and result['retained_signed_consumer']['consumer_producer'] == executed['execution_identity']
            and result['retained_signed_consumer']['framework_producer'] == before['execution_identity']
            and executed['execution_identity']['run_id'] != before['execution_identity']['run_id']
            and values['split_finalization_execution']['split_host_execution'] == split
            and values['split_ownership']['original_qualification_sha256']
                == p['receipts']['split_finalization_execution']['sha256'],
            'Compiler, independent consumer, finalizer or ownership custody changed')
    return {
        'schema': ABI_SCHEMA, 'current_debug_owner_source': SOURCE,
        'current_debug_owner_execution_sha256': config['local_execution_sha256'],
        'original_native_producer_identity': component['original_native_producer_identity'],
        'component_sha256': p['receipts']['abi_archived_component']['sha256'],
        'scope': 'EXACT_ORIGINAL_ARCHIVED_NATIVE_COMPONENT_AND_SPLIT_DEBUG_PROVENANCE_ONLY',
        'native_builds_replayed': 0, 'new_sdk_or_ui_credit': False,
    }
