"""Bind the full-v40 driver to the exact current hosted Debug SDK input.

This selects a committed admission already used by the actual app build. It
does not replace any final-source, projection, SDK, image or native verifier.
"""
import hashlib
import json
import os
from pathlib import Path
import platform
import re
import runpy
import subprocess

SCRIPT = 'Scripts/CI/library_v40_hosted_source.py'
ROUTES = 'Scripts/CI/original-editor-hosted-sdk-routes-20261129.json'
ADMISSION = 'Scripts/CI/original-editor-hosted-debug-20261129.inputs.json'
MANIFEST = 'Scripts/CI/final-integration-source.inputs.json'
BUILD_INPUTS = 'Scripts/CI/hq-stage2-focused-apple.inputs.json'
SOURCE_INPUTS = (
    SCRIPT, ROUTES, ADMISSION,
    'Scripts/CI/original_editor_sdk_routes.py',
    'Scripts/CI/original_editor_hosted_routes.py',
    'Scripts/CI/original_editor_hosted_admission.py',
)


def require(value, message):
    if not value:
        raise RuntimeError(message)


def committed(root, name):
    path = root / name
    require(path.is_file() and not path.is_symlink() and path.resolve() == path,
            'Current full-v40 source input is missing or aliased: ' + name)
    raw = path.read_bytes()
    require(raw == subprocess.check_output(['git', '-C', str(root), 'show', 'HEAD:' + name], timeout=30),
            'Current full-v40 input differs from committed source: ' + name)
    return raw


def source_inputs(root):
    root = Path(root)
    require(root.resolve(strict=True) == root, 'Current full-v40 checkout is aliased')
    require(os.environ.get('ORIGINAL_EDITOR_HOSTED_ROUTES') == ROUTES
            and os.environ.get('ORIGINAL_EDITOR_HOSTED_ADMISSION') == ADMISSION,
            'Current full-v40 requires both exact hosted route and Debug admission selectors')
    result = {}
    for name in SOURCE_INPUTS:
        raw = committed(root, name)
        result[name] = {'path': str(root / name), 'bytes': len(raw),
                        'sha256': hashlib.sha256(raw).hexdigest()}
    return result


def selected_admission(root, build, final_source):
    root = Path(root)
    inputs = source_inputs(root)
    config = json.loads(committed(root, ADMISSION))
    build_raw = committed(root, BUILD_INPUTS)
    binding = json.loads(build_raw).get('final_product_source')
    require(isinstance(binding, dict) and set(binding) == {'manifest', 'sha256'}
            and binding['manifest'] == MANIFEST
            and re.fullmatch('[a-f0-9]{64}', binding.get('sha256', ''))
            and hashlib.sha256(committed(root, MANIFEST)).hexdigest() == binding['sha256']
            and config.get('app_source_binding') == binding
            and final_source.get('manifest_sha256') == binding['sha256']
            and final_source.get('build_input_sha256') == hashlib.sha256(build_raw).hexdigest(),
            'Current full-v40 SDK input is not bound to the unchanged full final-source proof')
    require(build.get('status') == 'SIMULATOR_BUILD_FOR_REAL_UI_PASS'
            and build.get('checkout_sha') == subprocess.check_output(
                ['git', '-C', str(root), 'rev-parse', 'HEAD'], text=True, timeout=30).strip()
            and build.get('application_source_sha') == final_source.get('application_source_sha'),
            'Current full-v40 requires its actual same-checkout final product build')
    routes = build.get('original_editor_routes')
    require(isinstance(routes, dict)
            and routes.get('manifest_sha256') == inputs[ROUTES]['sha256'],
            'Current full-v40 build does not bind the selected committed SDK routes')
    api = runpy.run_path(str(root / 'Scripts/CI/original_editor_sdk_routes.py'))
    row, admitted = api['admitted_route'](
        root, routes['path'], routes['sha256'], 'Debug', 'iphonesimulator')
    identity = {'admission_path': ADMISSION, 'admission_sha256': inputs[ADMISSION]['sha256'],
                'source_sha': config.get('source_sha'), 'producer_kind': 'github-actions',
                'artifact_kind': 'private-release-asset'}
    built_admission = build.get('original_editor_distribution')
    require(row.get('admission_path') == ADMISSION
            and row.get('admission_sha256') == inputs[ADMISSION]['sha256']
            and (row.get('configuration'), row.get('platform')) == ('Debug', 'iphonesimulator')
            and isinstance(admitted, dict) and isinstance(built_admission, dict)
            and all(admitted.get(key) == value and built_admission.get(key) == value
                    for key, value in identity.items()),
            'Current full-v40 selected SDK admission differs from the actual Debug app build')
    # The original SDK verifier checks the complete distribution and app after
    # this selection. Build-added runtime proofs need not be byte-equal to the
    # earlier distribution-admission file; their unchanged verifier owns them.
    proof = {'schema': 'otzaria.full-v40.current-hosted-input/1',
             'status': 'EXACT_CURRENT_BUILD_INPUT_SELECTED_REQUIRES_ORIGINAL_VERIFIERS',
             'configuration': 'Debug', 'platform': 'iphonesimulator',
             'admission': inputs[ADMISSION], 'route_manifest': inputs[ROUTES],
             'actual_build_route': {'path': routes['path'], 'sha256': routes['sha256']},
             'final_product_source': binding, 'sdk_source_sha': config['source_sha'],
             'source_inputs': inputs, 'sdk_acceptance_inferred': False,
             'native_acceptance_inferred': False}
    return root / ADMISSION, proof


def execution_context(expected, *, prepare_only=False):
    """Record the actual invocation environment without inventing job admission."""
    hosted = os.environ.get('GITHUB_ACTIONS') == 'true'
    context = {'kind': ('github-actions' if hosted else
                        'source-preparation' if prepare_only else 'local-mac'),
               'authenticated_job_admission': False,
               'identity_scope': 'PROCESS_ENVIRONMENT_ONLY; workflow wrapper owns authenticated job admission'}
    if prepare_only:
        context['host_system'] = platform.system()
    if hosted:
        require(os.environ.get('GITHUB_REPOSITORY') == 'davidpovarsky/Maktabah'
                and os.environ.get('GITHUB_SHA') == expected
                and os.environ.get('EXPECTED_CHECKOUT_SHA') == expected
                and os.environ.get('RUNNER_OS') == 'macOS'
                and os.environ.get('RUNNER_ARCH') == 'ARM64'
                and re.fullmatch('[1-9][0-9]*', os.environ.get('GITHUB_RUN_ID', ''))
                and re.fullmatch('[1-9][0-9]*', os.environ.get('GITHUB_RUN_ATTEMPT', ''))
                and bool(os.environ.get('GITHUB_JOB')) and bool(os.environ.get('GITHUB_WORKFLOW_REF')),
                'Hosted full-v40 invocation lacks its exact current Apple job environment')
        context.update({name: os.environ[name] for name in (
            'GITHUB_REPOSITORY', 'GITHUB_SHA', 'GITHUB_RUN_ID', 'GITHUB_RUN_ATTEMPT',
            'GITHUB_JOB', 'GITHUB_WORKFLOW_REF', 'RUNNER_OS', 'RUNNER_ARCH')})
    return {'run_kind': ('source-preparation' if prepare_only else
                         'real-github-actions-mac' if hosted else 'real-local-mac'),
            'execution_context': context}
