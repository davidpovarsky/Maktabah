#!/usr/bin/env python3
"""Mechanical controls for hosted provenance; synthetic inputs grant no SDK/UI credit."""
import copy
import ast
import hashlib
import io
import json
import os
from pathlib import Path
import runpy
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch
import zipfile

HERE = Path(__file__).resolve().parent
HOSTED = runpy.run_path(str(HERE / 'original_editor_hosted_admission.py'))
SDK = runpy.run_path(str(HERE / 'hq-original-editor-distribution.py'))


def encoded(value):
    return (json.dumps(value, sort_keys=True, indent=2) + '\n').encode()


def sha(value):
    return hashlib.sha256(value).hexdigest()


def compiled_surface(*, production=False, contract=None):
    contract = contract or HOSTED['PUBLIC_CONTRACT']
    names = SDK['miniapps_public_contract'](contract)
    symbols = [{'path': list(path), 'spi': False} for path in names['public']]
    if not production:
        symbols.extend({'path': list(path), 'spi': True} for path in names['debug'])
    return {'public_host_api': 'EXPOSED_COMPILED_NATIVE_EDITOR_NOT_RUN',
        'editable_mount': 'API_COMPILED_NATIVE_UI_NOT_RUN', 'compiled_consumer_api_probe_sha256': 'c' * 64,
        'actual_public_surface': {'status': 'ACTUAL_TARGET_PUBLIC_SURFACE_INSPECTED', 'target': 'AnytypeOriginalEditor',
            'reviewed_host_and_spi_requirements_observed': len(symbols),
            'editable_mount_api': 'EXPOSED_COMPILED_NATIVE_EDITOR_NOT_RUN',
            'qualification_spi_scope_verified': True, 'public_host_scope_verified': True,
            'public_original_editor_or_writer_declarations': [], 'own_public_symbols': symbols,
            **({'debug_qualification_requirements_absent': 22, 'debug_qualification_symbols_observed': []}
               if production else {})}}


def synthetic_runner_descriptor():
    """Unit-test registrations only; these are never installed or admitted."""
    value = {'schema': 'otzaria.original-sdk-dedicated-runner/1',
        'route': 'scaleway-mac-sdk-20261130', 'repository': HOSTED['REPOSITORY'],
        'repository_id': 104, 'workflow_path': HOSTED['WORKFLOW'], 'head_branch': HOSTED['BRANCH'],
        'event': 'push', 'run_attempt': 1, 'runner_environment': 'self-hosted',
        'runner_os': 'macOS', 'runner_arch': 'ARM64', 'group_policy': 'observe_authenticated_job',
        'developer_dir': '/Applications/Xcode.app/Contents/Developer',
        'xcode': 'Xcode 27.0\nBuild version 27A266a', 'sdk_version': '27.0', 'registrations': {}}
    for index, (role, label) in enumerate([
        ('original-editor-framework', 'debug'),
        ('original-editor-release-iphoneos', 'iphoneos'),
        ('original-editor-release-iphonesimulator', 'iphonesimulator')], 701):
        value['registrations'][role] = {'runner_id': index,
            'runner_name': 'SYNTHETIC-NOT-REGISTERED-' + label,
            'labels': ['self-hosted', 'macOS', 'ARM64', 'otzaria-original-sdk-20261130',
                       'otzaria-original-sdk-' + label + '-20261130'], 'ephemeral': True}
    data = encoded(value)
    return {'path': 'Tools/OriginalEditor/HostedSDK/dedicated-runner-route.json',
            'bytes': len(data), 'sha256': sha(data), 'value': value}


def synthetic_runner_route(descriptor, job):
    """Attach test-only metadata to the existing original admission fixture."""
    registration = descriptor['value']['registrations'][job['name']]
    job.update({key: copy.deepcopy(registration[key]) for key in ('runner_id', 'runner_name', 'labels')})
    job.update(runner_group_id=0, runner_group_name='SYNTHETIC GROUP')
    return {'schema': 'otzaria.original-sdk-runner-route/1', 'route': 'scaleway-mac-sdk-20261130',
        'runner_environment': 'self-hosted', 'descriptor': copy.deepcopy(descriptor), 'job_name': job['name'],
        **{key: copy.deepcopy(job[key]) for key in
           ('runner_id', 'runner_name', 'runner_group_id', 'runner_group_name', 'labels')},
        'runner_os': 'macOS', 'runner_arch': 'ARM64'}


