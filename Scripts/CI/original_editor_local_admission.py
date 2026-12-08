"""Transport and provenance for a genuinely qualified dedicated-Mac SDK.

This is the local producer variant of the complete shared-runtime contract.
The original binary, API, English/Hebrew, resource and ownership gates remain in
hq-original-editor-distribution.py. No GitHub run/artifact ID is manufactured.
"""
from datetime import datetime
import hashlib
import json
from pathlib import Path
import re
import shutil
import stat
import uuid
import zipfile

import original_editor_saved_body_abi as saved_body_abi

REPOSITORY = 'davidpovarsky/anytype-swift'
QUALIFIED = 'ACTUAL_ORIGINAL_FRAMEWORK_EXTERNAL_IMPORT_LINK_RESOURCES_PASS'
ROLES = {'execution', 'source_before', 'source_after', 'abi'}
DONOR_SCHEMA = 'otzaria.original-import-donor-sdk-input/1'
DONOR_SOURCE = '34b8a7c5ddb34e9287acdb5c189849eeac8cff86'
DONOR_POLICY = 'Tools/OriginalEditor/AnnotationExchange/abi_donor_policy.json'
DONOR_ROLES = {'abi_donor_policy', 'abi_donor_execution', 'abi_donor_source_before',
               'abi_donor_abi', 'abi_donor_debug_qualification', 'abi_donor_pinned_wrapper'}
DONOR_INPUTS = {'Anytype/Sources', 'Anytype/Resources', 'Modules', 'Dependencies/Middleware',
                'Tools/OriginalEditor/ABIPinnedWrapper', 'Tools/OriginalEditor/GeneratedImport',
                'Tools/PinkhaNativeDerived', 'Tools/OriginalEditor/build_local_import_abi.py'}
MINIAPPS_CONTRACT = 'b8a02497aeabab316d85daf2dab5045b1d94dac98a14b7ccc89a3b7c9a6509c0'
FILES_MINIAPPS_CONTRACT = '6ba6e80fad98cbcf967df2866134369df3310b0b231dd462cb0a4c2e71f44141'


# A second reviewed donor preserves the genuinely regenerated schema3 ABI.
# It is distinct from the historical 34b input and cannot inherit its identity.
FILES_DONOR_SOURCE = '1f90175b006be0a19a4e1804f858caaf59d6c174'
FILES_DONOR_POLICY = 'Tools/OriginalEditor/MiniApps/abi_donor_1f90175b.json'
FILES_DONOR_POLICY_SHA256 = 'b9053998299a484604e1ae2d9bc7c4a52afa6df1ccd58b07b4e3cb9ccfb553e6'
FILES_DONOR_VERIFIER = 'Tools/OriginalEditor/donor_abi_input.py'
FILES_DONOR_VERIFIER_SHA256 = 'a3f9cb16256a7adefd01cf139c1a850990d2ad668c99405cc20667cf91fab7ef'
FILES_DONOR_INPUTS = DONOR_INPUTS | {
    'OriginalEditorFramework', 'Tools/OriginalEditor/ImportRPC',
    'Tools/OriginalEditor/NativeRegeneration', 'Tools/OriginalEditor/fresh_swift_input.py',
    'Tools/OriginalEditor/reused_abi_history.py', 'Tools/OriginalEditor/import_abi_input.py'}
FILES_DONOR_ROLES = {'abi_donor_generation_qualification', 'abi_donor_changed_swift_qualification',
                    'abi_donor_final_native_rpc_union', 'abi_donor_fresh_verification'}


def donor_policy_scope(source=None):
    source = DONOR_SOURCE if source is None else source
    require(source in (DONOR_SOURCE, FILES_DONOR_SOURCE), 'Unreviewed original native ABI donor source')
    fresh = source == FILES_DONOR_SOURCE
    return {
        'source': source,
        'path': FILES_DONOR_POLICY if fresh else DONOR_POLICY,
        'schema': 'otzaria.native-abi-donor-policy/2' if fresh else 'otzaria.native-abi-donor-policy/1',
        'inputs': FILES_DONOR_INPUTS if fresh else DONOR_INPUTS,
        'extra_roles': FILES_DONOR_ROLES if fresh else set(),
        'donor_branch': ('codex/anytype-original-miniapps-facade-20261125' if fresh else
                         'codex/otzaria-local-annotation-sdk-20261124'),
        'current_branch': ('codex/anytype-original-sdk-collections13-20261125' if fresh else
                           'codex/anytype-original-miniapps-facade-20261125'),
    }


FRESH_SCHEMA = 'otzaria.original-import-local-sdk-input/3'
FRESH_ROLES = {'abi_generation_qualification', 'abi_changed_swift_qualification',
               'abi_final_native_rpc_union', 'abi_pinned_wrapper', 'abi_fresh_verification'}
FRESH_VERIFIERS = {
    'Tools/OriginalEditor/import_abi_input.py':
        '0cf0497de8847bc522880dd3ccd84e974770a56732ca99485574975422242f03',
    'Tools/OriginalEditor/fresh_swift_input.py':
        'edd9146acfb35f3b190eab88412c30b695f3befeeae5098bf8db421d8e9a1a28',
    'Tools/OriginalEditor/ABIPinnedWrapper/pinned_wrapper.py':
        '178262cdfd5d8b07fb0d8915bb394150ef8988de5fe2115f02bac735f6c65289',
}


def validate_fresh_abi(values, config, heart, before):
    """Retain the new original native/Swift producers without rewriting history."""
    abi, rows = values['abi'], config['local_receipts']
    require(config.get('abi_provenance') == FRESH_SCHEMA
            and config.get('public_host_contract_sha256') == FILES_MINIAPPS_CONTRACT
            and abi.get('schema') == heart.get('schema') == FRESH_SCHEMA,
            'Fresh original ABI requires its explicit complete files contract')
    observation = values['abi_fresh_verification']
    require(observation.get('schema') == 'otzaria.current-original-abi-verification/1'
            and observation.get('status') == 'CURRENT_ORIGINAL_ABI_VERIFIER_PASS'
            and observation.get('returncode') == 0
            and observation.get('producer_source_sha') == config['source_sha']
            and observation.get('source_observation_sha256') == rows['source_before']['sha256']
            and observation.get('abi_sha256') == rows['abi']['sha256']
            and observation.get('verifier_sources') == FRESH_VERIFIERS
            and observation.get('observed_heart') == heart
            and observation.get('new_native_tests') == 0
            and observation.get('new_sdk_or_ui_credit') is False
            and observation.get('source_unchanged') is True
            and all(before.get('source_inputs', {}).get(name, {}).get('sha256') == digest
                    for name, digest in FRESH_VERIFIERS.items()),
            'Fresh original ABI was not reverified by its exact qualified source')
    require(set(abi.get('qualification_receipts', {})) == {
                'generation_qualification', 'changed_swift_qualification', 'final_native_rpc_union'},
            'Fresh generation, Swift and native origins are incomplete')
    for name, reference in abi['qualification_receipts'].items():
        row = rows['abi_' + name]
        require(reference.get('sha256') == row['sha256'] and reference.get('bytes') == row['bytes'],
                'Fresh original qualification receipt differs: ' + name)
    generation = values['abi_generation_qualification']
    swift = values['abi_changed_swift_qualification']
    native = values['abi_final_native_rpc_union']
    require(generation.get('status') == 'PASS'
            and generation.get('aggregate_producer_outcome') == 'FAIL'
            and generation.get('output_counts') == {'native': 11, 'swift': 696, 'middleware': 37}
            and generation.get('generators_replayed_by_abi') == 0
            and generation.get('source_receipt_sha256')
                == 'd7e1074b46a52d7d559304045110da3e13b40630208520566ff840bf12c357e7',
            'Fresh ABI transport cannot replace the original failed generation history')
    swift_execution = swift.get('local_execution', {})
    require(swift.get('status') == 'PASS' and swift.get('execution_origin') == 'local-mac'
            and swift.get('github_run_id') is None
            and swift.get('primary_count') == 2 and swift.get('input_files') == 689
            and swift.get('typecheck_invocations') == 1
            and swift.get('generated_index_sha256') == generation.get('generated_index_sha256')
            and swift.get('generation_replayed') is False and swift.get('full_sdk_typechecked') is False
            and swift.get('historical_missing_receipts_replaced') is False
            and swift.get('owned_command_groups_drained') is True
            and swift.get('original_control_source') == 'fc4a84f68d26bcf36a8662367d08475b4024824a'
            and swift.get('local_execution_sha256')
                == '73ee9eecbf04882d4cb8803adf838ae8bd7a157dbada5bda65c4589d7e74f28e'
            and swift_execution.get('execution_id') == 'local-580a9308-fd9a-4dc7-a2a5-aab8e73205a2'
            and swift_execution.get('control_head') == swift['original_control_source']
            and swift_execution.get('execution_origin') == 'local-mac'
            and swift_execution.get('github_run_id') is None
            and swift.get('source_receipt_sha256')
                == '207aaabf0840383ad19453ab68e34ebc9c892f1aa0f8cae962dae23023894e5f'
            and swift.get('raw_evidence_index_sha256')
                == 'c51e53500db9ac57ccde6643f9f812f958f5e443616bfd1614d4212e98b9cf32',
            'Fresh Swift origin or bounded original execution scope differs')
    counts = {'native9': 9, 'rpc9': 9, 'cancel_panic': 1, 'bundled_semantic': 6,
              'schema_closure': 11, 'relation_target_closure': 12,
              'imported_creation_date': 6, 'bounded_native_metadata': 12}
    require(native == abi.get('native_qualification') == heart.get('native_qualification')
            and native.get('schema') == 'otzaria.fresh-native-rpc-union-qualification/1'
            and native.get('status') == 'PASS' and native.get('execution_origin') == 'local-mac'
            and native.get('github_run_id') is None
            and native.get('original_control_source') == native.get('source_sha')
                == 'c7e9935eb36a47f73d04cf72ea45472d3f2a8a70'
            and native.get('native_source_tree') == config['native_source_tree']
            and native.get('counts') == {name: {'passes': count, 'failures': 0, 'skipped': 0, 'not_run': 0}
                                        for name, count in counts.items()}
            and all(type(value) is int for group in native.get('counts', {}).values() for value in group.values())
            and native.get('source_module_link_stability') == 'PASS'
            and native.get('owned_command_groups_drained') is True
            and native.get('historical_missing_receipts_replaced') is False
            and native.get('full_sdk_accepted') is False and native.get('editor_ui_accepted') is False,
            'Fresh native66 origin, count or source scope differs')
    wrapper, reference, proof = values['abi_pinned_wrapper'], abi['pinned_wrapper'], heart['pinned_wrapper']
    require(rows['abi_pinned_wrapper']['sha256'] == reference['sha256']
            and rows['abi_pinned_wrapper']['bytes'] == reference['bytes']
            and all(wrapper.get(key) == value for key, value in proof.items()
                    if key not in {'receipt_sha256', 'targets'})
            and [row.get('target') for row in wrapper.get('targets', [])] == proof['targets'],
            'Fresh original three-target wrapper receipt differs')
    require(abi.get('generated_files_verified') == heart.get('generated_files_verified') == 733
            and abi.get('generated_files_written') == heart.get('generated_files_written') == 0
            and abi.get('generators_replayed') == 0 and abi.get('source_unchanged_after_bind') is True
            and abi.get('verified_architectures') == {'ios': ['arm64'], 'ios-simulator': ['arm64', 'x86_64']}
            and abi.get('lib_files') == heart.get('lib_files') and len(abi.get('lib_files', [])) == 17,
            'Fresh original generated source or installed native ABI closure differs')
    return {'schema': FRESH_SCHEMA, 'native_control_source': native['source_sha'],
            'changed_swift_control_source': swift['original_control_source'],
            'changed_swift_local_execution_sha256': swift['local_execution_sha256'],
            'native_tests_rerun_by_transport': False, 'new_sdk_or_ui_credit': False,
            'scope': 'EXACT_FRESH_ORIGINAL_NATIVE_SWIFT_ABI_PROVENANCE_ONLY'}


