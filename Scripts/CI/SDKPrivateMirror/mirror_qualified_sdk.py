"""One owned, sequential mirror of a genuinely completed original SDK run.

No app admission JSON is generated here. Original Anytype asset identities and
the later Maktabah app-source binding remain separate from this byte transport.
"""
import argparse
import hashlib
import importlib.util
import json
from pathlib import Path
import re
import shutil
import stat
import subprocess
import threading
import urllib.error
import urllib.request
import zipfile

SOURCE_REPO = 'davidpovarsky/anytype-swift'
MIRROR_REPO = 'davidpovarsky/Maktabah'
SOURCE_RELEASE = 462283820
BRANCH = 'codex/otzaria-wave1-sdk-shared-deps-20261129'
WORKFLOW = '.github/workflows/otzaria-current-original-sdk.yml'
CONTRACT = 'e32e9a46b7c7cfca96f853819b7363c51c45f52903306e344595c49480c20bf3'
NATIVE = '04e0ab2c916542597a40f3a84669cee7fc44d529'
RETAINER_SHA = '5ecd77d7175ef2d0c7610ce7decd5eafe3d831e909b73651a6c46766e51b243f'
ASSET_FIELDS = ('id', 'name', 'size', 'digest', 'state')
VARIANTS = {'debug-simulator': ('original-editor-framework', 'PASS_ORIGINAL_DEBUG_SDK', 10),
            'release-device': ('original-editor-release-iphoneos', 'PASS_ORIGINAL_RELEASE_DEVICE_SDK', 16),
            'release-simulator': ('original-editor-release-iphonesimulator', 'PASS_ORIGINAL_RELEASE_SIMULATOR_SDK', 16)}
TARGETS = {'debug-simulator': ('Debug-Anytype', 'iphonesimulator'),
           'release-device': ('Release-Anytype', 'iphoneos'),
           'release-simulator': ('Release-Anytype', 'iphonesimulator')}
INPUT_ROLES = {'framework_archive', 'framework_distribution', 'qualification', 'original_source',
               'hanlin_source', 'source_before', 'source_after', 'public_host_contract'}
RELEASE_INPUT_ROLES = {'production_input', 'release_execution', 'debug_producer_context',
                       'debug_qualification', 'native_adoption'}
SMALL_MEMBERS = ('SourceProvenance/ClangImportContext.json', 'SourceProvenance/Original-Package.resolved')
SMALL_MEMBER_LIMIT = 16 * 1024**2


def require(value, reason):
    if not value:
        raise RuntimeError(reason)


def sha(path):
    value = hashlib.sha256()
    with path.open('rb') as stream:
        for data in iter(lambda: stream.read(1024**2), b''):
            value.update(data)
    return value.hexdigest()