class Fixture:
    """Clearly synthetic records exercise admission and real Git/ZIP boundaries."""
    def __init__(self, root, *, dedicated=None):
        self.root = root
        self.asset_offset = 0
        self.source = '1' * 40
        self.identity = {'producer_kind': 'github-actions', 'source_sha': self.source,
                         'run_id': '101', 'run_attempt': '1'}
        self.before = {'status': 'SOURCE_BOUND_FRAMEWORK_RUNTIME_NOT_RUN', 'head_sha': self.source,
            'execution_identity': self.identity,
            'original_trees': {'Anytype/Sources': HOSTED['COMPILER_SOURCE_REVIEW']['current_sources_tree']},
            'public_host_contract_sha256': HOSTED['PUBLIC_CONTRACT'],
            'generated_import_source': {'shared_torah_dependency_adoption': {
                'current_source': self.source, 'after_revision': '414e0d3e95d53509381d233a23fcdd28ef24167a',
                'unchanged_package_pins': 66, 'native_abi_input_changes': 0,
                'generated_source_changes': 0, 'sdk_acceptance': False}},
            'source_inputs': {'Tools/OriginalEditor/HostedSDK/native-producer.json': {'sha256': '4' * 64},
                'Tools/OriginalEditor/HostedRelease/run_release.py': {'bytes': 100, 'sha256': 'c' * 64}}}
        self.original = {'application_source': self.source, 'original_trees': self.before['original_trees']}
        self.native = {'schema': 'otzaria.hosted-original-native-sdk-adoption/1', 'consumer_source_sha': self.source,
            'native_source_sha': HOSTED['NATIVE_SOURCE'], 'native_run_id': HOSTED['NATIVE_RUN'],
            'native_root': '/synthetic/native', 'native_manifest_sha256': '4' * 64,
            'native_receipts_modified': False, 'native_builds_replayed': 0,
            'full_sdk_accepted': False, 'editor_ui_accepted': False}
        self.qualification = {'status': HOSTED['QUALIFIED'], 'phase': 'COMPLETE',
            'source_sha': self.source, 'run_id': '101', 'run_attempt': '1', 'execution_identity': self.identity,
            'original_framework_build': 'PASS', 'external_consumer_build': 'PASS', 'same_toolchain_only': True,
            'native_editor_ui_tests': 0, 'swift': 'SYNTHETIC CONTROL ONLY', 'sdk': '27.0',
            'shared_runtime_ownership': {'status': 'PASS_OBSERVED_SINGLE_SHARED_IMPLEMENTATIONS'},
            'verified_runtime_observations': [{'language': language, 'status': 'ACTUAL_IMPORT_LINK_RESOURCE_RUNTIME_PASS'}
                                              for language in ('en', 'he')],
            'heart': {'schema': 'otzaria.hosted-original-native-sdk-adoption/1', 'status': 'PASS',
                'app_source_sha': self.source, 'producer_kind': 'github-actions',
                'native_producer_source_sha': HOSTED['NATIVE_SOURCE'], 'native_producer_run_id': HOSTED['NATIVE_RUN'],
                'native_producer_identity': {'producer_kind': 'github-actions', 'source_sha': HOSTED['NATIVE_SOURCE'],
                                            'run_id': HOSTED['NATIVE_RUN'], 'run_attempt': '1'},
                'native_qualification': {'status': 'PASS', 'native_source_tree': 'd' * 40},
                'original_native_qualification': {'native_qualification': {'status': 'PASS', 'native_source_tree': 'd' * 40}},
                'native_receipts_modified': False, 'native_builds_replayed': 0,
                'generated_files_verified': 733, 'generated_files_written': 0,
                'full_sdk_accepted': False, 'editor_ui_accepted': False,
                'native_receipt_sha256': '5' * 64, 'adoption_receipt_sha256': sha(encoded(self.native)),
                'native_manifest_sha256': '4' * 64}}
        self.qualification.update(compiled_surface())
        compiler = {**copy.deepcopy(HOSTED['COMPILER_SOURCE_REVIEW']),
            'original_source': HOSTED['COMPILER_BASELINE'], 'current_source': self.source,
            'verified_source_files': 42}  # Deliberately synthetic; no SDK acceptance.
        self.before['generated_import_source']['compiler_compatibility_source_adoption'] = compiler
        self.before['source_inputs'][compiler['manifest_path']] = {
            'bytes': HOSTED['COMPILER_MANIFEST_BYTES'], 'sha256': compiler['manifest_sha256']}
        self.qualification['heart']['reviewed_private_compiler_source_adoption'] = {
            **copy.deepcopy(compiler), 'original_source': HOSTED['NATIVE_SOURCE']}
        self.job = {'id': 102, 'run_id': 101, 'run_attempt': 1, 'head_sha': self.source,
            'head_branch': HOSTED['BRANCH'], 'name': 'original-editor-framework', 'status': 'completed',
            'conclusion': 'success', 'runner_id': 103, 'runner_group_name': 'GitHub Actions', 'labels': ['xcode-27'],
            'started_at': '2026-11-29T01:00:00Z', 'completed_at': '2026-11-29T01:10:00Z',
            'steps': [{'name': name, 'status': 'completed', 'conclusion': 'success'}
                      for name in HOSTED['VARIANTS']['debug-simulator']['required_steps']]}
        self.run = {'id': 101, 'run_attempt': 1, 'head_sha': self.source, 'head_commit': {'id': self.source},
            'head_branch': HOSTED['BRANCH'], 'path': HOSTED['WORKFLOW'], 'event': 'push',
            'status': 'completed', 'conclusion': 'success',
            'repository': {'id': 104, 'full_name': HOSTED['REPOSITORY']},
            'head_repository': {'id': 104, 'full_name': HOSTED['REPOSITORY']}}
        route = synthetic_runner_route(dedicated, self.job) if dedicated is not None else None
        if dedicated is not None:
            self.before['source_inputs'][dedicated['path']] = {
                key: dedicated[key] for key in ('bytes', 'sha256')}
        self.rows, self.raw = {}, {}
        exported_files = {'SourceProvenance/OriginalSource.json': encoded(self.original),
                          'SYNTHETIC_NO_APP_ACCEPTANCE.txt': b'Mechanical ZIP control only.\n'}
        manifest = {'files': {name: {'bytes': len(raw), 'sha256': sha(raw)} for name, raw in exported_files.items()}}
        archive = io.BytesIO()
        with zipfile.ZipFile(archive, 'w') as stream:
            for name, raw in exported_files.items():
                stream.writestr(name, raw)
            stream.writestr('QUALIFICATION.json', encoded(self.qualification))
        inputs = {'framework_archive': archive.getvalue(), 'framework_distribution': encoded(manifest),
            'qualification': encoded(self.qualification), 'original_source': encoded(self.original),
            'hanlin_source': encoded({'synthetic_control': True}), 'source_before': encoded(self.before),
            'source_after': encoded(self.before),
            'public_host_contract': (HERE / 'original-editor-hosted-files-miniapps-public-contract.json').read_bytes()}
        for role, raw in inputs.items():
            self.asset(role, raw)
        raw_part = {'id': 900, 'name': 'synthetic-raw-part', 'size': 12, 'digest': 'sha256:' + '7' * 64, 'state': 'uploaded'}
        self.retained = {'schema': 'otzaria.private-original-sdk-transport/1', 'source_sha': self.source,
            'scope': 'ACTUAL_ORIGINAL_DEBUG_SDK_OUTPUTS_WITH_SEPARATE_QUALIFICATION',
            'run_id': '101', 'release_id': 105, 'draft': True, 'acceptance_inferred': False,
            'index_sha256': '8' * 64, 'file_count': 2, 'uncompressed_bytes': 24,
            'parts': [raw_part], 'compressed_bytes': 12}
        self.asset('raw_output_retention', encoded(self.retained))
        self.packet = {'schema': HOSTED['PACKET_SCHEMA'], 'status': 'PASS_ORIGINAL_DEBUG_SDK',
            'scope': 'DEBUG_SIMULATOR_ORIGINAL_FRAMEWORK_PREREQUISITES_ONLY',
            'configuration': 'Debug-Anytype', 'platform': 'iphonesimulator',
            'producer_kind': 'github-actions', 'artifact_kind': 'private-release-asset',
            'repository': HOSTED['REPOSITORY'], 'source_sha': self.source, 'source_tree': '2' * 40,
            'head_branch': HOSTED['BRANCH'], 'workflow_path': HOSTED['WORKFLOW'], 'run_id': 101,
            'run_attempt': 1, 'job_name': 'original-editor-framework', 'job': copy.deepcopy(self.job),
            'release_id': 105, 'draft': True, 'archive_format': 'zip', 'archive_root': '.',
            'inputs': {role: self.rows[role]['source'] for role in inputs},
            'raw_output_retention': self.rows['raw_output_retention']['source'],
            'native_source_sha': HOSTED['NATIVE_SOURCE'], 'native_run_id': HOSTED['NATIVE_RUN'],
            'full_sdk_accepted': True, 'release_device_accepted': False, 'editor_ui_accepted': False}
        self.packet['job']['status'] = 'in_progress'
        self.packet['job']['conclusion'] = None
        if route is not None:
            self.packet['runner_route'] = copy.deepcopy(route)
        self.asset('packet', encoded(self.packet))
        self.observed = {'schema': HOSTED['OBSERVATION_SCHEMA'], 'observation_kind': 'AUTHENTICATED_GITHUB_API',
            'repository': self.run['repository'], 'run': self.run, 'job': self.job,
            'release': {'id': 105, 'draft': True, 'published_at': None,
                'assets': [{**row['source'], 'created_at': '2026-11-29T01:05:00Z'} for row in self.rows.values()]
                          + [{**raw_part, 'created_at': '2026-11-29T01:05:00Z'}]},
            'packet_asset': self.rows['packet']['source']}
        if route is not None:
            self.observed['runner_route'] = copy.deepcopy(route)
        observation_path = root / 'Scripts/CI/synthetic-producer-observation.json'
        observation_path.parent.mkdir(parents=True)
        observation_path.write_bytes(encoded(self.observed))
        self.config = {'schema': 3, 'hosted_input_schema': HOSTED['INPUT_SCHEMA'], 'producer_kind': 'github-actions',
            'artifact_kind': 'private-release-asset', 'repository': HOSTED['REPOSITORY'],
            'variant': 'debug-simulator', 'configuration': 'Debug', 'platform': 'iphonesimulator',
            'architectures': ['arm64'], 'repository_id': 104, 'run_id': 101, 'run_attempt': 1, 'job_id': 102,
            'job_name': 'original-editor-framework', 'head_branch': HOSTED['BRANCH'], 'workflow_path': HOSTED['WORKFLOW'],
            'source_sha': self.source, 'source_tree': '2' * 40, 'native_source_tree': 'd' * 40,
            'archive_path': self.rows['framework_archive']['path'], 'archive_bytes': len(self.raw['framework_archive']),
            'archive_sha256': sha(self.raw['framework_archive']),
            'distribution_manifest_path': self.rows['framework_distribution']['path'],
            'distribution_manifest_sha256': sha(self.raw['framework_distribution']),
            'qualification_sha256': sha(self.raw['qualification']), 'original_source_sha256': sha(self.raw['original_source']),
            'hanlin_source_path': self.rows['hanlin_source']['path'], 'hanlin_source_sha256': sha(self.raw['hanlin_source']),
            'distribution_root': 'build/synthetic-distribution', 'public_host_contract_sha256': HOSTED['PUBLIC_CONTRACT'],
            'toolchain': {'xcode': 'Xcode 27.0\nBuild version 27A266a', 'sdk_version': '27.0', 'swift': 'SYNTHETIC CONTROL ONLY'},
            'shared_runtime': {'kind': 'original-shared-implementations/1'},
            'app_source_binding': {'manifest': 'Scripts/CI/final-integration-source.inputs.json', 'sha256': '9' * 64},
            'producer_observation': {'path': observation_path.relative_to(root).as_posix(),
                'bytes': observation_path.stat().st_size, 'sha256': SDK['digest'](observation_path)},
            'hosted_transport': {'schema': HOSTED['MIRROR_SCHEMA'], 'repository': HOSTED['MIRROR_REPOSITORY'],
                'release_id': 106, 'draft': True, 'tag_name': 'synthetic-private-mirror',
                'target_commitish': 'a' * 40, 'assets': self.rows}}
        if route is not None:
            self.config['runner_route'] = copy.deepcopy(route)
        self.mirror = {key: self.config['hosted_transport'][key] for key in ('release_id', 'draft', 'tag_name', 'target_commitish')}
        self.mirror['id'] = self.mirror.pop('release_id')
        self.mirror['published_at'] = None
        self.mirror_assets = [row['mirror'] for row in self.rows.values()]
        self.admission = root / 'Scripts/CI/synthetic-hosted-input.json'
        self.admission.write_bytes(encoded(self.config))
        subprocess.run(['git', 'init', '-q', str(root)], check=True, capture_output=True)
        subprocess.run(['git', 'add', 'Scripts'], cwd=root, check=True, capture_output=True)
        subprocess.run(['git', '-c', 'user.name=Mechanical control', '-c', 'user.email=control@example.invalid',
                        'commit', '-qm', 'Synthetic hosted admission control'], cwd=root, check=True, capture_output=True)

    def asset(self, role, raw):
        index = len(self.rows) + 1
        source = {'id': self.asset_offset + 200 + index, 'name': 'synthetic-' + role, 'size': len(raw),
                  'digest': 'sha256:' + sha(raw), 'state': 'uploaded'}
        mirror = {**source, 'id': self.asset_offset + 300 + index, 'name': 'synthetic-mirror-' + role}
        path = 'build/synthetic-inputs/' + role + ('.zip' if role == 'framework_archive' else '.json')
        self.rows[role] = {'source': source, 'mirror': mirror, 'path': path}
        self.raw[role] = raw
        target = self.root / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(raw)