# Explicit successor for the original 04e0 native component reused by the
# separately compiled application50b SDK. The Mac never becomes its ABI producer.
ARCHIVED_APPLICATION_SCHEMA = 'otzaria.original-archived-native-application-input/1'
ARCHIVED_APPLICATION_SOURCE = 'f34d0ffecf613c1219ac5bab00ae2bde2ca03507'
ARCHIVED_APPLICATION_BRANCH = 'otz/original-editor-application50b-82e3b3e5'
ARCHIVED_APPLICATION_CONTRACT = 'e32e9a46b7c7cfca96f853819b7363c51c45f52903306e344595c49480c20bf3'
ARCHIVED_COMPONENT_PATH = 'docs/otzaria-integration/20261205-original-editor-application50b/ORIGINAL-NATIVE-COMPONENT.json'
ARCHIVED_COMPONENT_SHA256 = '61bbbba15e2645a261066a21633e9ecd2bd6539d9eae4559798ee87734d3d8f3'
ARCHIVED_APPLICATION_ROLES = {'abi_archived_component', 'abi_archived_verification'}
ARCHIVED_APPLICATION_VERIFIERS = {
    "Tools/OriginalEditor/additive_facade_source.py": "d0ce9445e6715cb8114d38b131b64e8b75c0224473dae56ab3d5de3c2357c5a3",
    "Tools/OriginalEditor/application_control_adaptation.py": "08d109c079e48022e1ad57fa7926baeba2f8075db284d368e322045735ef784a",
    "Tools/OriginalEditor/application_framework_profile.py": "a045424b8858ca066b1b214a297822e61e9d2288e5509814af5bc22024f77b95",
    "Tools/OriginalEditor/application_local_execution.py": "735db296a3c240076411880d0646dfcd94afc0caad97784f76c5659d8efddb48",
    "Tools/OriginalEditor/application_native_sdk_input.py": "1c9931d13758390ab09f6f86f297067d307c9f13dd1ca5d0e84058f5284470a6",
    "Tools/OriginalEditor/application_source_transition.py": "69d47f211d3df9031db2344368e92d79512cdd9888052c99ab5758513ff6ef05",
    "Tools/OriginalEditor/assistant_dependency_source.py": "ceff0bcba9d67ce46dbfb4a7a81bdd65a11cf95849d7482ebf44acb8e9b1685d",
    "Tools/OriginalEditor/fresh_swift_input.py": "edd9146acfb35f3b190eab88412c30b695f3befeeae5098bf8db421d8e9a1a28",
    "Tools/OriginalEditor/generated_import_source.py": "d6dce2d12b290f37cd1819c707fe649f7e2c4ccdaa9f9e5914b8d2b434dddbb6",
    "Tools/OriginalEditor/hosted_compiler_source.py": "a589833667bbf9fd91501a982b19a7553e37637068ec9cdd48530c8f870e19ac",
    "Tools/OriginalEditor/hosted_framework_profile.py": "ff6f2a11a1466092cf68d859b96d61f7bcc1b6bb98f7f8b2259e4635bd130a18",
    "Tools/OriginalEditor/hosted_import_abi_input.py": "babad33281a56af7add8fbb17146ed72e22d897013763a6655dc0d24e2c92424",
    "Tools/OriginalEditor/hosted_native_sdk_input.py": "d0f616990ee0d5b80b154cfab383fa2b2b4da0a80796f34f652755f719a5b639",
    "Tools/OriginalEditor/hosted_shared_torah_source.py": "6a3397fe780d6e2d10ae49bd2a98a21c21fe5be4a5997b32501c77f39d1dc79b",
    "Tools/OriginalEditor/lifecycle_batch_source.py": "53bbd63f67e3f5ac20e91afc339c279d2a04fff0b078568d0e13ed4707408887",
    "Tools/OriginalEditor/local_execution.py": "cdc94d827dcb5351315f824baeb5c4f376ff7262dc0421bb0173efb59049924f",
    "Tools/OriginalEditor/miniapps_facade_source.py": "533eeaa93e9b0f41700cd21a2772f8c7e7d2ce1478fb5a63bd1c8349af54cd86",
    "Tools/OriginalEditor/native_files_source.py": "47083ab6a53b35d83a1cbf67c3fd7598c33317e42ce65d21a4eebe5aab14566f",
    "Tools/OriginalEditor/pbx_source.py": "113436ddb2837c9d0c65a650dbde8fe18461c0421a94f6830f60f55961332055",
    "Tools/OriginalEditor/reused_abi_history.py": "110a0ba9adf4b8eb44fdb0dd1671ab525ec8ed8a6b1b1972746bcc6ff5944b5c",
    "Tools/OriginalEditor/wave1_source.py": "eeeeca52f20a1bf57f019072bdad2b840c4bcd83a7b36f40324554e4b1c12f32",
    "Tools/OriginalEditor/wave3_pasteboard_source.py": "caa31fec5e9585cc5f5702db1c236b9e26c963d461ae43666ad6846eca5b57de",
}


def validate_archived_application_abi(values, config, heart, before, *, source_before_role='source_before'):
    """Bind the immutable native producer to its actual Debug owner, also in Release."""
    rows = config['local_receipts']
    require(source_before_role in {'source_before', 'abi_source_before'}
            and config.get('abi_provenance') == ARCHIVED_APPLICATION_SCHEMA
            and config.get('source_sha') == ARCHIVED_APPLICATION_SOURCE
            and config.get('public_host_contract_sha256') == ARCHIVED_APPLICATION_CONTRACT,
            'Archived original component requires its explicit reviewed application source')
    owner = before.get('execution_identity', {})
    execution = owner.get('local_execution', {})
    require(before.get('head_sha') == config['source_sha']
            and owner.get('producer_kind') == 'local-mac'
            and owner.get('source_sha') == config['source_sha']
            and execution.get('source_sha') == config['source_sha']
            and execution.get('head_branch') == ARCHIVED_APPLICATION_BRANCH
            and owner.get('run_id') == execution.get('execution_id'),
            'Archived component lost its original current Debug owner')
    abi, component = values['abi'], values['abi_archived_component']
    require(set(abi) == {'schema', 'consumer_source_sha', 'consumer_execution_sha256',
                        'archive_root', 'native_receipts_modified', 'native_builds_replayed',
                        'native_component'}
            and abi.get('schema') == ARCHIVED_APPLICATION_SCHEMA
            and abi.get('consumer_source_sha') == config['source_sha']
            and abi.get('consumer_execution_sha256') == owner.get('local_execution_sha256')
            and abi.get('native_receipts_modified') is False
            and type(abi.get('native_builds_replayed')) is int and abi['native_builds_replayed'] == 0,
            'Archived native reference was relabelled or borrowed another execution')
    archive_root = abi.get('archive_root')
    require(isinstance(archive_root, str) and Path(archive_root).is_absolute()
            and '..' not in Path(archive_root).parts,
            'Archived native retention path is not an original absolute identity')
    # This is the exact public original component record, including every one
    # of its 17 native files, 10 equal source scopes and all historical counts.
    require(rows['abi_archived_component']['sha256'] == ARCHIVED_COMPONENT_SHA256
            and component == abi['native_component']
            and component.get('native_source') == '04e0ab2c916542597a40f3a84669cee7fc44d529'
            and component.get('native_run_id') == '46259857756'
            and component.get('status') == 'PASS_ORIGINAL_ARCHIVED_NATIVE_COMPONENT_ONLY'
            and component.get('native_qualification', {}).get('native_source_tree')
                == config.get('native_source_tree'),
            'Archived original native component bytes, source or scope differ')
    expected_heart = {
        'schema': ARCHIVED_APPLICATION_SCHEMA, 'receipt_sha256': rows['abi']['sha256'],
        'app_source_sha': config['source_sha'], 'producer_kind': 'local-mac', **component,
        'status': 'PASS', 'original_component_status': component['status'],
    }
    require(heart == expected_heart,
            'Qualified framework did not consume this exact original archived native component')
    generated = before.get('generated_import_source', {})
    adoption = generated.get('application_sdk50b_source_adoption', {})
    require(adoption.get('schema') == 'otzaria.original-editor-application-sdk50b-source/1'
            and adoption.get('current_source') == config['source_sha']
            and adoption.get('base_source') == 'be91054a401c4d70d1d31a81730c8dfbd281ab0d'
            and adoption.get('hanlin_source') == '50b69740252c519d46a46ec0e766b17cf25c8064'
            and adoption.get('torahkit_source') == 'fc4b0aca347e6ad9f9172231b3f06d0fba184fea'
            and type(adoption.get('native_abi_input_changes')) is int
            and type(adoption.get('generated_source_changes')) is int
            and adoption['native_abi_input_changes'] == adoption['generated_source_changes'] == 0
            and adoption.get('application_acceptance') is False
            and adoption.get('native_acceptance') is False
            and generated.get('committed_generated_blobs') == generated.get('working_generated_files') == 733,
            'Archived component cannot admit changed native/generated application inputs')
    observation = values['abi_archived_verification']
    require(observation == {
        'schema': 'otzaria.archived-native-application-verification/1',
        'status': 'CURRENT_ORIGINAL_ARCHIVED_NATIVE_VERIFIER_PASS', 'returncode': 0,
        'producer_source_sha': config['source_sha'],
        'source_observation_sha256': rows[source_before_role]['sha256'],
        'abi_sha256': rows['abi']['sha256'], 'component_sha256': ARCHIVED_COMPONENT_SHA256,
        'verifier_sources': ARCHIVED_APPLICATION_VERIFIERS,
        'observed_heart': heart, 'source_unchanged': True,
        'new_native_tests': 0, 'new_sdk_or_ui_credit': False,
    } and type(observation.get('returncode')) is int
      and type(observation.get('new_native_tests')) is int
      and observation.get('source_unchanged') is True
      and observation.get('new_sdk_or_ui_credit') is False
      and all(before.get('source_inputs', {}).get(name, {}).get('sha256') == digest
              for name, digest in ARCHIVED_APPLICATION_VERIFIERS.items()),
            'Archived component was not reverified by its exact original source')
    return {
        'schema': ARCHIVED_APPLICATION_SCHEMA,
        'original_native_producer_identity': component['original_native_producer_identity'],
        'component_sha256': ARCHIVED_COMPONENT_SHA256,
        'current_debug_owner_source': config['source_sha'],
        'current_debug_owner_execution_sha256': owner['local_execution_sha256'],
        'native_builds_replayed': 0, 'new_sdk_or_ui_credit': False,
        'scope': 'EXACT_ORIGINAL_ARCHIVED_NATIVE_COMPONENT_PROVENANCE_ONLY',
    }


def require(value, reason):
    if not value:
        raise RuntimeError(reason)