def exact_write(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    if path.exists():
        require(path.is_file() and not path.is_symlink() and path.read_bytes() == data, 'Existing owned metadata differs')
    else:
        with path.open('xb') as stream:
            stream.write(data)


def save(path, value):
    exact_write(path, (json.dumps(value, sort_keys=True, indent=2) + '\n').encode())


def api(endpoint, *extra):
    require(endpoint.startswith('repos/' + SOURCE_REPO + '/') or endpoint in ('repos/' + SOURCE_REPO,)
            or endpoint.startswith('repos/' + MIRROR_REPO + '/'), 'Foreign API repository')
    result = subprocess.run(['gh', 'api', endpoint, *extra], capture_output=True, timeout=180)
    require(result.returncode == 0, 'Authenticated source metadata request failed')
    return json.loads(result.stdout)


def source_assets():
    release = api(f'repos/{SOURCE_REPO}/releases/{SOURCE_RELEASE}')
    require(release['id'] == SOURCE_RELEASE and release['draft'] is True and release['published_at'] is None,
            'Original source release is not its unpublished draft')
    pages = api(f'repos/{SOURCE_REPO}/releases/{SOURCE_RELEASE}/assets?per_page=100', '--paginate', '--slurp')
    assets = {row['id']: row for page in pages for row in page}
    require(len(assets) == sum(len(page) for page in pages), 'Repeated original source asset identity')
    return release, assets


def reference(row):
    return {key: row[key] for key in ASSET_FIELDS}


def verify_reference(pin, assets):
    require(set(pin) == set(ASSET_FIELDS) and type(pin['id']) is int and pin['id'] > 0
            and type(pin['size']) is int and pin['size'] > 0 and pin['state'] == 'uploaded'
            and re.fullmatch('[A-Za-z0-9._-]+', pin['name'])
            and re.fullmatch('sha256:[a-f0-9]{64}', pin['digest'])
            and pin['id'] in assets and reference(assets[pin['id']]) == pin,
            'Original source asset reference differs from authenticated metadata')


def verify_current_source(pin):
    release = api(f'repos/{SOURCE_REPO}/releases/{SOURCE_RELEASE}')
    require(release['draft'] is True and release['published_at'] is None, 'Original source draft changed privacy')
    row = api(f'repos/{SOURCE_REPO}/releases/assets/{pin["id"]}')
    verify_reference(pin, {row['id']: row})


def anonymous_private(release_id):
    request = urllib.request.Request(f'https://api.github.com/repos/{MIRROR_REPO}/releases/{release_id}',
                                     headers={'Accept': 'application/vnd.github+json', 'User-Agent': 'Otzaria-private-retention-check'})
    try:
        with urllib.request.urlopen(request, timeout=60) as response:
            status = response.status
    except urllib.error.HTTPError as error:
        status = error.code
    require(status == 404, 'Exact authenticated SDK mirror must remain unavailable to anonymous access')
    return status


def local_source_asset(directory, pin):
    path = directory / 'assets' / (str(pin['id']) + '-' + pin['name'])
    require(path.is_file() and not path.is_symlink() and path.resolve() == path
            and path.stat().st_size == pin['size'] and 'sha256:' + sha(path) == pin['digest'],
            'Exported original JSON bytes differ from their exact source asset')
    return path


def validate_variant(variant, handoff, value, job, observation, packet, final, debug_context):
    """Bind transport roles to the actual immutable producer packet before upload."""
    job_name, status, count = VARIANTS[variant]
    configuration, platform = TARGETS[variant]
    packet_job = packet['job']  # This is the original admission-time snapshot, not a completed-job claim.
    require(packet['schema'] == 'otzaria.private-qualified-original-sdk/1'
            and packet['producer_kind'] == 'github-actions' and packet['artifact_kind'] == 'private-release-asset'
            and packet['repository'] == SOURCE_REPO and packet['source_sha'] == handoff['source_sha']
            and packet['source_tree'] == handoff['source_tree'] and packet['head_branch'] == BRANCH
            and packet['workflow_path'] == WORKFLOW and packet['run_id'] == handoff['run_id']
            and packet['run_attempt'] == 1 and packet['job_name'] == job_name
            and packet_job['id'] == value['job_id'] == job['id'] and packet_job['name'] == job_name
            and packet_job['run_id'] == handoff['run_id'] and packet_job['run_attempt'] == 1
            and packet_job['head_sha'] == handoff['source_sha']
            and packet['configuration'] == configuration and packet['platform'] == platform
            and packet['release_id'] == SOURCE_RELEASE and packet['draft'] is True
            and packet['archive_format'] == 'zip' and packet['archive_root'] == '.'
            and packet['status'] == status and packet['full_sdk_accepted'] is True
            and packet['editor_ui_accepted'] is False and packet['native_source_sha'] == NATIVE
            and str(packet['native_run_id']) == '46259857756',
            'Original packet identity, target or qualification differs from its actual variant')
    expected_inputs = INPUT_ROLES | (RELEASE_INPUT_ROLES if variant != 'debug-simulator' else set())
    require(set(packet['inputs']) == expected_inputs
            and packet['inputs']['public_host_contract']['digest'] == 'sha256:' + CONTRACT,
            'Original packet input role set or public contract differs')
    packet_pin = value['packet_asset']
    expected_roles = {**packet['inputs'], 'packet': packet_pin, 'raw_output_retention': packet['raw_output_retention']}
    require(observation['packet_asset'] == packet_pin, 'Completed observation names another packet')
    if variant == 'debug-simulator':
        require(debug_context is None, 'Debug packet cannot borrow a Release prerequisite')
    else:
        debug = handoff['variants']['debug-simulator']
        require(debug_context['schema'] == 'otzaria.actual-hosted-debug-sdk-producer/1'
                and debug_context['source_sha'] == handoff['source_sha']
                and debug_context['run_id'] == handoff['run_id'] and debug_context['run_attempt'] == 1
                and debug_context['packet_status'] == VARIANTS['debug-simulator'][1]
                and debug_context['packet_asset'] == debug['packet_asset']
                and debug_context['job']['id'] == debug['job_id']
                and debug_context['job']['status'] == 'completed'
                and debug_context['job']['conclusion'] == 'success'
                and observation['debug_job']['id'] == debug['job_id'],
                'Release prerequisite is not the exact same-source completed Debug packet')
        expected_roles['debug_packet'] = debug_context['packet_asset']
    require(len(expected_roles) == count and value['roles'] == expected_roles,
            'Exported roles do not equal the immutable original packet inputs')
    require(final['status'] == status and final['full_sdk_accepted'] is True
            and final['editor_ui_accepted'] is False and final['source_sha'] == handoff['source_sha']
            and str(final['run_id']) == str(handoff['run_id']) and final['run_attempt'] == 1
            and final['configuration'] == configuration and final['platform'] == platform
            and final['private_packet_asset'] == packet_pin
            and final['private_retention_asset'] == packet['raw_output_retention'],
            'Final auxiliary evidence is not bound to this exact packet and retention')


def preflight(directory):
    handoff = json.loads((directory / 'SOURCE_HANDOFF.json').read_bytes())
    require(handoff['status'] == 'ACTUAL_COMPLETED_ORIGINAL_SDK_SOURCE_HANDOFF'
            and set(handoff['variants']) == set(VARIANTS) and handoff['app_native_acceptance_granted'] is False,
            'No genuine complete three-job source handoff')
    run = api(f'repos/{SOURCE_REPO}/actions/runs/{handoff["run_id"]}')
    require(run['status'] == 'completed' and run['conclusion'] == 'success' and run['run_attempt'] == 1
            and run['event'] == 'push' and run['head_sha'] == handoff['source_sha']
            and run['head_branch'] == BRANCH and run['path'] == WORKFLOW, 'Original three-job run is not qualified')
    commit = api(f'repos/{SOURCE_REPO}/git/commits/{handoff["source_sha"]}')
    require(commit['tree']['sha'] == handoff['source_tree'], 'Original complete source tree differs')
    jobs = api(f'repos/{SOURCE_REPO}/actions/runs/{handoff["run_id"]}/jobs?per_page=100')['jobs']
    require(len(jobs) == 3 and {row['name'] for row in jobs} == {value[0] for value in VARIANTS.values()}
            and all(row['status'] == 'completed' and row['conclusion'] == 'success'
                    and row['head_sha'] == handoff['source_sha'] and row['run_attempt'] == 1 for row in jobs),
            'Original SDK job closure is incomplete')
    release, assets = source_assets()
    selected, observations = {}, {}
    for variant, value in handoff['variants'].items():
        job_name, status, count = VARIANTS[variant]
        job = next(row for row in jobs if row['name'] == job_name)
        require(value['job_id'] == job['id'] and len(value['roles']) == count, 'Variant job/role closure differs')
        observed = value['producer_observation']
        path = directory / observed['filename']
        require(path.parent == directory and path.stat().st_size == observed['bytes'] and sha(path) == observed['sha256'],
                'Original observation handoff bytes differ')
        observation = json.loads(path.read_bytes())
        require(observation['schema'] == 'otzaria.hosted-sdk-producer-observation/1'
                and observation['observation_kind'] == 'AUTHENTICATED_GITHUB_API'
                and observation['job']['id'] == job['id'] and observation['job']['conclusion'] == 'success'
                and observation['run']['id'] == handoff['run_id'] and observation['run']['conclusion'] == 'success',
                'Original completed observation differs')
        observations[variant] = path
        for role, pin in {**value['roles'], 'final_auxiliary': value['final_asset']}.items():
            verify_reference(pin, assets)
            prior = selected.setdefault(pin['id'], {'source': pin, 'uses': [], 'framework': role == 'framework_archive'})
            require(prior['source'] == pin and prior['framework'] == (role == 'framework_archive'),
                    'One original identity was assigned inconsistent asset roles')
            prior['uses'].append({'variant': variant, 'role': role})
            if role != 'framework_archive':
                require(pin['size'] <= 16 * 1024**2, 'Unbounded JSON handoff sidecar')
                local_source_asset(directory, pin)
        verify_reference(value['packet_asset'], assets)
        packet = json.loads(local_source_asset(directory, value['packet_asset']).read_bytes())
        final = json.loads(local_source_asset(directory, value['final_asset']).read_bytes())
        debug_context = None
        if variant != 'debug-simulator':
            pin = packet['inputs']['debug_producer_context']
            verify_reference(pin, assets)
            debug_context = json.loads(local_source_asset(directory, pin).read_bytes())
        validate_variant(variant, handoff, value, job, observation, packet, final, debug_context)
        qualification = json.loads(local_source_asset(directory, value['roles']['qualification']).read_bytes())
        expected = ('ACTUAL_ORIGINAL_RELEASE_DEVICE_BUILD_LINK_API_PLATFORM_PASS' if variant == 'release-device'
                    else 'ACTUAL_ORIGINAL_FRAMEWORK_EXTERNAL_IMPORT_LINK_RESOURCES_PASS')
        require(qualification['status'] == expected and qualification['phase'] == 'COMPLETE'
                and qualification['source_sha'] == handoff['source_sha']
                and qualification['original_framework_build'] == qualification['external_consumer_build'] == 'PASS'
                and qualification['same_toolchain_only'] is True and qualification['native_editor_ui_tests'] == 0
                and qualification['shared_runtime_ownership']['status'] == 'PASS_OBSERVED_SINGLE_SHARED_IMPLEMENTATIONS',
                'Original actual framework/external-consumer qualification is incomplete')
        retained = json.loads(local_source_asset(directory, value['roles']['raw_output_retention']).read_bytes())
        require(retained['source_sha'] == handoff['source_sha'] and str(retained['run_id']) == str(handoff['run_id'])
                and retained['release_id'] == SOURCE_RELEASE and retained['draft'] is True
                and retained['acceptance_inferred'] is False and retained['parts'],
                'Original raw retention identity or no-acceptance boundary differs')
        for pin in retained['parts']:
            verify_reference(pin, assets)
        require(sum(pin['size'] for pin in retained['parts']) == retained['compressed_bytes'], 'Original raw retention closure differs')
    return handoff, selected, observations, {'run': run, 'jobs': jobs, 'release': release, 'assets': list(assets.values())}


def readback(asset):
    process = subprocess.Popen(['gh', 'api', f'repos/{MIRROR_REPO}/releases/assets/{asset["id"]}',
                                '-H', 'Accept: application/octet-stream'], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    result, errors = {}, []
    def consume():
        value, size = hashlib.sha256(), 0
        try:
            while data := process.stdout.read(1024**2):
                value.update(data)
                size += len(data)
                require(size <= asset['size'], 'Mirror readback exceeds the source byte count')
            result.update(bytes=size, sha256=value.hexdigest())
        except BaseException as error:
            errors.append(error)
            process.kill()
    thread = threading.Thread(target=consume)
    thread.start()
    try:
        require(process.wait(timeout=1800) == 0, 'Authenticated mirror readback failed')
    finally:
        if process.poll() is None:
            process.kill()
            process.wait(timeout=30)
        thread.join(timeout=30)
        process.stdout.close()
    require(not thread.is_alive() and not errors, 'Mirror readback stream failed')
    return result


def retain_exact_framework_metadata(archive, entry, handoff, directory, output):
    """Retain two exact small members during the existing one-ZIP readback.

    This is byte retention only. The original consumer still verifies the complete
    restored header/module/binary closure before any app or SDK admission.
    """
    require(entry['framework'] and entry['uses']
            and all(use['role'] == 'framework_archive' for use in entry['uses']),
            'Small metadata retention requires the exact framework role')
    receipts = []
    with zipfile.ZipFile(archive, 'r') as source:
        for use in entry['uses']:
            variant = use['variant']
            roles = handoff['variants'][variant]['roles']
            require(roles['framework_archive'] == entry['source'], 'Metadata retention names another original archive')
            distribution = json.loads(local_source_asset(directory, roles['framework_distribution']).read_bytes())
            qualification = json.loads(local_source_asset(directory, roles['qualification']).read_bytes())
            for member in SMALL_MEMBERS:
                expected = distribution['files'][member]
                require(set(expected) == {'bytes', 'sha256'} and type(expected['bytes']) is int
                        and 0 < expected['bytes'] <= SMALL_MEMBER_LIMIT
                        and re.fullmatch('[a-f0-9]{64}', expected['sha256']),
                        'Small original metadata lacks a bounded exact distribution identity')
                matches = [info for info in source.infolist() if info.filename == member]
                require(len(matches) == 1, 'Original metadata member is missing or repeated')
                info = matches[0]
                mode = info.external_attr >> 16
                require(info.orig_filename == member and not info.is_dir() and not info.flag_bits & 1
                        and stat.S_IFMT(mode) in (0, stat.S_IFREG)
                        and info.file_size == expected['bytes']
                        and info.compress_type in (zipfile.ZIP_STORED, zipfile.ZIP_DEFLATED),
                        'Original metadata member is an alias, link, encrypted or differently bounded')
                with source.open(info, 'r') as stream:
                    raw = stream.read(SMALL_MEMBER_LIMIT + 1)
                require(len(raw) == expected['bytes'] and hashlib.sha256(raw).hexdigest() == expected['sha256'],
                        'Original metadata member differs from its distribution manifest')
                require(isinstance(json.loads(raw), dict), 'Original retained metadata is not a JSON object')
                if member == SMALL_MEMBERS[0]:
                    require(qualification['original_clang_declarations']['manifest_sha256'] == expected['sha256'],
                            'Original Clang metadata differs from its actual qualification')
                relative = Path('metadata') / variant / member
                exact_write(output / relative, raw)
                receipts.append({'variant': variant, 'archive_source_asset': entry['source'],
                    'distribution_source_asset': roles['framework_distribution'],
                    'qualification_source_asset': roles['qualification'], 'member': member,
                    'local_path': relative.as_posix(), **expected,
                    'scope': 'EXACT_SMALL_MEMBER_RETENTION_ONLY_NO_ADMISSION'})
    return receipts


def main():
    parser = argparse.ArgumentParser(__doc__)
    parser.add_argument('--source-handoff', type=Path, required=True)
    parser.add_argument('--target', required=True)
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--reviewed-retainer', type=Path, required=True)
    args = parser.parse_args()
    directory = args.source_handoff.resolve()
    output = args.output.resolve()
    require(re.fullmatch('[a-f0-9]{40}', args.target) and sha(args.reviewed_retainer) == RETAINER_SHA,
            'Mirror target or reviewed private publisher differs')
    handoff, selected, observations, live = preflight(directory)  # No mutation before genuine qualification.
    require(not output.exists(), 'Use a fresh owned mirror output; partial work remains identifiable')
    output.mkdir(parents=True)
    save(output / 'ORIGINAL_LIVE_OBSERVATION.json', live)
    exact_write(output / 'SOURCE_HANDOFF.json', (directory / 'SOURCE_HANDOFF.json').read_bytes())
    for path in observations.values():
        exact_write(output / path.name, path.read_bytes())
    spec = importlib.util.spec_from_file_location('reviewed_private_publisher', args.reviewed_retainer)
    retained = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(retained)
    mirror_api = retained.GitHub()
    mirror_api.readback = readback  # Windows pipes use a bounded dedicated reader thread.
    context = {'source_sha': args.target}
    tag = 'otzaria-sdk-mirror-' + handoff['source_sha'][:12] + '-run' + str(handoff['run_id'])
    release_id = retained.create_draft(mirror_api, context, tag)
    publisher = retained.Publisher(mirror_api, context, tag, release_id)
    save(output / 'DRAFT.json', publisher.current())
    anonymous_private(release_id)
    mirrored = {}
    for source_id, entry in sorted(selected.items(), key=lambda item: (item[1]['framework'], item[0])):
        pin = entry['source']
        verify_current_source(pin)
        if entry['framework']:
            metadata_bound = len(entry['uses']) * len(SMALL_MEMBERS) * SMALL_MEMBER_LIMIT
            require(shutil.disk_usage(output).free > pin['size'] + metadata_bound + 16 * 1024**2,
                    'Insufficient measured capacity for the one compressed framework and bounded metadata')
            path = output / ('temporary-framework-' + str(source_id) + '.zip')
            with path.open('xb') as stream:
                process = subprocess.run(['gh', 'api', f'repos/{SOURCE_REPO}/releases/assets/{source_id}',
                                          '-H', 'Accept: application/octet-stream'], stdout=stream,
                                         stderr=subprocess.DEVNULL, timeout=1800)
            require(process.returncode == 0 and path.stat().st_size == pin['size']
                    and 'sha256:' + sha(path) == pin['digest'], 'Downloaded original framework differs')
        else:
            path = output / 'sidecars' / (str(source_id) + '-' + pin['name'])
            exact_write(path, local_source_asset(directory, pin).read_bytes())
        small_metadata = (retain_exact_framework_metadata(path, entry, handoff, directory, output)
                          if entry['framework'] else [])
        proof = publisher.publish(path, str(source_id) + '-' + pin['name'])
        verify_current_source(pin)
        item = {'source': pin, 'mirror': proof['asset'], 'authenticated_readback': proof['authenticated_readback'],
                'uses': entry['uses'], 'retained_small_metadata': small_metadata}
        save(output / 'receipts' / (str(source_id) + '.json'), item)
        mirrored[source_id] = item
        if entry['framework']:
            path.unlink()  # Only this verified closed duplicate; both private originals remain durable.
        print(json.dumps({'source_asset_id': source_id, 'mirror_asset_id': proof['asset']['id'],
                          'bytes': pin['size'], 'status': 'EXACT_AUTHENTICATED_MIRROR_READBACK_PASS'}), flush=True)
    preflight(directory)
    publisher.current()
    anonymous_status = anonymous_private(release_id)
    closure = {'schema': 'otzaria.qualified-sdk-private-mirror-completion/1',
               'status': 'EXACT_QUALIFIED_SDK_ASSETS_MIRRORED_NO_APP_ACCEPTANCE',
               'source_repository': SOURCE_REPO, 'source_sha': handoff['source_sha'], 'source_tree': handoff['source_tree'],
               'source_run_id': handoff['run_id'], 'source_release_id': SOURCE_RELEASE,
               'mirror_repository': MIRROR_REPO, 'mirror_release_id': release_id, 'mirror_tag_name': tag,
               'mirror_target_commitish': args.target, 'draft': True, 'published_at': None,
               'anonymous_release_http_status': anonymous_status,
               'assets': mirrored, 'variants': handoff['variants'], 'actual_app_source_binding': 'PENDING_FINAL_PRODUCT_FREEZE',
               'source_asset_ids_relabelled': False, 'native_app_acceptance_inferred': False,
               'raw_multi_gigabyte_closure_copied': False, 'original_source_files_deleted': 0}
    save(output / 'MIRROR_CLOSURE.json', closure)
    closure_proof = publisher.publish(output / 'MIRROR_CLOSURE.json', 'MIRROR_CLOSURE.json')
    save(output / 'MIRROR_FINAL_OBSERVATION.json', {'release': publisher.current(), 'assets': publisher.assets(), 'closure': closure_proof})
    print(json.dumps({'status': closure['status'], 'release_id': release_id, 'closure_asset': closure_proof['asset'],
                      'source_assets_mirrored': len(mirrored)}), flush=True)


if __name__ == '__main__':
    main()