class ReleaseFixture(Fixture):
    def __init__(self, root, variant, *, dedicated=None):
        super().__init__(root, dedicated=dedicated)
        contract = HOSTED['VARIANTS'][variant]
        debug_packet, debug_qualification = copy.deepcopy(self.packet), copy.deepcopy(self.qualification)
        debug_packet_asset = copy.deepcopy(self.rows['packet']['source'])
        debug_assets, debug_job = copy.deepcopy(self.observed['release']['assets']), copy.deepcopy(self.job)
        debug_retention_sha = self.rows['raw_output_retention']['source']['digest'][7:]
        job_id = 403 if variant == 'release-device' else 402
        self.job = {**copy.deepcopy(self.job), 'id': job_id, 'name': contract['job_name'],
            'started_at': '2026-11-29T01:11:00Z', 'completed_at': '2026-11-29T01:20:00Z',
            'steps': [{'name': name, 'status': 'completed', 'conclusion': 'success'} for name in contract['required_steps']]}
        route = synthetic_runner_route(dedicated, self.job) if dedicated is not None else None
        execution = {'schema': 'otzaria.original-editor.hosted-release-execution/1', 'repository': HOSTED['REPOSITORY'],
            'execution_id': '101', 'source_sha': self.source, 'control_sha': self.source,
            'source_tree': '2' * 40, 'control_tree': '2' * 40, 'configuration': 'Release-Anytype',
            'platform': contract['platform'], 'github_job_id': job_id, 'github_job_name': contract['job_name'],
            'architectures': ['arm64'], 'host': {'system': 'Darwin', 'architecture': 'arm64', 'hostname': 'SYNTHETIC'},
            'acceptance': 'PROVENANCE_ONLY_NOT_ACCEPTANCE',
            'control_files': {'Tools/OriginalEditor/HostedRelease/run_release.py': {'bytes': 100, 'sha256': 'c' * 64}}}
        if route is not None:
            execution['runner_route'] = copy.deepcopy(route)
        self.qualification = {**copy.deepcopy(debug_qualification), **compiled_surface(production=True),
            'status': contract['qualification_status'], 'configuration': 'Release-Anytype', 'platform': contract['platform'],
            'control_sha': self.source, 'architectures': ['arm64'], 'owned_command_groups_drained': True,
            'xcode': self.config['toolchain']['xcode'], 'device_runtime': 'NOT_RUN',
            'execution_identity': {**self.identity, 'github_job_id': job_id, 'github_job_name': contract['job_name'],
                'hosted_execution_sha256': sha(encoded(execution)), 'hosted_execution': execution}}
        if variant == 'release-device':
            self.qualification['verified_runtime_observations'] = []
        context = {'schema': 'otzaria.actual-hosted-debug-sdk-producer/1', 'source_sha': self.source,
            'run_id': 101, 'run_attempt': 1, 'packet_status': 'PASS_ORIGINAL_DEBUG_SDK', 'job': debug_job,
            'source_before_sha256': sha(self.raw['source_before']), 'qualification_sha256': sha(encoded(debug_qualification)),
            'raw_retention_sha256': debug_retention_sha, 'native_tests_replayed': 0, 'packet_asset': debug_packet_asset}
        if route is not None:
            context['runner_route'] = copy.deepcopy(debug_packet['runner_route'])
        self.asset_offset, self.rows, self.raw = 1000, {}, {}
        exported = {'SourceProvenance/OriginalSource.json': encoded(self.original),
                    'SYNTHETIC_NO_APP_ACCEPTANCE.txt': b'Synthetic Release bytes only.\n'}
        manifest = {'files': {name: {'bytes': len(raw), 'sha256': sha(raw)} for name, raw in exported.items()}}
        output = io.BytesIO()
        with zipfile.ZipFile(output, 'w') as archive:
            for name, raw in exported.items():
                archive.writestr(name, raw)
            archive.writestr('QUALIFICATION.json', encoded(self.qualification))
        values = {'framework_archive': output.getvalue(), 'framework_distribution': encoded(manifest),
            'qualification': encoded(self.qualification), 'original_source': encoded(self.original),
            'hanlin_source': encoded({'synthetic_control': True}), 'source_before': encoded(self.before),
            'source_after': encoded(self.before), 'public_host_contract': (HERE / 'original-editor-hosted-files-miniapps-public-contract.json').read_bytes(),
            'release_execution': encoded(execution), 'debug_producer_context': encoded(context),
            'debug_qualification': encoded(debug_qualification), 'native_adoption': encoded(self.native)}
        for role, raw in values.items():
            self.asset(role, raw)
        self.config.update(schema=HOSTED['PRODUCTION_SCHEMA'], variant=variant, configuration='Release',
            platform=contract['platform'], job_id=job_id, job_name=contract['job_name'], control_sha=self.source,
            native_source_tree='d' * 40, hosted_execution_sha256=sha(encoded(execution)),
            distribution_files={**manifest['files'], 'QUALIFICATION.json': {'bytes': len(encoded(self.qualification)),
                                                                          'sha256': sha(encoded(self.qualification))}})
        if route is not None:
            self.config['runner_route'] = copy.deepcopy(route)
        for role, path_key, sha_key in [('framework_archive', 'archive_path', 'archive_sha256'),
                                      ('framework_distribution', 'distribution_manifest_path', 'distribution_manifest_sha256'),
                                      ('hanlin_source', 'hanlin_source_path', 'hanlin_source_sha256')]:
            self.config[path_key], self.config[sha_key] = self.rows[role]['path'], sha(self.raw[role])
        self.config.update(archive_bytes=len(self.raw['framework_archive']), qualification_sha256=sha(self.raw['qualification']),
                          original_source_sha256=sha(self.raw['original_source']))
        role_map = {'execution': 'release_execution', 'source_before': 'source_before', 'source_after': 'source_after',
                    'abi': 'native_adoption', 'abi_source_before': 'source_before', 'abi_execution': 'debug_producer_context'}
        self.config['hosted_receipts'] = {role: {'path': 'build/original-producer/' + role + '.json', 'bytes': len(self.raw[key]), 'sha256': sha(self.raw[key])}
                                          for role, key in role_map.items()}
        if variant == 'release-device':
            self.config['signing_team_id'] = 'NA6HPWARQ2'
        production_keys = ['schema', 'producer_kind', 'repository', 'source_sha', 'control_sha', 'run_id', 'run_attempt',
            'configuration', 'platform', 'architectures', 'public_host_contract_sha256', 'native_source_tree',
            'hosted_execution_sha256', 'archive_path', 'archive_bytes', 'archive_sha256', 'distribution_manifest_path',
            'distribution_manifest_sha256', 'qualification_sha256', 'original_source_sha256', 'hanlin_source_path',
            'hanlin_source_sha256', 'distribution_root', 'toolchain', 'distribution_files', 'shared_runtime', 'hosted_receipts']
        production = {key: copy.deepcopy(self.config[key]) for key in production_keys}
        for key in ('archive_path', 'distribution_manifest_path', 'hanlin_source_path', 'distribution_root'):
            production[key] = 'build/original-producer/' + Path(production[key]).name
        production.update(status='QUALIFIED_HOSTED_RELEASE_SDK_INPUT_REQUIRES_COMMITTED_ADMISSION',
                          native_stageb_qualified=False, physical_device_qualified=False, run_id='101')
        if route is not None:
            production['runner_route'] = copy.deepcopy(route)
        if variant == 'release-device':
            production['signing_team_id'] = 'NA6HPWARQ2'
        self.asset('production_input', encoded(production))
        self.asset('debug_packet', encoded(debug_packet))
        self.rows['debug_packet']['source'] = debug_packet_asset
        raw_part = {'id': 1900, 'name': 'synthetic-release-raw-part', 'size': 12, 'digest': 'sha256:' + '7' * 64, 'state': 'uploaded'}
        self.retained = {**self.retained, 'scope': 'ACTUAL_ORIGINAL_RELEASE_SDK_OUTPUTS_WITH_SEPARATE_QUALIFICATION', 'parts': [raw_part]}
        self.asset('raw_output_retention', encoded(self.retained))
        self.packet = {**debug_packet, 'status': contract['packet_status'], 'scope': contract['packet_scope'],
            'configuration': 'Release-Anytype', 'platform': contract['platform'], 'job_name': contract['job_name'], 'job': self.job,
            'inputs': {role: self.rows[role]['source'] for role in HOSTED['input_roles'](self.config)},
            'raw_output_retention': self.rows['raw_output_retention']['source'],
            'release_device_accepted': variant == 'release-device', 'release_simulator_accepted': variant == 'release-simulator'}
        if route is not None:
            self.packet['runner_route'] = copy.deepcopy(route)
        self.asset('packet', encoded(self.packet))
        self.observed.update(job=self.job, debug_job=debug_job, packet_asset=self.rows['packet']['source'])
        if route is not None:
            self.observed['runner_route'] = copy.deepcopy(route)
        self.observed['release']['assets'] = debug_assets + [
            {**row['source'], 'created_at': '2026-11-29T01:15:00Z'} for role, row in self.rows.items() if role != 'debug_packet'] + [
            {**raw_part, 'created_at': '2026-11-29T01:15:00Z'}]
        self.config['hosted_transport']['assets'] = self.rows
        observation_path = root / self.config['producer_observation']['path']
        observation_path.write_bytes(encoded(self.observed))
        self.config['producer_observation'].update(bytes=observation_path.stat().st_size, sha256=SDK['digest'](observation_path))
        self.admission.write_bytes(encoded(self.config))
        subprocess.run(['git', 'add', 'Scripts'], cwd=root, check=True, capture_output=True)
        subprocess.run(['git', '-c', 'user.name=Mechanical control', '-c', 'user.email=control@example.invalid',
                        'commit', '-qm', 'Synthetic separate Release job control'], cwd=root, check=True, capture_output=True)

    def values(self):
        return {key: json.loads(self.raw[key]) for key in HOSTED['RELEASE_ROLES'] | {'debug_packet'}}


class HostedAdmissionTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temporary = tempfile.TemporaryDirectory(prefix='otzaria-hosted-admission-controls-')
        cls.fixture = Fixture(Path(cls.temporary.name))

    @classmethod
    def tearDownClass(cls):
        cls.temporary.cleanup()

    def metadata(self, config=None, packet=None, observed=None):
        f = self.fixture
        return HOSTED['validate_producer_metadata'](config or f.config, packet or f.packet, observed or f.observed)

    def source(self, qualification=None, before=None, after=None, original=None):
        f = self.fixture
        return HOSTED['validate_source_qualification'](f.config, qualification or f.qualification,
            before or f.before, after or f.before, original or f.original, SDK)

    def test_exact_identity_survives_separate_mirror_without_acceptance(self):
        f = self.fixture
        proof = HOSTED['validate_provenance'](f.root, f.config, f.qualification, SDK)
        self.assertEqual(proof['producer_kind'], 'github-actions')
        self.assertEqual(proof['artifact_kind'], 'private-release-asset')
        self.assertFalse(proof['native_stageb_qualified'])
        self.assertNotIn('artifact_id', proof)
        self.assertEqual(proof['hosted_producer']['source_job_id'], 102)
        self.assertEqual(proof['hosted_transport']['release_id'], 106)

    def test_failed_original_run_cannot_be_rescued_by_packet(self):
        value = copy.deepcopy(self.fixture.observed)
        value['run']['conclusion'] = 'failure'
        with self.assertRaisesRegex(RuntimeError, 'successful owned push'):
            self.metadata(observed=value)

    def test_failed_original_job_cannot_be_rescued_by_successful_run(self):
        value = copy.deepcopy(self.fixture.observed)
        value['job']['conclusion'] = 'failure'
        with self.assertRaisesRegex(RuntimeError, 'completed hosted Apple'):
            self.metadata(observed=value)

    def test_skipped_actual_sdk_step_is_rejected(self):
        value = copy.deepcopy(self.fixture.observed)
        value['job']['steps'][-1]['conclusion'] = 'skipped'
        with self.assertRaisesRegex(RuntimeError, 'step did not succeed'):
            self.metadata(observed=value)

    def test_foreign_head_ref_workflow_and_retry_are_rejected(self):
        for key, replacement in [('head_sha', 'b' * 40), ('head_branch', 'foreign'),
                                 ('path', '.github/workflows/foreign.yml'), ('run_attempt', 2)]:
            with self.subTest(key=key):
                value = copy.deepcopy(self.fixture.observed)
                value['run'][key] = replacement
                with self.assertRaisesRegex(RuntimeError, 'successful owned push'):
                    self.metadata(observed=value)

    def test_packet_cannot_borrow_source_tree_or_job(self):
        for key, replacement in [('source_tree', 'b' * 40), ('job', {})]:
            with self.subTest(key=key):
                value = copy.deepcopy(self.fixture.packet)
                value[key] = replacement
                with self.assertRaises(RuntimeError):
                    self.metadata(packet=value)

    def test_packet_cannot_infer_sdk_or_native_ui_success(self):
        for key, replacement in [('full_sdk_accepted', False), ('editor_ui_accepted', True), ('release_device_accepted', True)]:
            with self.subTest(key=key):
                value = copy.deepcopy(self.fixture.packet)
                value[key] = replacement
                with self.assertRaises(RuntimeError):
                    self.metadata(packet=value)

    def test_asset_created_outside_exact_job_is_rejected(self):
        value = copy.deepcopy(self.fixture.observed)
        value['release']['assets'][0]['created_at'] = '2026-11-29T00:59:59Z'
        with self.assertRaisesRegex(RuntimeError, 'outside its successful job'):
            self.metadata(observed=value)

    def test_actions_artifact_or_local_identity_alias_is_rejected(self):
        for key, replacement in [('artifact_id', 201), ('local_execution_sha256', 'b' * 64)]:
            with self.subTest(key=key):
                value = copy.deepcopy(self.fixture.config)
                value[key] = replacement
                with self.assertRaisesRegex(RuntimeError, 'borrow Actions-artifact or local'):
                    HOSTED['validate_configuration'](value)

    def test_mirror_cannot_substitute_bytes_or_alias_roles(self):
        for mutate in (lambda x: x['hosted_transport']['assets']['source_before']['mirror'].update(digest='sha256:' + 'b' * 64),
                       lambda x: x['hosted_transport']['assets']['source_before']['mirror'].update(id=x['hosted_transport']['assets']['source_after']['mirror']['id'])):
            value = copy.deepcopy(self.fixture.config)
            mutate(value)
            with self.assertRaises(RuntimeError):
                HOSTED['validate_configuration'](value)

    def test_build_path_escape_and_distribution_overlap_are_rejected(self):
        for path in ('build/../escape', '/tmp/escape', self.fixture.rows['framework_archive']['path']):
            with self.subTest(path=path):
                value = copy.deepcopy(self.fixture.config)
                value['distribution_root'] = path
                with self.assertRaises(RuntimeError):
                    HOSTED['validate_configuration'](value)

    def test_actual_mirror_must_stay_private_and_byte_identical(self):
        f = self.fixture
        HOSTED['validate_mirror_metadata'](f.config, f.mirror, f.mirror_assets)
        for key, replacement in [('draft', False), ('target_commitish', 'b' * 40), ('published_at', '2026-11-29T02:00:00Z')]:
            value = copy.deepcopy(f.mirror)
            value[key] = replacement
            with self.assertRaises(RuntimeError):
                HOSTED['validate_mirror_metadata'](f.config, value, f.mirror_assets)
        assets = copy.deepcopy(f.mirror_assets)
        assets[0]['size'] += 1
        with self.assertRaisesRegex(RuntimeError, 'mirror asset differs'):
            HOSTED['validate_mirror_metadata'](f.config, f.mirror, assets)

    def test_source_after_drift_is_not_current_source(self):
        value = copy.deepcopy(self.fixture.before)
        value['original_trees']['Anytype/Sources'] = 'b' * 40
        with self.assertRaisesRegex(RuntimeError, 'before/after closure'):
            self.source(after=value)

    def test_original_distribution_source_cannot_be_stale(self):
        value = copy.deepcopy(self.fixture.original)
        value['application_source'] = 'b' * 40
        with self.assertRaisesRegex(RuntimeError, 'before/after closure'):
            self.source(original=value)

    def test_qualification_must_keep_genuine_hosted_identity(self):
        value = copy.deepcopy(self.fixture.qualification)
        value['execution_identity']['producer_kind'] = 'local-mac'
        with self.assertRaisesRegex(RuntimeError, 'hosted execution identity'):
            self.source(qualification=value)

    def test_native_donor_cannot_be_relabelled_as_sdk_producer(self):
        value = copy.deepcopy(self.fixture.qualification)
        value['heart']['native_producer_source_sha'] = self.fixture.source
        with self.assertRaisesRegex(RuntimeError, 'separate original native'):
            self.source(qualification=value)

    def test_native_failure_or_rewrite_is_not_admitted(self):
        for mutation in (lambda q: q['heart']['native_qualification'].update(status='FAIL'),
                         lambda q: q['heart'].update(native_receipts_modified=True),
                         lambda q: q['heart'].update(generated_files_written=1)):
            value = copy.deepcopy(self.fixture.qualification)
            mutation(value)
            with self.assertRaisesRegex(RuntimeError, 'separate original native'):
                self.source(qualification=value)

    def test_native_manifest_must_be_an_actual_source_input(self):
        value = copy.deepcopy(self.fixture.before)
        value['source_inputs']['Tools/OriginalEditor/HostedSDK/native-producer.json']['sha256'] = 'b' * 64
        with self.assertRaisesRegex(RuntimeError, 'actual compiled source observation'):
            self.source(before=value, after=value)

    def test_shared_source_transition_cannot_change_original_abi(self):
        value = copy.deepcopy(self.fixture.before)
        value['generated_import_source']['shared_torah_dependency_adoption']['native_abi_input_changes'] = 1
        with self.assertRaisesRegex(RuntimeError, 'shared Torah dependency transition'):
            self.source(before=value, after=value)

    def test_private_compiler_correction_requires_both_source_observations(self):
        before, qualification = copy.deepcopy(self.fixture.before), copy.deepcopy(self.fixture.qualification)
        del before['generated_import_source']['compiler_compatibility_source_adoption']
        with self.assertRaisesRegex(RuntimeError, 'Private compiler correction'):
            self.source(before=before, after=before)
        del qualification['heart']['reviewed_private_compiler_source_adoption']
        with self.assertRaisesRegex(RuntimeError, 'Private compiler correction'):
            self.source(qualification=qualification)

    def test_private_compiler_correction_pins_exact_statement_path_and_contract(self):
        changes = {'path': 'Anytype/Sources/Other.swift', 'manifest_sha256': 'b' * 64,
                   'before': {'bytes': 6271, 'git_blob': 'b' * 40, 'sha256': 'b' * 64},
                   'after': {'bytes': 6270, 'git_blob': 'b' * 40, 'sha256': 'b' * 64},
                   'public_host_contract_sha256': 'b' * 64, 'status': 'PASS'}
        for key, replacement in changes.items():
            with self.subTest(key=key):
                value = copy.deepcopy(self.fixture.before)
                value['generated_import_source']['compiler_compatibility_source_adoption'][key] = replacement
                with self.assertRaisesRegex(RuntimeError, 'Private compiler correction'):
                    self.source(before=value, after=value)

    def test_private_compiler_correction_keeps_actual_baselines_and_current_source(self):
        for side, key, replacement in [('source', 'original_source', HOSTED['NATIVE_SOURCE']),
                                        ('native', 'original_source', HOSTED['COMPILER_BASELINE']),
                                        ('source', 'current_source', 'b' * 40),
                                        ('native', 'current_source', 'b' * 40)]:
            with self.subTest(side=side, key=key):
                before, qualification = copy.deepcopy(self.fixture.before), copy.deepcopy(self.fixture.qualification)
                record = (before['generated_import_source']['compiler_compatibility_source_adoption']
                          if side == 'source' else qualification['heart']['reviewed_private_compiler_source_adoption'])
                record[key] = replacement
                with self.assertRaisesRegex(RuntimeError, 'Private compiler correction'):
                    self.source(before=before, after=before, qualification=qualification)

    def test_private_compiler_correction_cannot_admit_another_original_source_tree(self):
        before, qualification, original = (copy.deepcopy(x) for x in
                                           (self.fixture.before, self.fixture.qualification, self.fixture.original))
        before['original_trees']['Anytype/Sources'] = original['original_trees']['Anytype/Sources'] = 'b' * 40
        before['generated_import_source']['compiler_compatibility_source_adoption']['current_sources_tree'] = 'b' * 40
        qualification['heart']['reviewed_private_compiler_source_adoption']['current_sources_tree'] = 'b' * 40
        with self.assertRaisesRegex(RuntimeError, 'Private compiler correction'):
            self.source(before=before, after=before, original=original, qualification=qualification)

    def test_private_compiler_manifest_must_be_an_actual_exact_source_input(self):
        for replacement in ({}, {'sha256': 'b' * 64, 'bytes': 1899},
                            {'sha256': HOSTED['COMPILER_SOURCE_REVIEW']['manifest_sha256'], 'bytes': 1900}):
            value = copy.deepcopy(self.fixture.before)
            value['source_inputs'][HOSTED['COMPILER_SOURCE_REVIEW']['manifest_path']] = replacement
            with self.assertRaisesRegex(RuntimeError, 'Private compiler review manifest'):
                self.source(before=value, after=value)

    def test_private_compiler_correction_cannot_grant_api_abi_replay_or_acceptance(self):
        for key, replacement in [('generated_source_changes', 1), ('native_abi_input_changes', 1),
                                 ('public_facade_changes', 1), ('native_builds_replayed', 1),
                                 ('sdk_acceptance', True), ('host_acceptance', True),
                                 ('native_builds_replayed', False)]:
            with self.subTest(key=key, replacement=replacement):
                value = copy.deepcopy(self.fixture.qualification)
                value['heart']['reviewed_private_compiler_source_adoption'][key] = replacement
                with self.assertRaisesRegex(RuntimeError, 'Private compiler correction'):
                    self.source(qualification=value)

    def test_private_compiler_source_counts_must_be_positive_exact_and_equal(self):
        for replacement in (0, True, 43):
            value = copy.deepcopy(self.fixture.before)
            value['generated_import_source']['compiler_compatibility_source_adoption']['verified_source_files'] = replacement
            with self.assertRaisesRegex(RuntimeError, 'Private compiler correction'):
                self.source(before=value, after=value)

    def test_incomplete_framework_shared_owner_or_different_toolchain_fails(self):
        for key, replacement in [('external_consumer_build', 'FAIL'), ('shared_runtime_ownership', {}),
                                 ('swift', 'different toolchain'), ('native_editor_ui_tests', 1)]:
            with self.subTest(key=key):
                value = copy.deepcopy(self.fixture.qualification)
                value[key] = replacement
                with self.assertRaisesRegex(RuntimeError, 'unfinished framework'):
                    self.source(qualification=value)

    def test_missing_actual_hebrew_resource_observation_fails(self):
        value = copy.deepcopy(self.fixture.qualification)
        value['verified_runtime_observations'] = value['verified_runtime_observations'][:1]
        with self.assertRaisesRegex(RuntimeError, 'did not both execute'):
            self.source(qualification=value)

    def test_raw_evidence_part_and_size_are_bound_separately(self):
        f = self.fixture
        HOSTED['validate_raw_retention'](f.config, f.packet, f.retained, f.observed)
        value = copy.deepcopy(f.retained)
        value['parts'][0]['digest'] = 'sha256:' + 'b' * 64
        with self.assertRaisesRegex(RuntimeError, 'part is not pinned'):
            HOSTED['validate_raw_retention'](f.config, f.packet, value, f.observed)

    def test_selected_admission_requires_actual_committed_bytes(self):
        f = self.fixture
        selected = HOSTED['select_admission'](f.root, f.admission.relative_to(f.root).as_posix(), SDK)
        self.assertEqual(selected, f.admission)
        original = f.admission.read_bytes()
        try:
            f.admission.write_bytes(original + b' ')
            with self.assertRaisesRegex(RuntimeError, 'committed bytes'):
                HOSTED['select_admission'](f.root, f.admission.relative_to(f.root).as_posix(), SDK)
        finally:
            f.admission.write_bytes(original)

    def test_transported_receipt_bytes_cannot_change_after_binding(self):
        f = self.fixture
        path = f.root / f.rows['source_after']['path']
        original = path.read_bytes()
        try:
            path.write_bytes(original + b' ')
            with self.assertRaisesRegex(RuntimeError, 'Transported original SDK bytes differ'):
                HOSTED['validate_provenance'](f.root, f.config, f.qualification, SDK)
        finally:
            path.write_bytes(original)

    def test_actual_app_recheck_revalidates_hosted_sidecars_after_build(self):
        with tempfile.TemporaryDirectory(prefix='otzaria-hosted-recheck-') as directory:
            f = Fixture(Path(directory))
            (f.root / 'Scripts/CI/original_editor_hosted_admission.py').write_bytes((HERE / 'original_editor_hosted_admission.py').read_bytes())
            (f.root / 'Scripts/CI/original_sdk_runner_route.py').write_bytes((HERE / 'original_sdk_runner_route.py').read_bytes())
            original = runpy.run_path(str(HERE / 'restore-original-editor-distribution.py'))
            generic = runpy.run_path(str(HERE / 'original_editor_local_admission.py'))
            destination, files = generic['restore_archive'](f.root, f.config, SDK, original['zip_members'])
            proof = HOSTED['validate_provenance'](f.root, f.config, f.qualification, SDK)
            admitted = {**proof, 'admission_path': f.admission.relative_to(f.root).as_posix(),
                'admission_sha256': SDK['digest'](f.admission), 'distribution_root': f.config['distribution_root'],
                'distribution_files': files}
            SDK['require_unchanged'](f.root, admitted)
            sidecar = f.root / f.rows['source_after']['path']
            sidecar.write_bytes(sidecar.read_bytes() + b' ')
            with self.assertRaisesRegex(RuntimeError, 'Transported original SDK bytes differ'):
                SDK['require_unchanged'](f.root, admitted)

    def test_current_app_binding_is_mandatory_and_exact(self):
        value = copy.deepcopy(self.fixture.config)
        value['app_source_binding']['manifest'] = 'Scripts/CI/historical-source.json'
        with self.assertRaisesRegex(RuntimeError, 'current app source binding'):
            HOSTED['validate_configuration'](value)

    def test_original_zip_restoration_is_reused_without_local_identity(self):
        f = self.fixture
        original = runpy.run_path(str(HERE / 'restore-original-editor-distribution.py'))
        generic = runpy.run_path(str(HERE / 'original_editor_local_admission.py'))
        destination, files = generic['restore_archive'](f.root, f.config, SDK, original['zip_members'])
        self.assertEqual(SDK['inventory'](destination), files)
        self.assertEqual(SDK['read_json'](destination / 'QUALIFICATION.json')['execution_identity'], f.identity)
        self.assertNotIn('local_execution', f.config)
        target = destination / 'SYNTHETIC_NO_APP_ACCEPTANCE.txt'
        target.write_bytes(b'Changed restored bytes')
        with self.assertRaisesRegex(RuntimeError, 'Existing local SDK distribution differs'):
            generic['restore_archive'](f.root, f.config, SDK, original['zip_members'])

    def test_original_zip_safety_still_rejects_traversal_and_alias(self):
        original = runpy.run_path(str(HERE / 'restore-original-editor-distribution.py'))
        for names in (['../escape'], ['Same', 'same']):
            with self.subTest(names=names):
                payload = io.BytesIO()
                with zipfile.ZipFile(payload, 'w') as archive:
                    for name in names:
                        archive.writestr(name, b'control')
                with zipfile.ZipFile(payload) as archive, self.assertRaises(RuntimeError):
                    original['zip_members'](archive)


class HostedReleaseAdmissionTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temporary = tempfile.TemporaryDirectory(prefix='otzaria-hosted-release-controls-')
        cls.fixtures = {}
        for variant in ('release-simulator', 'release-device'):
            folder = Path(cls.temporary.name) / variant
            folder.mkdir()
            cls.fixtures[variant] = ReleaseFixture(folder, variant)

    @classmethod
    def tearDownClass(cls):
        cls.temporary.cleanup()

    def validate(self, *, variant='release-simulator', qualification=None, values=None, observed=None):
        f = self.fixtures[variant]
        return HOSTED['validate_release_qualification'](f.config, qualification or f.qualification,
            f.before, f.before, f.original, values or f.values(), observed or f.observed, SDK)

    def test_both_release_variants_preserve_original_facts_through_new_paths(self):
        for variant, f in self.fixtures.items():
            with self.subTest(variant=variant):
                self.assertNotEqual(f.values()['production_input']['archive_path'], f.config['archive_path'])
                proof = HOSTED['validate_provenance'](f.root, f.config, f.qualification, SDK)
                self.assertEqual(proof['configuration'], 'Release')
                self.assertEqual(proof['platform'], f.config['platform'])
                self.assertFalse(proof['physical_device_qualified'])
                self.assertFalse(proof['editor_ui_accepted'])
                self.assertEqual(proof['hosted_producer']['source_job_id'], f.config['job_id'])
                self.assertEqual(proof['native_abi_provenance']['native_producer_run_id'], HOSTED['NATIVE_RUN'])

    def test_release_cannot_borrow_debug_compiler_identity(self):
        f = self.fixtures['release-simulator']
        value = copy.deepcopy(f.qualification)
        value['execution_identity'] = f.values()['debug_qualification']['execution_identity']
        with self.assertRaisesRegex(RuntimeError, 'separate execution identity'):
            self.validate(qualification=value)

    def test_release_job_must_start_after_completed_debug_prerequisite(self):
        f = self.fixtures['release-simulator']
        values, observed = f.values(), copy.deepcopy(f.observed)
        observed['debug_job']['completed_at'] = '2026-11-29T01:12:00Z'
        values['debug_producer_context']['job'] = observed['debug_job']
        with self.assertRaisesRegex(RuntimeError, 'completed original Debug job'):
            self.validate(values=values, observed=observed)

    def test_release_cannot_adopt_qualification_from_another_debug_packet(self):
        values = self.fixtures['release-simulator'].values()
        values['debug_packet']['inputs']['qualification']['digest'] = 'sha256:' + 'b' * 64
        with self.assertRaisesRegex(RuntimeError, 'different original Debug prerequisite'):
            self.validate(values=values)

    def test_release_native_adoption_bytes_are_the_original_donor(self):
        values = self.fixtures['release-simulator'].values()
        values['native_adoption']['native_source_sha'] = 'b' * 40
        with self.assertRaisesRegex(RuntimeError, 'native adoption receipt'):
            self.validate(values=values)

    def test_release_platform_cannot_be_swapped(self):
        value = copy.deepcopy(self.fixtures['release-simulator'].qualification)
        value['platform'] = 'iphoneos'
        with self.assertRaisesRegex(RuntimeError, 'separate execution identity'):
            self.validate(qualification=value)

    def test_release_device_compiler_cannot_claim_physical_runtime(self):
        value = copy.deepcopy(self.fixtures['release-device'].qualification)
        value['device_runtime'] = 'PASS'
        with self.assertRaisesRegex(RuntimeError, 'physical-device execution'):
            self.validate(variant='release-device', qualification=value)

    def test_release_simulator_requires_both_actual_resource_languages(self):
        value = copy.deepcopy(self.fixtures['release-simulator'].qualification)
        value['verified_runtime_observations'] = value['verified_runtime_observations'][:1]
        with self.assertRaisesRegex(RuntimeError, 'actual original en/he'):
            self.validate(qualification=value)

    def test_release_controller_cannot_drift_from_source_observation(self):
        values = self.fixtures['release-simulator'].values()
        values['release_execution']['control_files']['Tools/OriginalEditor/HostedRelease/run_release.py']['sha256'] = 'b' * 64
        with self.assertRaisesRegex(RuntimeError, 'controller inputs differ'):
            self.validate(values=values)

    def test_original_production_inventory_and_shared_facts_stay_exact(self):
        for key, replacement in [('distribution_files', {}), ('shared_runtime', {}), ('hosted_execution_sha256', 'b' * 64)]:
            with self.subTest(key=key):
                values = self.fixtures['release-simulator'].values()
                values['production_input'][key] = replacement
                with self.assertRaisesRegex(RuntimeError, 'original observed facts'):
                    self.validate(values=values)

    def test_original_release_receipt_roles_remain_bound(self):
        f = self.fixtures['release-simulator']
        values = f.values()
        values['production_input']['hosted_receipts']['abi']['sha256'] = 'b' * 64
        with self.assertRaisesRegex(RuntimeError, 'original observed facts'):
            self.validate(values=values)