# This external Debug controller is separately reviewed from application f34 and
# the historical 04e0 native component. It never replaces either identity.
EXTERNAL_DEBUG_CONTROL_SCHEMA = 'otzaria.original-editor.application-debug-control/1'
EXTERNAL_DEBUG_CONTROL = {
    'sha': '9e26543d5fc567e84508e2897d367bffc1e4ff05',
    'tree': '4249b50f5e20761b5e9066cbb3ce9b84589618f6',
    'files_sha256': 'fe7885078636198f1941204239dd0c80263271140599ae49655bacb2ae0dbe3a',
}
EXTERNAL_DEBUG_RUNNER = 'Tools/OriginalEditor/ApplicationRelease/run_application_debug_requalification.py'
ORIGINAL_APPLICATION_RUNNER = {
    'path': 'Tools/OriginalEditor/run_application_framework_acceptance.py',
    'sha256': '20c0d3cce6045ec45d665b07e5bff670d151fccaf4b3f59233c0b6d6c3dd2342',
}


# Separately reviewed fresh compiler and continuation. These identities never
# replace the historical Debug/native02 route or confer runtime acceptance.
FRESH_DEBUG_CONTROL = {
    'sha': 'ab611fb9341e7c4f68db22b13f9b43c1b985fa27',
    'tree': '5d8c0de993ad4221021d0ff5902f1ff4171c8db7',
    'files_sha256': '70caffcdee3b8497cae1454f92acbff9d0c4ba448951e9168ff0fbb1598bce89',
}
FRESH_POSTBUILD_SCHEMA = 'otzaria.original-editor.fresh-postbuild-execution/1'
FRESH_POSTBUILD_COMPILED_EXECUTION = 'local-aa4e2f40-6080-4afa-87f9-dbb4e3d74951'
FRESH_POSTBUILD_LOCAL_EXECUTION_SHA256 = 'd325960b7c5bf1288e34b261d8bbd59c89f3fdadebe98e3ca0b64cf733f61e5c'
FRESH_POSTBUILD_COMPILED_OBSERVATION_SHA256 = '298c63479b6be142b33a3cb74b870710ad74d3b769df61596bf1eba14a3a6521'
FRESH_POSTBUILD_CONTROL = {
    'sha': '7075d00e470866d681927b045cd2903b51569847',
    'tree': '34854ece9372670ef532b7b4ac8d5fa227def500',
    'files_sha256': 'c4f86cbc68af3ccc4e016d3822c49709c28b206d387376d23eb56179a1c27fa6',
    'anchor_sha256': '7cde8a907f23a5c92c9c1e6dcfd56f5ac86ca03e9bf8964d9b93c9361b0d4bde',
    'anchor_body_sha256': '18b9723156a37f15959bae0f531ebf2becb8b6e5f8b4b977eb8b5af66ec402b0',
}
FRESH_POSTBUILD_FIRST_EXECUTION = 'local-820688e1-e2f2-42e7-ab1c-9a1d2975d3c1'
FRESH_POSTBUILD_SECOND_EXECUTION = 'local-4e4f69d1-c0d2-43b8-bd3b-9d860c675817'
FRESH_POSTBUILD_SECOND_CONTROL = {
    'sha': '134ffefae8edc7e8c14f5c06b6b5fe2f06f72aba',
    'tree': 'a27f4c5bd0fe2b4d1d626d6ed2d11f0323e85534',
    'files_sha256': 'a55d92ae8dceff9cc5dce7c5e07c0b8d783be4ba4d81f84cbb15e40f086ea7c2',
    'predecessor_sha256': '89d94f8bedf1f7f4db9c12541e38d18b28cbc77e6274c3b1b70629ec8a0c38bd',
    'predecessor_body_sha256': 'c00c6b4ce97a92f896433f6f424b880b434ce4028e144cc17066c76631f31608',
}
FRESH_POSTBUILD_PREDECESSOR = 'Tools/OriginalEditor/ApplicationRelease/fresh05-postbuild01-closed.json'
FRESH_POSTBUILD_RUNNER = 'Tools/OriginalEditor/ApplicationRelease/run_application_debug_fresh_postbuild.py'
FRESH_POSTBUILD_ANCHOR = 'Tools/OriginalEditor/ApplicationRelease/fresh05-postbuild-inputs.json'
FRESH_POSTBUILD_REEXPORT = {
    'status': 'EXACT_ORIGINAL_FRESH05_EXPORT_BYTES',
    'original_manifest_sha256': '5b872024820017d9fa1fbaebeb483fe5aea0dcf71aaf814252044261884cf925',
    'files': 7949, 'bytes': 2117861991, 'new_framework_builds': 0,
}


