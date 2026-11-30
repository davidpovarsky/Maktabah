#!/usr/bin/env python3
"""Run the original three MiniApps cases against one exact existing app build."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import runpy
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'build/artifacts/miniapps-current-runner'
REPOSITORY = 'davidpovarsky/Maktabah'
PRODUCER = '9565a9e4775901a4cee6f0402d7fd2978fab6612'
CONSUMER = '9bcdecfc829d446a773a78b249e894e204b1bcaa'
SELECTORS = {
    'OTZARIA_MINIAPPS_PRODUCER_INPUTS': 'Scripts/CI/otzaria-miniapps-native-9565-9bcdecfc-hosted.inputs.json',
    'ORIGINAL_EDITOR_HOSTED_ADMISSION': 'Scripts/CI/original-editor-hosted-debug-20261129.inputs.json',
}


def require(value, message):
    if not value:
        raise RuntimeError(message)


def digest(path):
    with Path(path).open('rb') as source:
        return hashlib.file_digest(source, 'sha256').hexdigest()


def write_once(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open('x', encoding='utf-8') as output:
        output.write(json.dumps(value, ensure_ascii=False, sort_keys=True, indent=2) + '\n')


def command(arguments, *, cwd=ROOT, environment=None, timeout=180):
    return subprocess.check_output(arguments, cwd=cwd, env=environment,
                                   text=True, timeout=timeout).strip()


def require_context(route_receipt=None):
    head = command(['git', 'rev-parse', 'HEAD'])
    require(re.fullmatch(r'[a-f0-9]{40}', head)
            and head == os.environ.get('EXPECTED_CHECKOUT_SHA') == os.environ.get('GITHUB_SHA'),
            'Current MiniApps requires the exact requested GitHub source')
    require(sys.platform == 'darwin' and os.environ.get('GITHUB_ACTIONS') == 'true'
            and os.environ.get('GITHUB_REPOSITORY') == REPOSITORY
            and os.environ.get('RUNNER_OS') == 'macOS' and os.environ.get('RUNNER_ARCH') == 'ARM64',
            'Current MiniApps execution requires its actual hosted Apple arm64 job')
    routes = runpy.run_path(str(ROOT / 'Scripts/CI/miniapps_private_input_routes.py'))
    selectors = dict(SELECTORS)
    selectors['OTZARIA_MINIAPPS_PRODUCER_INPUTS'] = routes['selected_input'](os.environ)
    require(all(os.environ.get(key) == path for key, path in selectors.items()),
            'Current MiniApps requires the explicit reviewed producer and Debug SDK inputs')
    require(not os.environ.get('FAITHFUL_RUNTIME27_RELEASE_MANIFEST')
            and not os.environ.get('FAITHFUL_DIAGNOSTIC_CASES'),
            'This original three-case lane cannot combine other native suites')
    admission = routes['admit'](ROOT, os.environ)
    if admission is not None and route_receipt is not None:
        route_receipt['private_input_route'] = admission
    return head


def require_fresh_artifacts(root):
    artifacts = root / 'build/artifacts'
    require(not artifacts.is_symlink(), 'Native output root must not be aliased')
    existing = [path for path in artifacts.iterdir()
                if path.name != 'miniapps-current-runner'] if artifacts.exists() else []
    require(not existing,
            'Prior suite artifacts must be retained separately; this lane requires a fresh native output root')
    owned = artifacts / 'miniapps-current-runner'
    require(not owned.is_symlink(), 'Current native output directory must not be aliased')


def hydrate_original_source(sdk, producer, consumer):
    before = command(['git', 'rev-parse', 'HEAD'], cwd=sdk)
    require(before == consumer == CONSUMER and producer == PRODUCER,
            'Producer hydration may not change the exact current consumer checkout')
    require(command(['git', 'remote', 'get-url', 'origin'], cwd=sdk)
            == 'https://github.com/davidpovarsky/hanlin-ai.git', 'Unexpected Hanlin object origin')
    require(not command(['git', 'status', '--porcelain', '--untracked-files=all'], cwd=sdk),
            'Preserve changed Hanlin files before any source hydration')
    environment = dict(os.environ, GIT_TERMINAL_PROMPT='0')
    # The original initializer intentionally fetches only sparse current packages.
    # Fetch complete immutable producer objects without changing its checkout.
    command(['git', 'fetch', '--depth=1', '--refetch', '--no-filter', '--no-write-fetch-head',
             '--no-auto-maintenance', 'origin', producer], cwd=sdk,
            environment=environment, timeout=600)
    environment['GIT_NO_LAZY_FETCH'] = '1'
    tree = command(['git', 'rev-parse', producer + '^{tree}'], cwd=sdk, environment=environment)
    rows = subprocess.check_output(['git', 'ls-tree', '-r', '-z', producer],
                                   cwd=sdk, env=environment, timeout=90)
    blobs = set()
    for row in rows.split(b'\0'):
        if row:
            metadata, _ = row.split(b'\t', 1)
            _, kind, oid = metadata.split()
            if kind == b'blob':
                blobs.add(oid.decode('ascii'))
    require(blobs, 'Original producer has no source blobs')
    ordered = sorted(blobs)
    result = subprocess.run(['git', 'cat-file', '--batch-check=%(objectname) %(objecttype)'],
        cwd=sdk, env=environment, input='\n'.join(ordered) + '\n', text=True,
        stdout=subprocess.PIPE, check=True, timeout=180)
    require(result.stdout.splitlines() == [oid + ' blob' for oid in ordered],
            'Some immutable producer blobs remain absent with lazy fetch disabled')
    require(command(['git', 'rev-parse', 'HEAD'], cwd=sdk) == before
            and not command(['git', 'status', '--porcelain', '--untracked-files=all'], cwd=sdk),
            'Original producer hydration changed the consumer checkout')
    return {'producer_source_sha': producer, 'producer_tree': tree,
            'available_unique_blobs_without_lazy_fetch': len(blobs),
            'consumer_source_sha_before': before, 'consumer_source_sha_after': before,
            'checkout_changed': False, 'native_cases_executed': 0}


def prepare_inputs():
    route_receipt = {}
    head = require_context(route_receipt)
    require_fresh_artifacts(ROOT)
    require(not (OUT / 'preparation.json').exists(), 'Existing preparation must not be overwritten')
    OUT.mkdir(parents=True, exist_ok=True)
    driver = runpy.run_path(str(ROOT / 'Scripts/CI/otzaria-miniapps-native.py'))
    context = driver['source_context']()
    config = driver['configuration']()
    command([sys.executable, 'Scripts/CI/prepare-hanlin-sdk.py', '--sha', CONSUMER,
             '--output', str(OUT / 'hanlin-source.json')], timeout=600)
    hydrated = hydrate_original_source(ROOT / 'Vendor/HanlinSDK',
                                       config['producer_source_sha'], config['consumer_sdk_source_sha'])
    write_once(OUT / 'producer-git-objects.json', hydrated)
    command([sys.executable, 'Scripts/CI/restore-miniapps-private-producer.py'], timeout=900)
    helper = runpy.run_path(str(ROOT / 'Scripts/CI/miniapps-local-producer.py'))
    _, manifest, archive = helper['validate_export'](
        config, ROOT / 'Vendor/HanlinSDK', driver['PRODUCER'], consumer_root=ROOT)
    require(driver['source_context']() == context, 'Source changed while preparing immutable MiniApps inputs')
    write_once(OUT / 'preparation.json', {
        'status': 'ORIGINAL_PRODUCER_INPUTS_READY_APP_BUILD_AND_NATIVE_NOT_RUN',
        'checkout_sha': head, 'source_context': context, 'hydrated_source': hydrated,
        'producer_archive_sha256': digest(archive),
        'original_producer_native_status': manifest['native_acceptance_status'],
        'app_builds_executed': 0, 'native_cases_executed': 0,
        'source_origin_rewritten': False, 'producer_codesign_verified': False,
        **route_receipt,
    })
    return 0


def require_existing_build(root, context):
    build_path = root / 'build/hq-stage2/result.json'
    build = json.loads(build_path.read_bytes())
    require(build.get('status') == 'SIMULATOR_BUILD_FOR_REAL_UI_PASS'
            and build.get('checkout_sha') == context['checkout_sha']
            and build.get('application_source_sha') == context['application_source_sha']
            and all(build.get('application_trees', {}).get(path) == value
                    for path, value in context['application_trees'].items()),
            'No actual matching immutable app and UI runner build')
    info = root / 'build/DerivedData/Build/Products/Debug-iphonesimulator/Maktabah.app/Info.plist'
    require(build.get('simulator_embedded_data_profile') == 'miniTest10'
            and digest(info) == build.get('built_app_info_sha256')
            and plistlib.loads(info.read_bytes()).get('OtzariaDefaultDataProfile') == 'miniTest10',
            'Existing app must have the unchanged miniTest10 profile embedded by its actual build')
    native = build.get('native_context', {})
    require(digest(root / 'Maktabah.xcodeproj/project.pbxproj') == native.get('generated_project_sha256')
            and digest(root / 'Maktabah.xcworkspace/contents.xcworkspacedata') == native.get('workspace_sha256'),
            'Generated original project or workspace changed after compilation')
    return build


def run_original_functions(driver):
    execution, collection = 1, 1
    errors = {}
    try:
        driver['prepare']()
        driver['export_built_products']()
        driver['restore_producer']()
        execution = driver['execute']()
    except BaseException as error:
        execution = 130 if isinstance(error, KeyboardInterrupt) else 1
        errors['execution_error'] = type(error).__name__ + ': ' + str(error)
    finally:
        try:
            collection = driver['collect']()
        except BaseException as error:
            collection = 130 if isinstance(error, KeyboardInterrupt) else 1
            errors['collection_error'] = type(error).__name__ + ': ' + str(error)
    return execution or collection, {'execution_exit_code': execution,
                                    'collection_exit_code': collection, **errors}


def preserve_original_build_audits(root, output):
    """Keep exact compiler-time audit files before the original helpers recheck."""
    destination = output / 'original-build-audits'
    destination.mkdir(parents=True, exist_ok=False)
    records = {}
    for name in ('actual-source-inputs.json', 'hanlin-sdk-inputs-after.json', 'hanlin-sdk-after.log'):
        source = root / 'build/hq-stage2' / name
        require(source.is_file() and not source.is_symlink() and source.resolve() == source,
                'Original completed build audit is missing or aliased: ' + name)
        raw = source.read_bytes()
        target = destination / name
        with target.open('xb') as stream:
            stream.write(raw)
        require(target.read_bytes() == raw and source.read_bytes() == raw,
                'Original build audit changed during preservation: ' + name)
        records[name] = {'bytes': len(raw), 'sha256': hashlib.sha256(raw).hexdigest()}
    write_once(destination / 'PRESERVATION.json', {
        'status': 'ORIGINAL_BUILD_AUDITS_PRESERVED_BEFORE_UNCHANGED_HELPER_RECHECKS',
        'files': records, 'original_result_or_compiler_log_modified': False,
    })


def run_existing_build():
    route_receipt = {}
    require_context(route_receipt)
    require_fresh_artifacts(ROOT)
    driver = runpy.run_path(str(ROOT / 'Scripts/CI/otzaria-miniapps-native.py'))
    context = driver['source_context']()
    prepared = json.loads((OUT / 'preparation.json').read_bytes())
    require(prepared.get('status') == 'ORIGINAL_PRODUCER_INPUTS_READY_APP_BUILD_AND_NATIVE_NOT_RUN'
            and prepared.get('source_context') == context
            and prepared.get('private_input_route') == route_receipt.get('private_input_route'),
            'Current native inputs differ from the exact pre-build preparation')
    build = require_existing_build(ROOT, context)
    preserve_original_build_audits(ROOT, OUT)
    hq = runpy.run_path(str(ROOT / 'Scripts/CI/hq-stage2-focused-apple.py'))
    hq['verify_actual_sources'](build)
    hq['prepare_original_hanlin'](json.loads(driver['BUILD_INPUTS'].read_bytes()), build, verify_only=True)
    driver['OUT'].mkdir(parents=True, exist_ok=False)
    (ROOT / 'build/artifacts/runtime27').mkdir(parents=True, exist_ok=False)
    code, result = run_original_functions(driver)
    outcome_path = driver['OUT'] / 'result.json'
    outcome = json.loads(outcome_path.read_bytes()) if outcome_path.is_file() else {}
    if not code and outcome.get('status') != 'ACTUAL_TWO_APP_CONSUMER_UI_EXECUTED_PASS':
        code = 1
        result['outcome_error'] = 'Original collector did not record complete actual MiniApps acceptance'
    write_once(OUT / 'runner-result.json', {
        'status': 'ORIGINAL_THREE_CASES_EXECUTED_PASS' if code == 0 else 'FAILED',
        'checkout_sha': context['checkout_sha'], 'exit_code': code, **result,
        'original_result_path': outcome_path.relative_to(ROOT).as_posix(),
        'original_result_sha256': digest(outcome_path) if outcome_path.is_file() else None,
        'app_builds_executed_by_wrapper': 0, 'producer_builds_executed_by_wrapper': 0,
        'full_native_release_acceptance': False, 'testflight_upload': False,
    })
    return code


if __name__ == '__main__':
    parser = argparse.ArgumentParser(__doc__)
    parser.add_argument('mode', choices=['prepare-inputs', 'run-existing-build'])
    options = parser.parse_args()
    os.chdir(ROOT)
    raise SystemExit(prepare_inputs() if options.mode == 'prepare-inputs' else run_existing_build())