class DedicatedRunnerAdmissionTests(unittest.TestCase):
    """Exercise the added runner boundary through the original admission owner."""
    @classmethod
    def setUpClass(cls):
        cls.temporary = tempfile.TemporaryDirectory(prefix='otzaria-synthetic-runner-controls-')
        cls.descriptor = synthetic_runner_descriptor()
        cls.fixtures = {}
        for variant in HOSTED['VARIANTS']:
            root = Path(cls.temporary.name) / variant
            root.mkdir()
            cls.fixtures[variant] = (Fixture(root, dedicated=cls.descriptor) if variant == 'debug-simulator'
                else ReleaseFixture(root, variant, dedicated=cls.descriptor))

    @classmethod
    def tearDownClass(cls):
        cls.temporary.cleanup()

    def metadata(self, *, config=None, packet=None, observed=None, variant='debug-simulator'):
        f = self.fixtures[variant]
        return HOSTED['validate_producer_metadata'](
            config if config is not None else f.config,
            packet if packet is not None else f.packet,
            observed if observed is not None else f.observed)

    def release(self, *, values=None, observed=None, variant='release-simulator'):
        f = self.fixtures[variant]
        return HOSTED['validate_release_qualification'](f.config, f.qualification,
            f.before, f.before, f.original, values if values is not None else f.values(),
            observed if observed is not None else f.observed, SDK)

    def test_three_distinct_roles_reach_original_source_and_release_checks(self):
        for variant, f in self.fixtures.items():
            with self.subTest(variant=variant):
                result = self.metadata(variant=variant)
                self.assertEqual(result['runner_route'], f.config['runner_route'])
                self.assertFalse(result['native_stageb_qualified'])
                proof = HOSTED['validate_provenance'](f.root, f.config, f.qualification, SDK)
                self.assertEqual(proof['runner_route'], f.config['runner_route'])
                self.assertFalse(proof['physical_device_qualified'])
                if variant == 'debug-simulator':
                    HOSTED['validate_source_qualification'](f.config, f.qualification,
                        f.before, f.before, f.original, SDK)
                else:
                    self.release(variant=variant)

    def test_missing_route_cannot_admit_a_self_hosted_job(self):
        f = self.fixtures['debug-simulator']
        config, packet, observed = map(copy.deepcopy, (f.config, f.packet, f.observed))
        for record in (config, packet, observed):
            record.pop('runner_route')
        with self.assertRaises(RuntimeError):
            self.metadata(config=config, packet=packet, observed=observed)

    def test_actual_registration_id_name_labels_and_group_cannot_be_borrowed(self):
        f = self.fixtures['debug-simulator']
        for key, replacement in [('runner_id', 999), ('runner_id', True),
                ('runner_name', 'ANOTHER-RUNNER'), ('runner_group_id', 1),
                ('runner_group_name', 'ANOTHER-GROUP'),
                ('labels', f.job['labels'] + ['extra']), ('labels', f.job['labels'] * 2)]:
            with self.subTest(key=key, replacement=replacement):
                observed = copy.deepcopy(f.observed)
                observed['job'][key] = replacement
                with self.assertRaises(RuntimeError):
                    self.metadata(observed=observed)

    def test_group_omission_is_not_an_observed_null(self):
        f = self.fixtures['debug-simulator']
        for field in ('runner_group_id', 'runner_group_name'):
            observed = copy.deepcopy(f.observed)
            del observed['job'][field]
            with self.subTest(field=field), self.assertRaises(RuntimeError):
                self.metadata(observed=observed)
        config, packet, observed = map(copy.deepcopy, (f.config, f.packet, f.observed))
        for record in (config, packet, observed):
            record['runner_route'].update(runner_group_id=None, runner_group_name=None)
        observed['job'].update(runner_group_id=None, runner_group_name=None)
        self.metadata(config=config, packet=packet, observed=observed)

    def test_producer_cannot_replace_the_committed_route_or_claim_hosted_environment(self):
        f = self.fixtures['debug-simulator']
        packet = copy.deepcopy(f.packet)
        packet['runner_route']['descriptor']['sha256'] = 'a' * 64
        with self.assertRaises(RuntimeError):
            self.metadata(packet=packet)
        config, packet, observed = map(copy.deepcopy, (f.config, f.packet, f.observed))
        for record in (config, packet, observed):
            record['runner_route']['runner_environment'] = 'github-hosted'
        with self.assertRaises(RuntimeError):
            self.metadata(config=config, packet=packet, observed=observed)

    def test_descriptor_requires_exact_repository_workflow_toolchain_and_registration_set(self):
        check = HOSTED['runner_route_api']()['validate_runner_descriptor']
        for key, replacement in [('repository_id', 999), ('run_attempt', True), ('run_attempt', 2),
                ('head_branch', 'other'), ('workflow_path', '.github/workflows/other.yml'),
                ('runner_environment', 'github-hosted'), ('xcode', 'OTHER'),
                ('developer_dir', '/Applications/Xcode_27.app/Contents/Developer'),
                ('developer_dir', '/Applications/Xcode-alias.app/Contents/Developer'),
                ('group_policy', 'guess_missing_as_null'), ('unexpected', 'field')]:
            with self.subTest(key=key):
                reference = copy.deepcopy(self.descriptor)
                reference['value'][key] = replacement
                raw = encoded(reference['value'])
                reference.update(bytes=len(raw), sha256=sha(raw))
                with self.assertRaises(RuntimeError):
                    check(reference, repository_id=104)
        reference = copy.deepcopy(self.descriptor)
        roles = reference['value']['registrations']
        roles['original-editor-release-iphoneos']['runner_id'] = roles['original-editor-framework']['runner_id']
        raw = encoded(reference['value'])
        reference.update(bytes=len(raw), sha256=sha(raw))
        with self.assertRaises(RuntimeError):
            check(reference, repository_id=104)

    def test_descriptor_content_and_compiled_source_binding_are_both_required(self):
        f = self.fixtures['debug-simulator']
        check = HOSTED['runner_route_api']()['validate_runner_descriptor']
        changed = copy.deepcopy(self.descriptor)
        changed['value']['registrations']['original-editor-framework']['runner_name'] = 'OTHER-SYNTHETIC'
        with self.assertRaises(RuntimeError):
            check(changed, repository_id=104)
        for operation in ('missing', 'bytes', 'sha256'):
            before = copy.deepcopy(f.before)
            row = before['source_inputs'][self.descriptor['path']]
            if operation == 'missing':
                del before['source_inputs'][self.descriptor['path']]
            elif operation == 'bytes':
                row['bytes'] += 1
            else:
                row['sha256'] = 'a' * 64
            with self.subTest(operation=operation), self.assertRaises(RuntimeError):
                HOSTED['validate_source_qualification'](f.config, f.qualification,
                    before, before, f.original, SDK)

    def test_debug_prerequisite_cannot_switch_role_or_reviewed_descriptor(self):
        f = self.fixtures['release-simulator']
        values = f.values()
        values['debug_producer_context']['runner_route'] = copy.deepcopy(f.config['runner_route'])
        values['debug_packet']['runner_route'] = copy.deepcopy(f.config['runner_route'])
        with self.assertRaises(RuntimeError):
            self.release(values=values)
        values = f.values()
        changed = copy.deepcopy(self.descriptor)
        changed['value']['registrations']['original-editor-release-iphoneos']['runner_name'] = 'OTHER-SYNTHETIC'
        raw = encoded(changed['value'])
        changed.update(bytes=len(raw), sha256=sha(raw))
        for key in ('debug_producer_context', 'debug_packet'):
            values[key]['runner_route']['descriptor'] = copy.deepcopy(changed)
        with self.assertRaises(RuntimeError):
            self.release(values=values)

    def test_release_execution_and_production_keep_the_exact_current_route(self):
        f = self.fixtures['release-simulator']
        for key in ('release_execution', 'production_input'):
            values = f.values()
            del values[key]['runner_route']
            with self.subTest(key=key), self.assertRaises(RuntimeError):
                self.release(values=values)

    def test_dedicated_route_cannot_rescue_failed_steps_foreign_run_or_native_failure(self):
        f = self.fixtures['debug-simulator']
        for operation in ('failed-run', 'attempt', 'source', 'step'):
            observed = copy.deepcopy(f.observed)
            if operation == 'failed-run':
                observed['run']['conclusion'] = 'failure'
            elif operation == 'attempt':
                observed['run']['run_attempt'] = 2
            elif operation == 'source':
                observed['job']['head_sha'] = 'f' * 40
            else:
                observed['job']['steps'][0]['conclusion'] = 'skipped'
            with self.subTest(operation=operation), self.assertRaises(RuntimeError):
                self.metadata(observed=observed)
        qualification = copy.deepcopy(f.qualification)
        qualification['heart']['native_qualification']['status'] = 'FAIL'
        with self.assertRaises(RuntimeError):
            HOSTED['validate_source_qualification'](f.config, qualification,
                f.before, f.before, f.original, SDK)