def validate_external_debug_control(observation, control_sha, before):
    fresh = control_sha == FRESH_DEBUG_CONTROL['sha']
    control = FRESH_DEBUG_CONTROL if fresh else EXTERNAL_DEBUG_CONTROL
    require(not fresh or before.get('execution_identity', {}).get('run_id')
            == FRESH_POSTBUILD_COMPILED_EXECUTION,
            'Fresh Debug controller cannot replace another compiler owner')
    keys = {'schema', 'source_sha', 'controller', 'actual_runner', 'original_source_runner',
            'original_local_descriptor_runner_is_source_guard', 'actual_runtime_assertions_removed',
            'native_abi_verifiers_changed', 'retained_cache_grants_acceptance'}
    require(type(observation) is dict and set(observation) == keys
            and observation['schema'] == EXTERNAL_DEBUG_CONTROL_SCHEMA
            and observation['source_sha'] == ARCHIVED_APPLICATION_SOURCE
            and observation['original_local_descriptor_runner_is_source_guard'] is True
            and observation['actual_runtime_assertions_removed'] is False
            and observation['native_abi_verifiers_changed'] is False
            and observation['retained_cache_grants_acceptance'] is False,
            'External Debug control is incomplete or claims changed acceptance')
    controller = observation['controller']
    require(type(controller) is dict
            and set(controller) == {'repository', 'sha', 'tree', 'root', 'files'}
            and controller['repository'] == REPOSITORY
            and controller['sha'] == control_sha == control['sha']
            and controller['tree'] == control['tree']
            and isinstance(controller['root'], str) and Path(controller['root']).is_absolute()
            and '..' not in Path(controller['root']).parts
            and str(Path(controller['root'])) == controller['root'],
            'External Debug controller differs from the explicitly reviewed Git identity')
    files = controller['files']
    require(type(files) is dict and files, 'External Debug controller file closure is absent')
    for name, row in files.items():
        require(isinstance(name, str) and name.startswith('Tools/OriginalEditor/ApplicationRelease/')
                and str(Path(name)) == name and '..' not in Path(name).parts
                and type(row) is dict and set(row) == {'bytes', 'sha256'}
                and type(row['bytes']) is int
                and (row['bytes'] > 0 or (fresh and name in POSTBUILD_SIGNING_EMPTY_LOGS
                    and row['bytes'] == 0
                    and row['sha256'] == 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855'))
                and isinstance(row['sha256'], str) and re.fullmatch(r'[a-f0-9]{64}', row['sha256']),
                'Malformed external Debug controller source member')
    closure = hashlib.sha256(json.dumps(files, sort_keys=True, separators=(',', ':')).encode()).hexdigest()
    require(closure == control['files_sha256']
            and EXTERNAL_DEBUG_RUNNER in files
            and observation['actual_runner'] == {
                'path': EXTERNAL_DEBUG_RUNNER, 'sha256': files[EXTERNAL_DEBUG_RUNNER]['sha256']}
            and observation['original_source_runner'] == ORIGINAL_APPLICATION_RUNNER
            and before.get('head_sha') == ARCHIVED_APPLICATION_SOURCE
            and before.get('source_inputs', {}).get(ORIGINAL_APPLICATION_RUNNER['path'], {}).get('sha256')
                == ORIGINAL_APPLICATION_RUNNER['sha256'],
            'External Debug runner/source closure cannot replace the original application guard')
    return {'control_sha': control_sha, 'control_tree': controller['tree'],
            'file_map_sha256': closure, 'files': len(files),
            'actual_runner': observation['actual_runner'],
            'original_source_runner': observation['original_source_runner'],
            'scope': 'EXACT_EXTERNAL_DEBUG_CONTROLLER_PROVENANCE_ONLY',
            'native_stageb_qualified': False}


# Explicit provenance for the published post-build continuation. The framework
# compiler owner and its original closed failure remain separate and immutable.
POSTBUILD_SCHEMA = 'otzaria.original-editor.application-postbuild-execution/1'
POSTBUILD_COMPILED_EXECUTION = 'local-b8279783-2661-4e9a-a366-035cfaf4ca9f'
POSTBUILD_LOCAL_EXECUTION_SHA256 = 'a3c6c4a744b680a2705b59bc0157632ac3ad01e0b1e5ce360ac01f6983bce4c2'
POSTBUILD_COMPILED_OBSERVATION_SHA256 = 'eb219c6f8c2e4c23ab099f8174d8bac1e8fca5f80d0750d55313a76cdc589fa0'
POSTBUILD_CONTROL = {
    'sha': '45c2f50e10775ba89a76c0c04a4e9505f78509ce',
    'tree': 'd1f8246f019be9641eaee0f1bcf1e99306d48fc4',
    'files_sha256': '0c7fc9eef76a85dd3a1b1471347d8ab00a66dc6a84e6ed539676067fa6435ac3',
    'anchor_sha256': 'f8652e90b6102cf44c3c47c68121075b9c9c9dc587cc24be6b9d660ff3a43999',
    'anchor_body_sha256': 'ac571803dc226843ceb6a17954d99f71650b6dc86fcad43be2cb64caf3885075',
}
# This successor preserves the failed 45c2 continuation as an additional
# immutable input. It carries no framework build or runtime acceptance.
POSTBUILD_SIGNING_EXECUTION = 'local-87cbfb06-d6fc-4157-9d8d-197f74a6874c'
POSTBUILD_PREDECESSOR_EXECUTION = 'local-412f612d-feca-49f3-9c06-018317a6efb9'
POSTBUILD_SIGNING_CONTROL = {
    'sha': 'f457074bee12f15ea805306ba04a7a4909ca7f1b',
    'tree': '084d8f78a45b1f5dac1f44e7c871e6b423c9b470',
    'files_sha256': '9742d0174488e7211069f491c4cb6a04a69a9ad95b2f75ab814cd720184bfd61',
    'predecessor_sha256': '943705caa7adc4003e35ff19588fcba0e377b7b4d38dc9aab1cd45d6577f94c2',
    'predecessor_body_sha256': '34c29b184770efaa2d23172a4a3bb112dd82b872b07805b0a8b4ec9d09d6e1bb',
}
POSTBUILD_NATIVE_SEALS_EXECUTION = 'local-de2abf21-7a23-4f75-9e08-c4281c67f7e3'
POSTBUILD_NATIVE_SEALS_CONTROL = {
    'sha': 'fb546887bedfcd80b20733fae6aeb1e004f4189c',
    'tree': '48330bff012ccd3a51f87cbc367db7aac8f03b01',
    'files_sha256': 'aa9796e1f06e876561329cf4f34bca69a0ff5032e160099cae64fd650eb2e088',
    'predecessor_sha256': 'ba4a4e04e2169d0a1a2a3daff799a1d121b7cf585485167985ae794665a1bb65',
    'predecessor_body_sha256': 'a8cbab9437b68647c0930e60c472586bb02db6a75fa43ae7f0f8f8968298fc86',
}
# These four published review logs are genuinely empty. Each complete controller
# map remains hash-bound; no empty source member or legacy relaxation is allowed.
POSTBUILD_SIGNING_EMPTY_LOGS = {
    'Tools/OriginalEditor/ApplicationRelease/SIGNING_SOURCE_REVIEW/actual-predecessor.stderr.log',
    'Tools/OriginalEditor/ApplicationRelease/SIGNING_SOURCE_REVIEW/actual-source.stderr.log',
    'Tools/OriginalEditor/ApplicationRelease/SIGNING_SOURCE_REVIEW/focused.stdout.log',
    'Tools/OriginalEditor/ApplicationRelease/SIGNING_SOURCE_REVIEW/inverse.stderr.log',
}
POSTBUILD_RUNNER = 'Tools/OriginalEditor/ApplicationRelease/run_application_debug_postbuild.py'
POSTBUILD_REEXPORT = {
    'status': 'EXACT_ORIGINAL_NATIVE02_EXPORT_BYTES',
    'original_manifest_sha256': '5ab1c74c68f91762f9c2f18daaf74c2d7871936e20e9c2d017d5574861e04f32',
    'files': 7949, 'bytes': 2117597575, 'new_framework_builds': 0,
}


def postbuild_json_digest(value):
    return hashlib.sha256(json.dumps(value, sort_keys=True, separators=(',', ':')).encode()).hexdigest()


def postbuild_path(value, label):
    require(isinstance(value, str) and Path(value).is_absolute()
            and '..' not in Path(value).parts and str(Path(value)) == value,
            'Noncanonical post-build path: ' + label)
    return Path(value)


def postbuild_time(value):
    try:
        result = datetime.fromisoformat(value)
    except (ValueError, TypeError):
        raise RuntimeError('Malformed post-build time')
    require(result.tzinfo is not None, 'Post-build time lacks an explicit timezone')
    return result


def validate_postbuild_predecessor(value):
    previous = value['predecessor']
    native_seals = value['controller']['sha'] == POSTBUILD_NATIVE_SEALS_CONTROL['sha']
    control = POSTBUILD_NATIVE_SEALS_CONTROL if native_seals else POSTBUILD_SIGNING_CONTROL
    prior_control = POSTBUILD_SIGNING_CONTROL if native_seals else POSTBUILD_CONTROL
    prior_execution = POSTBUILD_SIGNING_EXECUTION if native_seals else POSTBUILD_PREDECESSOR_EXECUTION
    filename = 'postbuild02-closed-inputs.json' if native_seals else 'postbuild01-closed-inputs.json'
    name = 'Tools/OriginalEditor/ApplicationRelease/' + filename
    require(type(previous) is dict
            and postbuild_json_digest(previous) == control['predecessor_body_sha256']
            and value['controller']['files'].get(name, {}).get('sha256')
                == control['predecessor_sha256'],
            'Post-build predecessor raw source or complete evidence body changed')
    require(previous['schema'] == 'otzaria.original-editor.closed-postbuild-predecessor/1'
            and previous['source_sha'] == value['source_sha']
            and previous['compiled_owner'] == value['compiled_owner']
            and previous['compiled_control'] == value['compiled_control']
            and previous['original_inputs_sha256'] == value['anchor_sha256']
            and previous['controller']['sha'] == prior_control['sha']
            and previous['controller']['tree'] == prior_control['tree']
            and postbuild_json_digest(previous['controller']['files']) == prior_control['files_sha256']
            and previous['controller']['root'] != value['controller']['root']
            and previous['execution_id'] == prior_execution
            and previous['execution_id'] != value['execution_id']
            and previous['status'] == 'FAIL'
            and previous['phase'] == 'CONTINUATION_ORIGINAL_COMPILED_OUTPUTS'
            and previous['error'] == ('Actual command failed: framework-signature-34' if native_seals
                                      else 'Aliased native source input')
            and previous['external_consumer_build'] == 'NOT_RUN'
            and previous['verified_runtime_observations'] == []
            and type(previous['new_framework_builds']) is int and previous['new_framework_builds'] == 0
            and previous['acceptance'] == 'PROVENANCE_ONLY_NOT_ACCEPTANCE',
            'Post-build predecessor changed its original owner, controller or failed outcome')
    prior = postbuild_path(previous['evidence_root'], 'predecessor evidence')
    require(previous['root'] == value['root'] and previous['work_root'] == value['work_root']
            and prior.parent == Path(value['root']) / 'build'
            and str(prior) not in (value['evidence_root'], value['work_root'],
                                   value['original_inputs']['original_evidence'])
            and previous['source_before_sha256'] == previous['source_after_sha256']
                == 'cf0e241d0721cf5c8ff1820729277834411dbb841f22c6a48302c802e5b94863'
            and len(previous['original_files']) == (3933 if native_seals else 2925)
            and len(previous['partial_export_files']) == (9477 if native_seals else 9475),
            'Post-build predecessor source, raw evidence or preserved partial export changed')
    delta = postbuild_time(value['started_at']) - datetime.fromisoformat('1970-01-01T00:00:00+00:00')
    started_ns = (delta.days * 86400 + delta.seconds) * 1000000000 + delta.microseconds * 1000
    require(started_ns >= previous['original_files'][str(prior / 'execution.json')]['mtime_ns'],
            'Post-build successor predates the closed predecessor execution')
    proof = {'execution_id': previous['execution_id'], 'controller_sha': previous['controller']['sha'],
            'raw_sha256': control['predecessor_sha256'],
            'body_sha256': control['predecessor_body_sha256'],
            'status': 'FAIL', 'original_failure_preserved': True,
            'new_framework_builds': 0, 'native_stageb_qualified': False}

    if native_seals:
        earlier = previous['previous_predecessor']
        earlier_name = 'Tools/OriginalEditor/ApplicationRelease/postbuild01-closed-inputs.json'
        require(postbuild_json_digest(earlier) == POSTBUILD_SIGNING_CONTROL['predecessor_body_sha256']
                and value['controller']['files'][earlier_name]['sha256']
                    == POSTBUILD_SIGNING_CONTROL['predecessor_sha256']
                and earlier['controller']['sha'] == POSTBUILD_CONTROL['sha']
                and earlier['execution_id'] == POSTBUILD_PREDECESSOR_EXECUTION
                and earlier['execution_id'] not in (value['execution_id'], previous['execution_id'])
                and earlier['compiled_owner'] == value['compiled_owner']
                and earlier['compiled_control'] == value['compiled_control']
                and earlier['root'] == value['root'] and earlier['work_root'] == value['work_root']
                and earlier['evidence_root'] not in (value['evidence_root'], previous['evidence_root'])
                and earlier['status'] == 'FAIL'
                and earlier['external_consumer_build'] == 'NOT_RUN'
                and earlier['verified_runtime_observations'] == [],
                'Native-seal continuation lost or replaced its earlier closed failure')
        proof['earlier_predecessor_provenance'] = {
            'execution_id': earlier['execution_id'], 'controller_sha': earlier['controller']['sha'],
            'raw_sha256': POSTBUILD_SIGNING_CONTROL['predecessor_sha256'],
            'body_sha256': POSTBUILD_SIGNING_CONTROL['predecessor_body_sha256'],
            'status': 'FAIL', 'original_failure_preserved': True,
            'new_framework_builds': 0, 'native_stageb_qualified': False}
    return proof


def validate_fresh_postbuild_predecessor(value):
    previous = value['predecessor']
    control = FRESH_POSTBUILD_SECOND_CONTROL
    require(type(previous) is dict
            and value['predecessor_anchor_sha256'] == control['predecessor_sha256']
            and postbuild_json_digest(previous) == control['predecessor_body_sha256']
            and value['controller']['files'][FRESH_POSTBUILD_PREDECESSOR]['sha256']
                == control['predecessor_sha256'],
            'Fresh successor lost the exact closed predecessor anchor')
    require(previous['schema'] == 'otzaria.original-editor.fresh05-closed-postbuild-inputs/1'
            and previous['execution_id'] == FRESH_POSTBUILD_FIRST_EXECUTION
            and previous['execution_id'] != value['execution_id']
            and previous['compiled_owner'] == value['compiled_owner']
            and previous['compiled_control'] == value['compiled_control']
            and previous['controller']['sha'] == FRESH_POSTBUILD_CONTROL['sha']
            and previous['controller']['tree'] == FRESH_POSTBUILD_CONTROL['tree']
            and postbuild_json_digest(previous['controller']['files'])
                == FRESH_POSTBUILD_CONTROL['files_sha256']
            and previous['source_sha'] == ARCHIVED_APPLICATION_SOURCE
            and previous['work_root'] == value['work_root']
            and previous['original_anchor_sha256'] == value['anchor_sha256']
            and type(previous['new_framework_builds']) is int and previous['new_framework_builds'] == 0
            and previous['qualification_transferred'] is False
            and len(previous['original_files']) == 14 and len(previous['partial_export_files']) == 9475,
            'Fresh successor changed the failed predecessor compiler, source or partial export')
    root = postbuild_path(value['root'], 'fresh source')
    evidence = postbuild_path(previous['evidence_root'], 'fresh predecessor evidence')
    require(evidence.parent == root / 'build'
            and str(evidence) not in (value['evidence_root'], value['work_root'],
                value['original_inputs']['original_evidence'])
            and previous['descriptor'] == str(evidence / 'postbuild-execution.json')
            and previous['descriptor_sha256']
                == '82701faba39324d521d85facaefb90d6c56733228692991313fe66032d13886c'
            and previous['partial_export_manifest_path']
                == str(evidence / 'framework-distribution-after-failed-native-Python-signing.json')
            and previous['preserved_export']
                == str(Path(value['work_root']) / 'distribution-fresh05-postbuild01-partial-preserved')
            and postbuild_time(value['started_at']) >= postbuild_time(previous['observed_at']),
            'Fresh successor borrowed or predates its retained failed predecessor')
    return {'execution_id': previous['execution_id'],
            'controller_sha': previous['controller']['sha'],
            'raw_sha256': control['predecessor_sha256'],
            'body_sha256': control['predecessor_body_sha256'],
            'status': 'FAIL', 'original_failure_preserved': True,
            'new_framework_builds': 0, 'native_stageb_qualified': False}


def validate_fresh_postbuild_execution(value, before, compiled):
    keys = {'schema', 'execution_id', 'source_sha', 'source_tree', 'compiled_owner',
            'compiled_control', 'controller', 'anchor_sha256', 'original_inputs',
            'root', 'evidence_root', 'work_root', 'host', 'argv', 'started_at',
            'acceptance', 'new_framework_builds', 'original_failed_execution_preserved'}
    require(type(value) is dict and type(value.get('controller')) is dict,
            'Fresh post-build provenance lacks its explicit controller')
    successor = value['controller'].get('sha') == FRESH_POSTBUILD_SECOND_CONTROL['sha']
    if successor:
        keys |= {'predecessor', 'predecessor_anchor_sha256'}
    require(set(value) == keys
            and value['schema'] == FRESH_POSTBUILD_SCHEMA
            and value['source_sha'] == before.get('head_sha') == ARCHIVED_APPLICATION_SOURCE
            and value['acceptance'] == 'PROVENANCE_ONLY_NOT_ACCEPTANCE'
            and type(value['new_framework_builds']) is int and value['new_framework_builds'] == 0
            and value['original_failed_execution_preserved'] is True,
            'Fresh post-build provenance is incomplete or claims a new framework build')
    identity = before.get('execution_identity', {})
    descriptor = identity.get('local_execution', {})
    require(value['compiled_owner'] == identity
            and identity.get('producer_kind') == 'local-mac'
            and identity.get('source_sha') == ARCHIVED_APPLICATION_SOURCE
            and identity.get('run_id') == FRESH_POSTBUILD_COMPILED_EXECUTION
            and identity.get('run_attempt') == '1'
            and identity.get('local_execution_sha256') == FRESH_POSTBUILD_LOCAL_EXECUTION_SHA256
            and hashlib.sha256((json.dumps(descriptor, indent=2, sort_keys=True) + '\n').encode()).hexdigest()
                == FRESH_POSTBUILD_LOCAL_EXECUTION_SHA256
            and value['source_tree'] == descriptor.get('source_tree')
            and value['compiled_control'] == compiled
            and postbuild_json_digest(compiled) == FRESH_POSTBUILD_COMPILED_OBSERVATION_SHA256,
            'Fresh post-build execution replaced its actual compiler source, owner or controller')
    execution = value['execution_id']
    require(isinstance(execution, str)
            and re.fullmatch(r'local-[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}', execution)
            and str(uuid.UUID(execution[6:])) == execution[6:]
            and execution == (FRESH_POSTBUILD_SECOND_EXECUTION if successor else FRESH_POSTBUILD_FIRST_EXECUTION)
            and execution not in {identity['run_id'], POSTBUILD_COMPILED_EXECUTION,
                POSTBUILD_SIGNING_EXECUTION, POSTBUILD_PREDECESSOR_EXECUTION, POSTBUILD_NATIVE_SEALS_EXECUTION},
            'Fresh post-build continuation requires its own canonical execution UUID')
    controller = value['controller']
    control = FRESH_POSTBUILD_SECOND_CONTROL if successor else FRESH_POSTBUILD_CONTROL
    require(type(controller) is dict and set(controller) == {'sha', 'tree', 'root', 'files'}
            and controller['sha'] == control['sha'] and controller['tree'] == control['tree'],
            'Unreviewed fresh post-build controller Git identity')
    control_root = postbuild_path(controller['root'], 'fresh controller')
    files = controller['files']
    require(type(files) is dict and len(files) == (119 if successor else 117), 'Incomplete fresh post-build controller file map')
    for name, row in files.items():
        require(isinstance(name, str) and name.startswith('Tools/OriginalEditor/ApplicationRelease/')
                and str(Path(name)) == name and '..' not in Path(name).parts
                and type(row) is dict and set(row) == {'bytes', 'sha256'}
                and type(row['bytes']) is int
                and (row['bytes'] > 0 or (name in POSTBUILD_SIGNING_EMPTY_LOGS and row['bytes'] == 0
                    and row['sha256'] == 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855'))
                and isinstance(row['sha256'], str) and re.fullmatch(r'[a-f0-9]{64}', row['sha256']),
                'Malformed fresh post-build controller source member')
    require(postbuild_json_digest(files) == control['files_sha256']
            and FRESH_POSTBUILD_RUNNER in files and FRESH_POSTBUILD_ANCHOR in files
            and files[FRESH_POSTBUILD_ANCHOR]['sha256'] == FRESH_POSTBUILD_CONTROL['anchor_sha256']
            and (not successor or FRESH_POSTBUILD_PREDECESSOR in files),
            'Fresh post-build controller source or anchor closure changed')
    anchor = value['original_inputs']
    require(type(anchor) is dict and value['anchor_sha256'] == FRESH_POSTBUILD_CONTROL['anchor_sha256']
            and postbuild_json_digest(anchor) == FRESH_POSTBUILD_CONTROL['anchor_body_sha256']
            and anchor['schema'] == 'otzaria.original-editor.fresh05-postbuild-inputs/1'
            and anchor['compiled_execution_identity'] == identity
            and anchor['compiled_control_sha'] == FRESH_DEBUG_CONTROL['sha']
            and anchor['original_status'] == 'FAIL'
            and type(anchor['framework_build_returncode']) is int and anchor['framework_build_returncode'] == 0
            and anchor['compiler_inputs_recreated'] is False and anchor['qualification_transferred'] is False
            and len(anchor['compiler_graph_inputs']) == 12,
            'Fresh post-build original failed compiler evidence or physical input anchor changed')
    root = postbuild_path(value['root'], 'fresh source')
    evidence = postbuild_path(value['evidence_root'], 'fresh evidence')
    work = postbuild_path(value['work_root'], 'fresh work')
    origin = postbuild_path(anchor['original_evidence'], 'fresh original evidence')
    require(str(root) == descriptor.get('root')
            and str(work) == descriptor.get('work_root') == anchor['original_work']
            and str(origin) == descriptor.get('evidence_root')
            and evidence.parent == root / 'build' and evidence not in (origin, work)
            and control_root not in (root, Path(compiled['controller']['root']))
            and value['host'] == descriptor.get('host')
            and value['host'].get('system') == 'Darwin'
            and value['host'].get('architecture') == 'arm64',
            'Fresh post-build provenance borrowed another source, host or evidence directory')
    require(postbuild_time(value['started_at']) >= postbuild_time(anchor['observed_at']),
            'Fresh post-build execution predates its actual compiler input anchor')
    argv = value['argv']
    require(type(argv) is list and len(argv) == 19 and all(isinstance(x, str) for x in argv)
            and Path(argv[0]).is_absolute() and Path(argv[0]).name in {'Python', 'python3', 'python3.12'}
            and argv[1:3] == ['-B', str(control_root / FRESH_POSTBUILD_RUNNER)],
            'Fresh post-build actual interpreter or runner invocation changed')
    names = argv[3::2]
    require(len(names) == len(set(names)), 'Duplicate fresh post-build argument')
    expected = {'--root': str(root), '--evidence': str(evidence), '--work': str(work),
                '--build-evidence': str(origin), '--control-root': str(control_root),
                '--compiled-control-root': compiled['controller']['root'],
                '--import-abi-receipt': str(origin / 'original-native-adoption.json'),
                '--import-abi-sha256': anchor['original_files'][str(origin / 'original-native-adoption.json')]['sha256']}
    require(dict(zip(names, argv[4::2])) == expected,
            'Fresh post-build invocation changed its original source, ABI or execution inputs')
    proof = {'controller_sha': controller['sha'], 'controller_tree': controller['tree'],
            'file_map_sha256': control['files_sha256'], 'files': len(files),
            'execution_id': execution, 'compiled_execution_id': identity['run_id'],
            'compiled_control_sha': FRESH_DEBUG_CONTROL['sha'],
            'anchor_sha256': value['anchor_sha256'], 'original_failure_preserved': True,
            'new_framework_builds': 0, 'native_stageb_qualified': False,
            'scope': 'EXACT_FRESH_POSTBUILD_EXECUTION_PROVENANCE_ONLY'}

    if successor:
        proof['predecessor_provenance'] = validate_fresh_postbuild_predecessor(value)
    return proof


def validate_postbuild_execution(value, before, compiled):
    if type(value) is dict and value.get('schema') == FRESH_POSTBUILD_SCHEMA:
        return validate_fresh_postbuild_execution(value, before, compiled)
    keys = {'schema', 'execution_id', 'source_sha', 'source_tree', 'compiled_owner',
            'compiled_control', 'controller', 'anchor_sha256', 'original_inputs',
            'root', 'evidence_root', 'work_root', 'host', 'argv', 'started_at',
            'acceptance', 'new_framework_builds', 'original_failed_execution_preserved'}
    require(type(value) is dict and type(value.get('controller')) is dict,
            'Post-build provenance lacks its explicit controller')
    signing = value['controller'].get('sha') == POSTBUILD_SIGNING_CONTROL['sha']
    native_seals = value['controller'].get('sha') == POSTBUILD_NATIVE_SEALS_CONTROL['sha']
    control = (POSTBUILD_NATIVE_SEALS_CONTROL if native_seals else
               POSTBUILD_SIGNING_CONTROL if signing else POSTBUILD_CONTROL)
    if signing or native_seals:
        keys.add('predecessor')
    require(set(value) == keys and value['schema'] == POSTBUILD_SCHEMA
            and value['source_sha'] == before.get('head_sha') == ARCHIVED_APPLICATION_SOURCE
            and value['acceptance'] == 'PROVENANCE_ONLY_NOT_ACCEPTANCE'
            and type(value['new_framework_builds']) is int and value['new_framework_builds'] == 0
            and value['original_failed_execution_preserved'] is True,
            'Post-build provenance is incomplete or claims a new framework build')
    identity = before.get('execution_identity', {})
    descriptor = identity.get('local_execution', {})
    require(value['compiled_owner'] == identity
            and identity.get('producer_kind') == 'local-mac'
            and identity.get('source_sha') == ARCHIVED_APPLICATION_SOURCE
            and identity.get('run_id') == POSTBUILD_COMPILED_EXECUTION
            and identity.get('run_attempt') == '1'
            and identity.get('local_execution_sha256') == POSTBUILD_LOCAL_EXECUTION_SHA256
            and hashlib.sha256((json.dumps(descriptor, indent=2, sort_keys=True) + '\n').encode()).hexdigest()
                == POSTBUILD_LOCAL_EXECUTION_SHA256
            and value['source_tree'] == descriptor.get('source_tree')
            and value['compiled_control'] == compiled
            and postbuild_json_digest(compiled) == POSTBUILD_COMPILED_OBSERVATION_SHA256,
            'Post-build execution cannot replace the original compiler source, owner or controller')
    execution = value['execution_id']
    require(isinstance(execution, str)
            and re.fullmatch(r'local-[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}', execution)
            and str(uuid.UUID(execution[6:])) == execution[6:]
            and execution != identity['run_id']
            and ((native_seals and execution == POSTBUILD_NATIVE_SEALS_EXECUTION)
                 or (signing and execution == POSTBUILD_SIGNING_EXECUTION)
                 or (not signing and not native_seals
                     and execution not in {POSTBUILD_SIGNING_EXECUTION, POSTBUILD_NATIVE_SEALS_EXECUTION})),
            'Post-build continuation must have its own canonical execution UUID')
    controller = value['controller']
    require(type(controller) is dict and set(controller) == {'sha', 'tree', 'root', 'files'}
            and controller['sha'] == control['sha']
            and controller['tree'] == control['tree'],
            'Unreviewed post-build controller Git identity')
    control_root = postbuild_path(controller['root'], 'controller')
    files = controller['files']
    require(type(files) is dict and len(files) == (90 if native_seals else 75 if signing else 56),
            'Incomplete post-build controller file map')
    for name, row in files.items():
        require(isinstance(name, str) and name.startswith('Tools/OriginalEditor/ApplicationRelease/')
                and str(Path(name)) == name and '..' not in Path(name).parts
                and type(row) is dict and set(row) == {'bytes', 'sha256'}
                and type(row['bytes']) is int
                and (row['bytes'] > 0 or ((signing or native_seals) and name in POSTBUILD_SIGNING_EMPTY_LOGS
                    and row['bytes'] == 0
                    and row['sha256'] == 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855'))
                and isinstance(row['sha256'], str) and re.fullmatch(r'[a-f0-9]{64}', row['sha256']),
                'Malformed post-build controller source member')
    require(postbuild_json_digest(files) == control['files_sha256']
            and POSTBUILD_RUNNER in files, 'Post-build controller source closure changed')
    anchor = value['original_inputs']
    require(type(anchor) is dict and value['anchor_sha256'] == POSTBUILD_CONTROL['anchor_sha256']
            and postbuild_json_digest(anchor) == POSTBUILD_CONTROL['anchor_body_sha256'],
            'Post-build original compiler evidence anchor changed')
    root = postbuild_path(value['root'], 'source')
    evidence = postbuild_path(value['evidence_root'], 'evidence')
    work = postbuild_path(value['work_root'], 'work')
    origin = postbuild_path(anchor['original_evidence'], 'original evidence')
    require(str(root) == descriptor.get('root')
            and str(work) == descriptor.get('work_root') == anchor['original_work']
            and str(origin) == descriptor.get('evidence_root')
            and evidence.parent == root / 'build'
            and evidence not in (origin, work)
            and control_root not in (root, Path(compiled['controller']['root']))
            and value['host'] == descriptor.get('host')
            and value['host'].get('system') == 'Darwin'
            and value['host'].get('architecture') == 'arm64',
            'Post-build provenance borrowed another source, host or evidence directory')
    require(postbuild_time(value['started_at']) >= postbuild_time(anchor['observedUTC']),
            'Post-build execution predates its original compiler input anchor')
    argv = value['argv']
    require(type(argv) is list and len(argv) == 19 and all(isinstance(x, str) for x in argv)
            and Path(argv[0]).is_absolute() and Path(argv[0]).name in {'Python', 'python3', 'python3.12'}
            and argv[1:3] == ['-B', str(control_root / POSTBUILD_RUNNER)],
            'Post-build actual interpreter or runner invocation changed')
    names = argv[3::2]
    require(len(names) == len(set(names)), 'Duplicate post-build argument')
    expected = {'--root': str(root), '--evidence': str(evidence), '--work': str(work),
                '--build-evidence': str(origin), '--control-root': str(control_root),
                '--compiled-control-root': compiled['controller']['root'],
                '--import-abi-receipt': str(origin / 'original-native-adoption.json'),
                '--import-abi-sha256': anchor['original_files'][str(origin / 'original-native-adoption.json')]['sha256']}
    require(dict(zip(names, argv[4::2])) == expected,
            'Post-build invocation changed its original source, ABI or execution inputs')
    predecessor = validate_postbuild_predecessor(value) if signing or native_seals else None
    proof = {'controller_sha': controller['sha'], 'controller_tree': controller['tree'],
            'file_map_sha256': control['files_sha256'], 'files': len(files),
            'execution_id': execution, 'compiled_execution_id': identity['run_id'],
            'compiled_control_sha': EXTERNAL_DEBUG_CONTROL['sha'],
            'anchor_sha256': value['anchor_sha256'], 'original_failure_preserved': True,
            'new_framework_builds': 0, 'native_stageb_qualified': False,
            'scope': 'EXACT_POSTBUILD_EXECUTION_PROVENANCE_ONLY'}
    if predecessor is not None:
        proof['predecessor_provenance'] = predecessor
    return proof


def validate_debug_control_binding(config, qualification, before):
    require('debug_execution_control' not in config and 'debug_execution_control' not in qualification,
            'Release Debug-owner transport cannot replace the direct Debug controller binding')
    fields = {'control_sha', 'execution_control'}
    post = 'postbuild_execution'
    has_post = post in config or post in qualification
    needs_post = before.get('execution_identity', {}).get('run_id') in (
        POSTBUILD_COMPILED_EXECUTION, FRESH_POSTBUILD_COMPILED_EXECUTION)
    if not (fields & set(config) or fields & set(qualification) or has_post or needs_post) and config.get('abi_provenance') != ARCHIVED_APPLICATION_SCHEMA:
        return None
    require(fields <= set(config) and fields <= set(qualification)
            and config.get('abi_provenance') == ARCHIVED_APPLICATION_SCHEMA
            and config.get('source_sha') == ARCHIVED_APPLICATION_SOURCE
            and config.get('configuration') == 'Debug' and config.get('platform') == 'iphonesimulator'
            and config['control_sha'] == qualification['control_sha']
            and config['execution_control'] == qualification['execution_control'],
            'Debug qualification and explicit external controller binding differ')
    proof = validate_external_debug_control(config['execution_control'], config['control_sha'], before)
    if has_post or needs_post:
        require(post in config and post in qualification and config[post] == qualification[post],
                'Original failed compiler owner requires its exact post-build continuation')
        continuation = validate_postbuild_execution(config[post], before, config['execution_control'])
        require(type(qualification.get('current_framework_builds')) is int
                and qualification['current_framework_builds'] == 0
                and qualification.get('original_framework_build_origin')
                    == config[post]['original_inputs']['original_evidence']
                and qualification.get('original_framework_build_control') == config['execution_control']
                and qualification.get('original_framework_reexport') == (
                    FRESH_POSTBUILD_REEXPORT if config[post]['schema'] == FRESH_POSTBUILD_SCHEMA else POSTBUILD_REEXPORT)
                and all(type(qualification['original_framework_reexport'][key]) is int
                        for key in ('files', 'bytes', 'new_framework_builds'))
                and postbuild_time(qualification.get('finished_at')) >= postbuild_time(config[post]['started_at']),
                'Post-build qualification relabelled its compiler, re-export or execution interval')
        proof = {**proof, 'postbuild_provenance': continuation}
    return proof


def validate_release_debug_control_binding(config, qualification, before):
    require('execution_control' not in config
            and 'postbuild_execution' not in config and 'postbuild_execution' not in qualification,
            'Direct Debug/post-build control cannot be used as the Release controller')
    name = 'debug_execution_control'
    if (name not in config and name not in qualification
            and before.get('execution_identity', {}).get('run_id') not in (
                POSTBUILD_COMPILED_EXECUTION, FRESH_POSTBUILD_COMPILED_EXECUTION)
            and config.get('abi_provenance') != ARCHIVED_APPLICATION_SCHEMA):
        return None
    require(name in config and name in qualification
            and config.get('abi_provenance') == ARCHIVED_APPLICATION_SCHEMA
            and config.get('source_sha') == ARCHIVED_APPLICATION_SOURCE
            and config[name] == qualification[name]
            and config.get('control_sha') == qualification.get('control_sha'),
            'Release lost the original Debug controller observation')
    value, identity = config[name], before.get('execution_identity', {})
    post = 'postbuild_execution'
    needs_post = identity.get('run_id') in (POSTBUILD_COMPILED_EXECUTION, FRESH_POSTBUILD_COMPILED_EXECUTION)
    expected = {'source_sha', 'run_id', 'run_attempt', 'local_execution_sha256', 'observation'}
    if type(value) is dict and (post in value or needs_post):
        expected.add(post)
    require(type(value) is dict and set(value) == expected
            and value['source_sha'] == ARCHIVED_APPLICATION_SOURCE == before.get('head_sha')
            and value['run_id'] == identity.get('run_id')
            and value['run_attempt'] == identity.get('run_attempt') == '1'
            and value['local_execution_sha256'] == identity.get('local_execution_sha256')
            and config['run_id'] != value['run_id']
            and config['local_execution_sha256'] != value['local_execution_sha256'],
            'Release cannot replace the actual Debug source or execution owner')
    observation = value['observation']
    control = (FRESH_DEBUG_CONTROL if identity.get('run_id') == FRESH_POSTBUILD_COMPILED_EXECUTION
               else EXTERNAL_DEBUG_CONTROL)
    proof = validate_external_debug_control(observation, control['sha'], before)
    if post in value:
        continuation = validate_postbuild_execution(value[post], before, observation)
        owners = {value[post]['execution_id']}
        if 'predecessor_provenance' in continuation:
            previous = continuation['predecessor_provenance']
            owners.add(previous['execution_id'])
            if 'earlier_predecessor_provenance' in previous:
                owners.add(previous['earlier_predecessor_provenance']['execution_id'])
        require(config['run_id'] not in owners,
                'Release compiler cannot borrow the post-build continuation UUID')
        proof = {**proof, 'postbuild_provenance': continuation}
    return {**proof, 'debug_execution_id': value['run_id'],
            'debug_local_execution_sha256': value['local_execution_sha256']}


def validate_configuration(config):
    require(config.get('schema') == 3 and config.get('producer_kind') == 'local-mac'
            and config.get('repository') == REPOSITORY,
            'Local SDK requires the complete shared-runtime contract')
    require('debug_execution_control' not in config,
            'Release Debug-owner transport is not a Debug configuration')
    execution = config.get('run_id', '')
    require(isinstance(execution, str) and execution.startswith('local-')
            and str(uuid.UUID(execution[6:])) == execution[6:]
            and type(config.get('run_attempt')) is int and config['run_attempt'] == 1,
            'Local SDK execution must have its own canonical UUID')
    require(not ({'artifact_id', 'job_id', 'repository_id', 'workflow_path',
                  'framework_artifact', 'evidence_artifact', 'runtime_qualification_producer'} & set(config)),
            'Local provenance must not borrow GitHub run or artifact identities')
    require(re.fullmatch(r'[0-9a-f]{40}', config.get('source_sha', ''))
            and type(config.get('archive_bytes')) is int and config['archive_bytes'] > 0,
            'Local SDK source/archive identity is incomplete')
    for name in ('archive_sha256', 'distribution_manifest_sha256', 'qualification_sha256',
                 'original_source_sha256', 'hanlin_source_sha256', 'local_execution_sha256'):
        require(re.fullmatch(r'[0-9a-f]{64}', config.get(name, '')), 'Missing local SDK digest: ' + name)
    rows = config.get('local_receipts', {})
    provenance = config.get('abi_provenance')
    require(provenance in (None, DONOR_SCHEMA, FRESH_SCHEMA, saved_body_abi.SCHEMA, ARCHIVED_APPLICATION_SCHEMA),
            'Unsupported local ABI provenance route')
    require(provenance == DONOR_SCHEMA or 'abi_donor_source_sha' not in config,
            'A native donor identity requires the explicit donor provenance route')
    scope = donor_policy_scope(config.get('abi_donor_source_sha')) if provenance == DONOR_SCHEMA else None
    roles = ROLES | (DONOR_ROLES | scope['extra_roles'] if scope else
                     FRESH_ROLES if provenance == FRESH_SCHEMA else
                     ARCHIVED_APPLICATION_ROLES if provenance == ARCHIVED_APPLICATION_SCHEMA else set())
    if provenance == ARCHIVED_APPLICATION_SCHEMA:
        require(config.get('configuration') == 'Debug' and config.get('platform') == 'iphonesimulator',
                'Archived application Debug route cannot admit a Release variant')
    require(set(rows) == roles, 'Local SDK source/ABI evidence closure is incomplete')
    for role, row in rows.items():
        require(set(row) == {'path', 'bytes', 'sha256'} and type(row['bytes']) is int and row['bytes'] > 0
                and re.fullmatch(r'[0-9a-f]{64}', row['sha256'])
                and isinstance(row['path'], str) and row['path'].startswith('build/'),
                'Malformed local source/ABI receipt: ' + role)
    require(rows['execution']['sha256'] == config['local_execution_sha256'],
            'Local execution descriptor aliases disagree')
    fields = {'control_sha', 'execution_control'}
    if fields & set(config) or 'postbuild_execution' in config:
        require(fields <= set(config)
                and config.get('abi_provenance') == ARCHIVED_APPLICATION_SCHEMA
                and config.get('source_sha') == ARCHIVED_APPLICATION_SOURCE
                and config.get('control_sha') in (EXTERNAL_DEBUG_CONTROL['sha'], FRESH_DEBUG_CONTROL['sha']),
                'Incomplete or unreviewed explicit Debug controller configuration')


def read_receipts(root, config, api):
    validate_configuration(config)
    values = {}
    for role, row in config['local_receipts'].items():
        path = api['owned_path'](root, row['path'], build=True)
        require(path.is_file() and not path.is_symlink() and path.stat().st_size == row['bytes']
                and api['digest'](path) == row['sha256'], 'Local SDK receipt bytes differ: ' + role)
        values[role] = api['read_json'](path)
    return values


def validate_abi_adapter(abi, heart, source_sha):
    """Keep the new audited compiler adapter explicit in downstream provenance."""
    schema = abi.get('schema')
    if schema == 'otzaria.original-import-local-sdk-input/1':
        require('pinned_wrapper' not in abi and 'pinned_wrapper' not in heart,
                'Historical ABI provenance cannot silently admit a wrapper adapter')
        return
    require(schema in ('otzaria.original-import-local-sdk-input/2', FRESH_SCHEMA)
            and heart.get('schema') == schema, 'Unsupported original Import ABI schema')
    reference, proof = abi.get('pinned_wrapper', {}), heart.get('pinned_wrapper', {})
    require(set(reference) == {'path', 'bytes', 'sha256'}
            and reference['path'] == 'pinned-wrapper/RESULT.json'
            and type(reference['bytes']) is int and reference['bytes'] > 0
            and re.fullmatch(r'[a-f0-9]{64}', reference['sha256'])
            and proof.get('schema') == 'otzaria.gomobile-pinned-wrapper-observation/1'
            and proof.get('status') == 'THREE_ACTUAL_PINNED_WRAPPERS_PASS'
            and proof.get('control_sha') == source_sha
            and proof.get('receipt_sha256') == reference['sha256']
            and proof.get('targets') == ['ios-arm64', 'iossimulator-arm64', 'iossimulator-amd64']
            and proof.get('original_go_sum_preserved') is True
            and proof.get('all_targets_admitted_before_compile') is True
            and proof.get('original_gomobile_modified') is False
            and proof.get('rejected_archives_reused') is False,
            'Qualified SDK omits the exact complete pinned-wrapper ABI proof')


def validate_public_contract(config, source_before, api):
    contract = config.get('public_host_contract_sha256')
    reviewed = api['REVIEWED_PUBLIC_HOST_CONTRACTS']
    if contract is None:
        require(source_before.get('public_host_contract_sha256') not in reviewed,
                'Local annotation source requires its exact committed public contract')
        return None
    require(contract in reviewed and source_before.get('public_host_contract_sha256') == contract,
            'Public contract differs from the actual producer source observation')
    return contract


def validate_donor_abi(values, config, heart, before):
    """Transport the original ABI chain without assigning it the new SDK identity."""
    reference, policy = values['abi'], values['abi_donor_policy']
    rows = config['local_receipts']
    scope = donor_policy_scope(config.get('abi_donor_source_sha'))
    donor_source = scope['source']
    fresh_donor = donor_source == FILES_DONOR_SOURCE
    require(set(reference) == {'schema', 'status', 'consumer_source_sha',
                'consumer_local_execution_sha256', 'policy_sha256', 'donor_root',
                'new_sdk_acceptance_granted'}
            and reference.get('schema') == DONOR_SCHEMA
            and reference.get('status') == 'EVIDENCE_REFERENCE_ONLY_REQUIRES_VERIFICATION'
            and reference.get('consumer_source_sha') == config['source_sha']
            and reference.get('consumer_local_execution_sha256') == config['local_execution_sha256']
            and reference.get('policy_sha256') == rows['abi_donor_policy']['sha256']
            and reference.get('new_sdk_acceptance_granted') is False,
            'Donor reference was relabelled or belongs to another SDK execution')
    donor_root = reference.get('donor_root', '')
    require(isinstance(donor_root, str) and Path(donor_root).is_absolute()
            and '..' not in Path(donor_root).parts,
            'Original donor path is not an absolute provenance identity')
    policy_receipts = policy.get('receipts', {})
    policy_fields = {'schema', 'source_sha', 'unchanged_git_inputs', 'receipts',
                     'native_tests_rerun', 'new_sdk_acceptance_granted'}
    if fresh_donor:
        policy_fields.add('reason')
        require(config.get('public_host_contract_sha256') == FILES_MINIAPPS_CONTRACT
                and rows['abi_donor_policy']['sha256'] == FILES_DONOR_POLICY_SHA256
                and before.get('source_inputs', {}).get(FILES_DONOR_VERIFIER, {}).get('sha256')
                    == FILES_DONOR_VERIFIER_SHA256,
                'Fresh donor requires its exact reviewed policy, verifier and complete files contract')
    require(set(policy) == policy_fields
            and policy.get('schema') == scope['schema']
            and policy.get('source_sha') == donor_source
            and set(policy.get('unchanged_git_inputs', {})) == scope['inputs']
            and all(re.fullmatch(r'[0-9a-f]{40}', value)
                    for value in policy['unchanged_git_inputs'].values())
            and set(policy_receipts) == {'execution', 'source_before', 'abi', 'debug_qualification'}
            and policy.get('native_tests_rerun') is False
            and policy.get('new_sdk_acceptance_granted') is False
            and before.get('source_inputs', {}).get(scope['path'], {}).get('sha256')
                == rows['abi_donor_policy']['sha256'],
            'Original native ABI donor policy is not bound to the current source')
    for role, row in policy_receipts.items():
        require(set(row) == ({'path', 'sha256', 'bytes'} if fresh_donor else {'path', 'sha256'})
                and isinstance(row['path'], str)
                and row['path'].startswith('build/') and '..' not in Path(row['path']).parts
                and row['sha256'] == rows['abi_donor_' + role]['sha256']
                and (not fresh_donor or row['bytes'] == rows['abi_donor_' + role]['bytes']),
                'Original donor receipt differs from the committed policy: ' + role)

    donor_execution = values['abi_donor_execution']
    donor_before = values['abi_donor_source_before']
    donor_abi = values['abi_donor_abi']
    donor_qualification = values['abi_donor_debug_qualification']
    donor_identity = donor_before.get('execution_identity', {})
    donor_run = donor_execution.get('execution_id', '')
    require(donor_execution.get('schema') == 'otzaria.original-editor.local-execution/1'
            and donor_execution.get('repository') == REPOSITORY
            and donor_execution.get('source_sha') == donor_source
            and donor_execution.get('root') == donor_root
            and donor_execution.get('head_branch') == scope['donor_branch']
            and isinstance(donor_run, str) and donor_run.startswith('local-')
            and str(uuid.UUID(donor_run[6:])) == donor_run[6:]
            and donor_execution.get('host', {}).get('system') == 'Darwin'
            and donor_execution.get('host', {}).get('architecture') == 'arm64'
            and donor_execution.get('acceptance') == 'PROVENANCE_ONLY_NOT_ACCEPTANCE'
            and donor_identity == donor_qualification.get('execution_identity')
            and donor_identity.get('producer_kind') == 'local-mac'
            and donor_identity.get('source_sha') == donor_source
            and donor_identity.get('run_id') == donor_run and donor_identity.get('run_attempt') == '1'
            and donor_identity.get('local_execution') == donor_execution
            and donor_identity.get('local_execution_sha256') == rows['abi_donor_execution']['sha256']
            and donor_before.get('head_sha') == donor_source
            and donor_before.get('status') == 'SOURCE_BOUND_FRAMEWORK_RUNTIME_NOT_RUN',
            'Original donor execution identity was replaced by the current SDK')
    installation = donor_qualification.get('heart', {})
    validate_abi_adapter(donor_abi, installation, donor_source)
    require(donor_qualification.get('status') == QUALIFIED
            and donor_qualification.get('phase') == 'COMPLETE'
            and donor_qualification.get('source_sha') == donor_source
            and donor_qualification.get('original_framework_build') == 'PASS'
            and donor_qualification.get('external_consumer_build') == 'PASS'
            and donor_abi.get('status') == 'PASS' and donor_abi.get('producer_kind') == 'local-mac'
            and donor_abi.get('sdk_source_sha') == donor_source
            and donor_abi.get('local_execution_sha256') == rows['abi_donor_execution']['sha256']
            and donor_abi.get('full_sdk_accepted') is False
            and donor_abi.get('editor_ui_accepted') is False
            and donor_abi.get('owned_command_groups_drained') is True
            and installation.get('status') == 'PASS'
            and installation.get('app_source_sha') == donor_source
            and installation.get('receipt_sha256') == rows['abi_donor_abi']['sha256']
            and installation.get('native_qualification') == donor_abi.get('native_qualification')
            and installation.get('native_qualification', {}).get('status') == 'PASS',
            'Original donor ABI installation or completed qualification differs')
    wrapper, wrapper_proof = values['abi_donor_pinned_wrapper'], installation['pinned_wrapper']
    wrapper_reference = donor_abi['pinned_wrapper']
    require(rows['abi_donor_pinned_wrapper']['sha256'] == wrapper_reference['sha256']
            and rows['abi_donor_pinned_wrapper']['bytes'] == wrapper_reference['bytes']
            and all(wrapper.get(key) == value for key, value in wrapper_proof.items()
                    if key not in {'receipt_sha256', 'targets'})
            and [row.get('target') for row in wrapper.get('targets', [])] == wrapper_proof['targets'],
            'Original pinned-wrapper receipt or three-target proof differs')

    fresh_proof = None
    if fresh_donor:
        # Validate the original schema3 receipts with their original owner.
        # Current framework execution is never substituted for native66/Swift.
        aliases = {role: 'abi_donor_' + role.removeprefix('abi_') for role in FRESH_ROLES}
        fresh_values = {role: values[donor_role] for role, donor_role in aliases.items()}
        fresh_values['abi'] = donor_abi
        fresh_rows = {role: rows[donor_role] for role, donor_role in aliases.items()}
        fresh_rows.update(abi=rows['abi_donor_abi'], source_before=rows['abi_donor_source_before'])
        fresh_config = {**config, 'abi_provenance': FRESH_SCHEMA, 'source_sha': donor_source,
                        'local_receipts': fresh_rows}
        fresh_proof = validate_fresh_abi(fresh_values, fresh_config, installation, donor_before)
        require(donor_qualification.get('shared_runtime_ownership', {}).get('status')
                    == 'PASS_OBSERVED_SINGLE_SHARED_IMPLEMENTATIONS'
                and {row.get('language') for row in donor_qualification.get('verified_runtime_observations', [])}
                    == {'en', 'he'}
                and len(donor_qualification.get('verified_runtime_observations', [])) == 2,
                'Fresh donor lost its original framework runtime and ownership qualification')

    reuse = heart.get('abi_reuse', {})
    require(heart.get('schema') == DONOR_SCHEMA and heart.get('status') == 'PASS'
            and heart.get('receipt_sha256') == rows['abi']['sha256']
            and heart.get('app_source_sha') == config['source_sha']
            and heart.get('producer_kind') == 'local-mac'
            and heart.get('original_abi_producer_identity') == donor_identity
            and reuse.get('status') == 'EXACT_NATIVE_INPUT_AND_ARTIFACT_EQUIVALENCE'
            and reuse.get('donor_source_sha') == donor_source
            and reuse.get('donor_root') == donor_root
            and reuse.get('donor_receipts') == policy_receipts
            and reuse.get('unchanged_git_inputs') == policy['unchanged_git_inputs']
            and reuse.get('original_abi_installation') == installation
            and reuse.get('native_tests_rerun') is False
            and reuse.get('new_sdk_acceptance_granted') is False
            and all(heart.get(key) == installation.get(key) for key in
                    ('lib_files', 'native_qualification', 'pinned_wrapper')),
            'Current SDK omits the exact original donor installation and reuse scope')
    for observation in (heart, installation):
        require(observation.get('generated_files_verified') == 733
                and observation.get('generated_files_written') == 0
                and observation.get('full_sdk_accepted') is False
                and observation.get('editor_ui_accepted') is False,
                'Donor provenance cannot grant new native, generator or editor acceptance')
    lib_files = installation.get('lib_files', [])
    require(len(lib_files) == 17 and len({row.get('path') for row in lib_files}) == 17
            and all(set(row) == {'path', 'bytes', 'sha256'}
                    and row['path'].startswith('Dependencies/Middleware/Lib.xcframework/')
                    and '..' not in Path(row['path']).parts
                    and type(row['bytes']) is int and row['bytes'] > 0
                    and re.fullmatch(r'[0-9a-f]{64}', row['sha256']) for row in lib_files),
            'Original installed Lib closure is incomplete')
    current_generated = before.get('generated_import_source', {})
    old_generated = donor_before.get('generated_import_source', {})
    generated_keys = ('generated_index_sha256', 'source_adoption_sha256', 'working_generated_files',
                      'committed_generated_blobs', 'postimage_source', 'preimage_source')
    require(all(key in current_generated and current_generated[key] == old_generated.get(key)
                for key in generated_keys)
            and current_generated.get('working_generated_files') == 733
            and current_generated.get('committed_generated_blobs') == 733,
            'The current 733 generated native sources differ from the original donor')
    continuation = current_generated.get('annotation_exchange', {})
    if fresh_donor:
        require(current_generated == old_generated
                and continuation.get('base_source') == DONOR_SOURCE
                and all(before.get('original_trees', {}).get(key)
                        == donor_before.get('original_trees', {}).get(key)
                        == policy['unchanged_git_inputs'][key]
                        for key in ('Anytype/Sources', 'Anytype/Resources', 'Modules')),
                'Fresh donor changed the original generated or application source scope')
    else:
        require(continuation.get('base_source') == donor_source
                and continuation.get('native_acceptance_reused_by_this_document') is False
                and continuation.get('sdk_compiler_and_runtime_acceptance') == 'NOT_GRANTED_BY_SOURCE_OBSERVATION'
                and all(before.get('original_trees', {}).get(key)
                        == continuation.get('reviewed_product_trees', {}).get(key)
                        for key in ('Anytype/Sources', 'Anytype/Resources', 'Modules'))
                and all(before.get('original_trees', {}).get(key) == policy['unchanged_git_inputs'][key]
                        for key in ('Anytype/Resources', 'Modules')),
                'Current Swift continuation exceeds its reviewed source scope')
    return {'schema': DONOR_SCHEMA, 'donor_source_sha': donor_source,
            'original_abi_producer_identity': donor_identity,
            'donor_receipts': policy_receipts,
            **({'original_fresh_abi_provenance': fresh_proof} if fresh_proof else {}),
            'native_tests_rerun': False,
            'new_sdk_acceptance_granted': False,
            'scope': 'EXACT_RETAINED_ORIGINAL_ABI_NOT_NEW_NATIVE_OR_EDITOR_ACCEPTANCE'}


def validate_provenance(root, config, qualification, api):
    values = read_receipts(root, config, api)
    contract = validate_public_contract(config, values['source_before'], api)
    execution = values['execution']
    donor_route = config.get('abi_provenance') == DONOR_SCHEMA
    fresh_route = config.get('abi_provenance') == FRESH_SCHEMA
    saved_body_route = config.get('abi_provenance') == saved_body_abi.SCHEMA
    archived_route = config.get('abi_provenance') == ARCHIVED_APPLICATION_SCHEMA
    require(not saved_body_route or contract == FILES_MINIAPPS_CONTRACT,
            'Saved-body ABI requires the exact complete files contract')
    require(not donor_route or contract in (MINIAPPS_CONTRACT, FILES_MINIAPPS_CONTRACT),
            'Donor reuse requires the reviewed complete MiniApps public contract')
    if archived_route:
        branch = ARCHIVED_APPLICATION_BRANCH
    elif saved_body_route:
        branch = saved_body_abi.BRANCH
    elif donor_route:
        branch = donor_policy_scope(config.get('abi_donor_source_sha'))['current_branch']
    elif fresh_route:
        # The independently rebuilt Collections13 SDK retains its own actual
        # production branch and all direct native ABI3 receipts.
        branch = ('codex/anytype-original-sdk-collections13-20261125'
                  if config['source_sha'] == '8ae85a6490c4fb763fcd01d5f93345f7e071db92'
                  else 'codex/anytype-original-miniapps-facade-20261125')
    else:
        branch = ('codex/otzaria-local-annotation-sdk-20261124' if contract
                  else 'codex/otzaria-sdk-mac-20261124')
    require(execution.get('schema') == 'otzaria.original-editor.local-execution/1'
            and execution.get('repository') == REPOSITORY
            and execution.get('execution_id') == config['run_id']
            and execution.get('source_sha') == config['source_sha']
            and re.fullmatch(r'[0-9a-f]{40}', execution.get('source_tree', ''))
            and execution.get('head_branch') == branch
            and execution.get('host', {}).get('system') == 'Darwin'
            and execution.get('host', {}).get('architecture') == 'arm64'
            and execution['host'].get('hostname')
            and execution.get('acceptance') == 'PROVENANCE_ONLY_NOT_ACCEPTANCE',
            'The actual dedicated-Mac producer identity differs')
    identity = qualification.get('execution_identity', {})
    require(identity.get('producer_kind') == 'local-mac'
            and identity.get('source_sha') == config['source_sha']
            and identity.get('run_id') == config['run_id'] and identity.get('run_attempt') == '1'
            and identity.get('local_execution_sha256') == config['local_execution_sha256']
            and identity.get('local_execution') == execution,
            'SDK qualification does not bind the real local producer')
    before, after, abi = values['source_before'], values['source_after'], values['abi']
    require(before == after and before.get('head_sha') == config['source_sha']
            and before.get('execution_identity') == identity
            and before.get('status') == 'SOURCE_BOUND_FRAMEWORK_RUNTIME_NOT_RUN',
            'Actual SDK source closure was not preserved through execution')
    donor_proof = fresh_proof = saved_body_proof = archived_proof = None
    require((abi.get('schema') == ARCHIVED_APPLICATION_SCHEMA) == archived_route,
            'Archived original ABI requires its explicit provenance route')
    require((abi.get('schema') == saved_body_abi.SCHEMA) == saved_body_route,
            'Saved-body ABI requires its explicit provenance route')
    require((abi.get('schema') == FRESH_SCHEMA) == fresh_route,
            'Fresh original ABI cannot silently use a historical provenance route')
    if archived_route:
        archived_proof = validate_archived_application_abi(values, config, qualification.get('heart', {}), before)
    elif saved_body_route:
        saved_body_proof = saved_body_abi.validate(
            config['source_sha'], config['native_source_tree'], abi,
            config['local_receipts']['abi']['sha256'], before, execution, qualification.get('heart', {}))
    elif donor_route:
        donor_proof = validate_donor_abi(values, config, qualification.get('heart', {}), before)
    else:
        validate_abi_adapter(abi, qualification.get('heart', {}), config['source_sha'])
        if fresh_route:
            fresh_proof = validate_fresh_abi(values, config, qualification.get('heart', {}), before)
        require(abi.get('status') == 'PASS' and abi.get('producer_kind') == 'local-mac'
                and abi.get('sdk_source_sha') == config['source_sha']
                and abi.get('local_execution_sha256') == config['local_execution_sha256']
                and abi.get('full_sdk_accepted') is False and abi.get('editor_ui_accepted') is False
                and abi.get('owned_command_groups_drained') is True
                and qualification.get('heart', {}).get('receipt_sha256') == config['local_receipts']['abi']['sha256']
                and qualification['heart'].get('native_qualification') == abi.get('native_qualification')
                and abi.get('native_qualification', {}).get('status') == 'PASS',
                'SDK does not consume the qualified original Import ABI')
    require(qualification.get('status') == QUALIFIED and qualification.get('phase') == 'COMPLETE'
            and qualification.get('original_framework_build') == 'PASS'
            and qualification.get('external_consumer_build') == 'PASS'
            and qualification.get('native_editor_ui_tests') == 0,
            'Local transport cannot qualify an unfinished framework or award editor UI credit')
    control_proof = validate_debug_control_binding(config, qualification, before)
    return {'producer_kind': 'local-mac', 'local_execution_sha256': config['local_execution_sha256'],
            'local_receipts': config['local_receipts'], 'native_stageb_qualified': False,
            'scope': 'EXACT_LOCAL_PRODUCER_SOURCE_AND_ABI_PROVENANCE_ONLY',
            **({'external_debug_controller_provenance': control_proof} if control_proof else {}),
            **({'abi_reuse': donor_proof} if donor_proof else {}),
            **({'fresh_abi_provenance': fresh_proof} if fresh_proof else {}),
            **({'saved_body_abi_provenance': saved_body_proof} if saved_body_proof else {}),
            **({'archived_native_component_provenance': archived_proof} if archived_proof else {}),
            **({'public_host_contract_sha256': contract} if contract else {})}


def restore_archive(root, config, api, zip_members):
    """Transport exact archived bytes; callers retain their own qualification gates."""
    root = Path(root)
    archive = api['owned_path'](root, config['archive_path'], build=True)
    require(archive.is_file() and archive.stat().st_size == config['archive_bytes']
            and api['digest'](archive) == config['archive_sha256'], 'Local SDK archive bytes differ')
    manifest = api['owned_path'](root, config['distribution_manifest_path'], build=True)
    hanlin = api['owned_path'](root, config['hanlin_source_path'], build=True)
    require(api['digest'](manifest) == config['distribution_manifest_sha256']
            and api['digest'](hanlin) == config['hanlin_source_sha256'], 'Local SDK sidecars differ')
    exported = api['read_json'](manifest)
    expected = dict(exported['files'])
    require(expected and 'QUALIFICATION.json' not in expected, 'Circular local SDK inventory')
    destination = api['owned_path'](root, config['distribution_root'], build=True)
    with zipfile.ZipFile(archive) as zipped:
        members = zip_members(zipped)
        require(set(members) == set(expected) | {'QUALIFICATION.json'}, 'Local SDK ZIP membership differs')
        qualification = members['QUALIFICATION.json']
        require(0 < qualification.file_size <= 16 * 1024 * 1024, 'Oversized local qualification')
        expected['QUALIFICATION.json'] = {'bytes': qualification.file_size, 'sha256': config['qualification_sha256']}
        if destination.exists():
            require(api['inventory'](destination) == expected, 'Existing local SDK distribution differs')
        else:
            destination.mkdir(parents=True)
            for name, item in members.items():
                require(item.file_size == expected[name]['bytes'], 'Local SDK ZIP member size differs')
                target = destination / name
                target.parent.mkdir(parents=True, exist_ok=True)
                with zipped.open(item) as source, target.open('xb') as output:
                    shutil.copyfileobj(source, output)
                require(api['digest'](target) == expected[name]['sha256'], 'Local SDK member digest differs')
                mode = stat.S_IMODE((item.external_attr >> 16) & 0xFFFF) or 0o644
                require(mode & ~0o777 == 0, 'Special local SDK permission bits')
                target.chmod(mode)
            require(api['inventory'](destination) == expected, 'Restored local SDK inventory differs')
    return destination, expected


def restore(root, config, evidence, api, zip_members):
    """Restore an already staged exact local archive using the original ZIP rules."""
    read_receipts(root, config, api)
    evidence = Path(evidence)
    destination, expected = restore_archive(root, config, api, zip_members)
    qualification = api['read_json'](destination / 'QUALIFICATION.json')
    proof = validate_provenance(root, config, qualification, api)
    api['write'](evidence / 'restoration.json', {
        'status': 'EXACT_LOCAL_ORIGINAL_SDK_ARCHIVE_RESTORED', 'producer': proof,
        'files': len(expected), 'source_sha': config['source_sha'], 'run_id': config['run_id'],
        'native_editor_ui_tests': 0, 'overwritten_inputs': 0})