class CurrentPublicContractTests(unittest.TestCase):
    def test_explicit_six_declaration_delta_preserves_historical_contract(self):
        old = SDK['miniapps_public_contract'](SDK['FILES_MINIAPPS_PUBLIC_CONTRACT_SHA256'])
        new = SDK['miniapps_public_contract'](HOSTED['PUBLIC_CONTRACT'])
        self.assertEqual(len(old['public']), 270)
        self.assertEqual(len(new['public']), 276)
        self.assertEqual(new['debug'], old['debug'])
        self.assertEqual(set(new['public']) - set(old['public']), {
            ('AnytypeOriginalAnnotationDiscoveredCopy',),
            ('AnytypeOriginalAnnotationDiscoveredCopy', 'accountID'),
            ('AnytypeOriginalAnnotationDiscoveredCopy', 'spaceID'),
            ('AnytypeOriginalAnnotationDiscoveredCopy', 'objectID'),
            ('AnytypeOriginalAnnotationDiscoveredCopy', 'annotationUUID'),
            ('AnytypeOriginalEditorAccountSession', 'discoverOriginalAnnotationCopies(sourceLifetime:sourceIsCurrent:)'),
        })
        self.assertFalse(set(old['public']) - set(new['public']))
        self.assertEqual(set(new['nonconstructible']) - set(old['nonconstructible']), {'AnytypeOriginalAnnotationDiscoveredCopy'})

    def test_original_api_validator_keeps_exact_old_and_current_counts(self):
        for contract, count in ((SDK['FILES_MINIAPPS_PUBLIC_CONTRACT_SHA256'], 292), (HOSTED['PUBLIC_CONTRACT'], 298)):
            value = {'native_editor_ui_tests': 0, **compiled_surface(contract=contract)}
            admitted = SDK['require_compiled_host_api'](value, admission_schema=3, public_contract_sha256=contract)
            self.assertEqual(admitted['actual_public_surface']['reviewed_host_and_spi_requirements_observed'], count)
        value['actual_public_surface']['reviewed_host_and_spi_requirements_observed'] = 292
        with self.assertRaisesRegex(RuntimeError, 'verifier prerequisite is incomplete'):
            SDK['require_compiled_host_api'](value, admission_schema=3, public_contract_sha256=HOSTED['PUBLIC_CONTRACT'])

    def test_current_nonconstructible_type_and_release_spi_remain_protected(self):
        value = {'native_editor_ui_tests': 0, **compiled_surface()}
        value['actual_public_surface']['own_public_symbols'].append({
            'path': ['AnytypeOriginalAnnotationDiscoveredCopy', 'init()'], 'spi': False})
        with self.assertRaisesRegex(RuntimeError, 'must not gain public constructors'):
            SDK['require_compiled_host_api'](value, admission_schema=3, public_contract_sha256=HOSTED['PUBLIC_CONTRACT'])
        value = {'native_editor_ui_tests': 0, 'configuration': 'Release-Anytype', 'platform': 'iphoneos',
                 **compiled_surface(production=True)}
        SDK['require_production_host_api'](value, public_contract_sha256=HOSTED['PUBLIC_CONTRACT'])
        value['actual_public_surface']['own_public_symbols'].append({'path': ['SyntheticDebugSPI'], 'spi': True})
        with self.assertRaisesRegex(RuntimeError, 'Release SDK exposes'):
            SDK['require_production_host_api'](value, public_contract_sha256=HOSTED['PUBLIC_CONTRACT'])


class MiniAppsSDKDispatchTests(unittest.TestCase):
    """Execute the real dispatch body; record the already separately tested source gate."""
    @classmethod
    def setUpClass(cls):
        cls.temporary = tempfile.TemporaryDirectory(prefix='otzaria-miniapps-sdk-dispatch-')
        cls.fixture = Fixture(Path(cls.temporary.name))
        cls.legacy_name = 'original-editor-miniapps-debug-collections13-86a6dde3.inputs.json'
        path = cls.fixture.root / 'Scripts/CI' / cls.legacy_name
        path.write_bytes((HERE / cls.legacy_name).read_bytes())
        subprocess.run(['git', 'add', 'Scripts'], cwd=cls.fixture.root, check=True, capture_output=True)
        subprocess.run(['git', '-c', 'user.name=Mechanical control', '-c', 'user.email=control@example.invalid',
                        'commit', '-qm', 'Retain genuine historical input for dispatch control'], cwd=cls.fixture.root,
                       check=True, capture_output=True)

    @classmethod
    def tearDownClass(cls):
        cls.temporary.cleanup()

    def dispatch(self, config, *, override=None):
        f, calls = self.fixture, []
        # Source qualification itself is the unchanged final_integration_source
        # gate; this isolated routing test grants no source or native acceptance.
        def loader(path):
            name = Path(path).name
            if name == 'hq-original-editor-distribution.py':
                return SDK
            if name == 'original_editor_hosted_admission.py':
                def source_gate(root, selected, api):
                    calls.append((root, selected['app_source_binding']))
                    return {'native_stageb_qualified': False}
                return {**HOSTED, 'current_app_source': source_gate}
            return runpy.run_path(str(HERE / name))
        namespace = {'ROOT': f.root, 'os': os, 'Path': Path, 're': __import__('re'),
            'json': json, 'subprocess': subprocess, 'require': SDK['require'], 'digest': SDK['digest'],
            'runpy': type('Loader', (), {'run_path': staticmethod(loader)})}
        tree = ast.parse((HERE / 'otzaria-miniapps-native.py').read_bytes())
        function = next(node for node in tree.body if isinstance(node, ast.FunctionDef) and node.name == 'original_editor_admission')
        exec(compile(ast.Module(body=[function], type_ignores=[]), 'actual-miniapps-sdk-dispatch', 'exec'), namespace)
        with patch.dict(os.environ, {}, clear=False):
            os.environ.pop('ORIGINAL_EDITOR_HOSTED_ADMISSION', None)
            if override is not None:
                os.environ['ORIGINAL_EDITOR_HOSTED_ADMISSION'] = override
            result = namespace['original_editor_admission'](config)
        return result, calls

    def test_existing_local_dispatch_and_historical_input_are_preserved(self):
        f = self.fixture
        name = 'Scripts/CI/' + self.legacy_name
        before = (f.root / name).read_bytes()
        value, calls = self.dispatch({'original_editor_debug_admission': {'path': name, 'sha256': sha(before)}})
        self.assertEqual(value['mode'], 'debug-simulator')
        self.assertNotIn('sdk_producer_kind', value)
        self.assertEqual(calls, [])
        self.assertEqual((f.root / name).read_bytes(), before)

    def test_committed_hosted_debug_pin_reaches_exact_current_source_gate(self):
        f = self.fixture
        name = f.admission.relative_to(f.root).as_posix()
        value, calls = self.dispatch({'original_editor_debug_admission': {'path': name, 'sha256': SDK['digest'](f.admission)}})
        self.assertEqual(value['sdk_producer_kind'], 'github-actions')
        self.assertEqual(value['configuration_path'], name)
        self.assertEqual(calls, [(f.root, f.config['app_source_binding'])])

    def test_explicit_hosted_override_never_rewrites_old_producer_configuration(self):
        f = self.fixture
        old_path = 'Scripts/CI/' + self.legacy_name
        old = {'producer_source_sha': 'a' * 40, 'original_editor_debug_admission': {
            'path': old_path, 'sha256': SDK['digest'](f.root / old_path)}}
        before = copy.deepcopy(old)
        value, calls = self.dispatch(old, override=f.admission.relative_to(f.root).as_posix())
        self.assertEqual(value['configuration_path'], f.admission.relative_to(f.root).as_posix())
        self.assertEqual(old, before)
        self.assertEqual(len(calls), 1)


class HostedRoutesTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temporary = tempfile.TemporaryDirectory(prefix='otzaria-hosted-build-routes-')
        base = Path(cls.temporary.name)
        cls.fixtures = {}
        for variant in HOSTED['VARIANTS']:
            path = base / ('producer-' + variant)
            path.mkdir()
            cls.fixtures[variant] = Fixture(path) if variant == 'debug-simulator' else ReleaseFixture(path, variant)
        cls.original_routes = runpy.run_path(str(HERE / 'original_editor_sdk_routes.py'))
        cls.serial = 0

    @classmethod
    def tearDownClass(cls):
        cls.temporary.cleanup()

    def candidate(self, *, mutate=None):
        type(self).serial += 1
        root = Path(self.temporary.name) / ('consumer-' + str(self.serial))
        (root / 'Scripts/CI').mkdir(parents=True)
        for name in ('original_editor_hosted_routes.py', 'original_editor_hosted_admission.py',
                     'original_sdk_runner_route.py'):
            (root / 'Scripts/CI' / name).write_bytes((HERE / name).read_bytes())
        manifest = {'schema': 'otzaria.hosted-original-editor.build-routes/1',
            'status': 'QUALIFIED_ORIGINAL_SDK_VARIANTS_NOT_APP_ACCEPTANCE', 'producer_kind': 'github-actions',
            'artifact_kind': 'private-release-asset', 'sdk_source_sha': '1' * 40, 'sdk_source_tree': '2' * 40,
            'native_source_tree': 'd' * 40, 'run_id': 101, 'run_attempt': 1, 'signing_team_id': 'NA6HPWARQ2',
            'app_source_binding': self.fixtures['debug-simulator'].config['app_source_binding'], 'routes': {}}
        for variant, fixture in self.fixtures.items():
            config = copy.deepcopy(fixture.config)
            config['producer_observation']['path'] = 'Scripts/CI/producer-' + variant + '.json'
            (root / config['producer_observation']['path']).write_bytes(encoded(fixture.observed))
            for role, row in config['hosted_transport']['assets'].items():
                row['path'] = 'build/hosted-' + variant + '/' + Path(row['path']).name
            for role, key in [('framework_archive', 'archive_path'), ('framework_distribution', 'distribution_manifest_path'),
                              ('hanlin_source', 'hanlin_source_path')]:
                config[key] = config['hosted_transport']['assets'][role]['path']
            config['distribution_root'] = 'build/hosted-' + variant + '/distribution'
            if mutate:
                mutate(variant, config)
            path = 'Scripts/CI/input-' + variant + '.json'
            (root / path).write_bytes(encoded(config))
            manifest['routes'][variant] = {'configuration': config['configuration'], 'platform': config['platform'],
                'admission_path': path, 'admission_sha256': sha(encoded(config))}
        name = 'Scripts/CI/hosted-routes.json'
        (root / name).write_bytes(encoded(manifest))
        subprocess.run(['git', 'init', '-q', str(root)], check=True, capture_output=True)
        subprocess.run(['git', 'add', 'Scripts'], cwd=root, check=True, capture_output=True)
        subprocess.run(['git', '-c', 'user.name=Mechanical control', '-c', 'user.email=control@example.invalid',
                        'commit', '-qm', 'Synthetic exact three-route control'], cwd=root, check=True, capture_output=True)
        return root, name

    def load(self, root, manifest):
        with patch.dict(os.environ, {'ORIGINAL_EDITOR_HOSTED_ROUTES': manifest}):
            return self.original_routes['load'](root)

    def test_original_route_selector_keeps_three_distinct_actual_platforms(self):
        root, manifest = self.candidate()
        routes = self.load(root, manifest)
        self.assertEqual(routes['transport_kind'], 'github-actions-private-release-assets')
        self.assertFalse(routes['native_build_or_runtime_qualified'])
        selected = self.original_routes['select'](routes, 'Release', 'iphoneos')
        self.assertEqual(selected['configuration_input']['job_name'], 'original-editor-release-iphoneos')
        self.assertEqual(selected['configuration_input']['producer_kind'], 'github-actions')
        self.assertEqual(len({row['configuration_input']['job_id'] for row in routes['routes'].values()}), 3)

    def test_mixed_source_native_donor_run_or_app_binding_cannot_be_combined(self):
        for key, replacement in [('source_sha', 'b' * 40), ('native_source_tree', 'b' * 40), ('run_id', 999),
                                 ('app_source_binding', {'manifest': 'Scripts/CI/final-integration-source.inputs.json', 'sha256': 'b' * 64})]:
            with self.subTest(key=key):
                def mutate(name, config):
                    if name == 'release-device':
                        config[key] = replacement
                        if key == 'source_sha':
                            config['control_sha'] = replacement
                root, manifest = self.candidate(mutate=mutate)
                with self.assertRaises(RuntimeError):
                    self.load(root, manifest)

    def test_different_apple_toolchains_cannot_share_one_app_route(self):
        def mutate(name, config):
            if name == 'release-device':
                config['toolchain']['swift'] = 'Different actual compiler'
        root, manifest = self.candidate(mutate=mutate)
        with self.assertRaisesRegex(RuntimeError, 'same actual Apple toolchain'):
            self.load(root, manifest)

    def test_hosted_route_manifest_must_remain_exactly_committed(self):
        root, manifest = self.candidate()
        path = root / manifest
        path.write_bytes(path.read_bytes() + b' ')
        with self.assertRaisesRegex(RuntimeError, 'committed source'):
            self.load(root, manifest)


if __name__ == '__main__':
    unittest.main(verbosity=2)
