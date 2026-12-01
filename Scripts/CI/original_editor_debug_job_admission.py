"""One explicitly reviewed successful Debug job in an unsuccessful workflow.

This is a consumer scope, not a replacement producer or a successful-run claim.
Every original hosted, source, ownership, binary and application predicate still
runs.  The exact historical packet remains unchanged; its in-progress snapshot
is corroborated by separately retained completed-job metadata.  This selector
cannot enter the full-three, Release, device or archive routes.
"""
import json


FIELD = 'successful_debug_job_scope'
SOURCE_SHA = '38d217775b3ef8ec82d76ac82699db339708c265'
SOURCE_TREE = 'd1eb1c9a9b0745c72e24c2614026261abc74c277'
SOURCE_REVIEW_SHA256 = '658677593baf6b7a167828ed6c65dbe232ee5a85deca6ba90e9728f89c675cd0'
REPOSITORY = 'davidpovarsky/anytype-swift'
REPOSITORY_ID = 1289863025
RUN_ID = 46588607805
JOB_ID = 142440544804
RELEASE_ID = 462283820
BRANCH = 'codex/otzaria-wave1-sdk-shared-deps-20261129'
WORKFLOW = '.github/workflows/otzaria-current-original-sdk.yml'
SELECTOR = {
    'schema': 'otzaria.successful-debug-job-consumer-scope/1',
    'status': 'EXACT_SUCCESSFUL_DEBUG_JOB_ONLY',
    'workflow_conclusion': 'failure',
    'job_conclusion': 'success',
    'release_simulator_accepted': False,
    'release_device_accepted': False,
    'archive_accepted': False,
    'app_native_acceptance_granted': False,
}
# These immutable identities were read through the original authenticated
# private transport.  A new source/job needs its own review, never this marker.
_PREFIX = 'original-sdk-debug-46588607805-38d217775b3e-'
_ASSETS = {
    'packet': (816196836, 'PACKET.json', 8075,
               '14fbe4446708cba4d0ea5c8b942b3c8782d52fe7885aacdc1280475b431657f8'),
    'framework_archive': (816189975, 'framework.zip', 492777389,
                          'cfef3d006bf1fa2ccd8a0fd90ca5dc97e1b9460dd82617566480695ad7d4e32d'),
    'framework_distribution': (816190654, 'framework_distribution.json', 1595863,
                               'a2fad72d9935d59e99f42591f55f06a6be93469ef0454ad5c7bef0f8f4991916'),
    'qualification': (816190743, 'qualification.json', 1815044,
                      '6c8b9857db363378237f1cec150ff3fe1fc90471f0077adce464c69d7d8236d1'),
    'original_source': (816190864, 'original_source.json', 16036,
                        '567a003b883073de5a51e22affac296c096ba2d1a5e743627f7ffe43bc187fae'),
    'hanlin_source': (816190978, 'hanlin_source.json', 843237,
                      '1f997b1fe7fae6715e80f752656d63f314cd2c9f3c3abfa67cdc85af07ecdc5c'),
    'source_before': (816191126, 'source_before.json', 443191,
                      'e902d9b86d0de618d7a23ce6ea70ae2e228103be0d6289a8f848543dbd3408ec'),
    'source_after': (816191253, 'source_after.json', 443191,
                     'e902d9b86d0de618d7a23ce6ea70ae2e228103be0d6289a8f848543dbd3408ec'),
    'public_host_contract': (816191369, 'public_host_contract.json', 36363,
                             'e32e9a46b7c7cfca96f853819b7363c51c45f52903306e344595c49480c20bf3'),
    'raw_output_retention': (816196696, 'RETENTION.json', 747,
                             '7a505110848df7d8c05abaa11e9eba5203e6bcf0f624ea3790cdf00d7795a4f9'),
}
SOURCE_ASSETS = {
    role: {'id': identifier, 'name': _PREFIX + suffix, 'size': size,
           'digest': 'sha256:' + sha256, 'state': 'uploaded'}
    for role, (identifier, suffix, size, sha256) in _ASSETS.items()
}
FINAL_ASSET = {'id': 816196940, 'name': _PREFIX + 'FINAL.json', 'size': 8947,
               'digest': 'sha256:8db3e271e371214c36645efeeef73055c7f65db773ceb5be623b1120e494bd70',
               'state': 'uploaded'}


def require(value, message):
    if not value:
        raise RuntimeError(message)


def identical(value, expected):
    """JSON equality without Python's bool/int equivalence."""
    return json.dumps(value, sort_keys=True, separators=(',', ':')) == json.dumps(
        expected, sort_keys=True, separators=(',', ':'))


def workflow_conclusion(config):
    """The original whole-run success contract remains the unmarked default."""
    if FIELD not in config:
        return 'success'
    require(identical(config[FIELD], SELECTOR), 'Unreviewed successful Debug job selector')
    expected = {
        'schema': 3, 'hosted_input_schema': 'otzaria.hosted-original-editor-input/1',
        'producer_kind': 'github-actions', 'artifact_kind': 'private-release-asset',
        'repository': REPOSITORY, 'repository_id': REPOSITORY_ID,
        'source_sha': SOURCE_SHA, 'source_tree': SOURCE_TREE,
        'run_id': RUN_ID, 'run_attempt': 1, 'job_id': JOB_ID,
        'head_branch': BRANCH, 'workflow_path': WORKFLOW,
        'job_name': 'original-editor-framework', 'variant': 'debug-simulator',
        'configuration': 'Debug', 'platform': 'iphonesimulator', 'architectures': ['arm64'],
        'current_hosted_ownership': {
            'schema': 'otzaria.current-hosted-ownership-admission/1',
            'source_review_sha256': SOURCE_REVIEW_SHA256,
        },
    }
    require(all(identical(config.get(key), value) for key, value in expected.items()),
            'Successful Debug scope requires its exact reviewed source, job and Simulator target')
    require(not ({'signing_team_id', 'control_sha', 'hosted_execution_sha256', 'hosted_receipts',
                  'release_device_accepted', 'release_simulator_accepted', 'archive_accepted'} & set(config)),
            'Successful Debug scope cannot borrow Release, device or archive inputs')
    assets = config.get('hosted_transport', {}).get('assets', {})
    require(set(assets) == set(SOURCE_ASSETS)
            and all(identical(assets[role].get('source'), pin) for role, pin in SOURCE_ASSETS.items()),
            'Successful Debug scope changed an immutable original private asset')
    return 'failure'


def producer_proof(config, packet, observed):
    if FIELD not in config:
        return {}
    require(workflow_conclusion(config) == 'failure', 'Missing explicit successful Debug job scope')
    run, job, release = (observed.get(key, {}) for key in ('run', 'job', 'release'))
    require(identical({key: run.get(key) for key in ('id', 'run_attempt', 'status', 'conclusion')},
                      {'id': RUN_ID, 'run_attempt': 1, 'status': 'completed', 'conclusion': 'failure'})
            and identical({key: job.get(key) for key in ('id', 'run_id', 'run_attempt', 'status', 'conclusion')},
                          {'id': JOB_ID, 'run_id': RUN_ID, 'run_attempt': 1,
                           'status': 'completed', 'conclusion': 'success'}),
            'Successful Debug scope must preserve the actual failed run and completed successful job')
    require(job.get('runner_id') == 1000028134
            and job.get('runner_name') == 'GitHub Actions 1000028134'
            and job.get('runner_group_name') == 'GitHub Actions' and job.get('labels') == ['xcode-27']
            and job.get('started_at') == '2026-12-01T06:12:09Z'
            and job.get('completed_at') == '2026-12-01T07:01:43Z',
            'Successful Debug scope changed the actual completed hosted job')
    require(identical(release.get('id'), RELEASE_ID)
            and release.get('tag_name') == 'otzaria-hosted-abi-inputs-20261129-70cc7fe2'
            and release.get('target_commitish') == '52a62b04817d279ed560396fa5f57a1662372ace'
            and packet.get('job', {}).get('status') == 'in_progress'
            and packet.get('job', {}).get('conclusion') is None,
            'Successful Debug scope changed its original draft or admission-time packet snapshot')
    return {FIELD: dict(SELECTOR), 'workflow_status': run['status'],
            'workflow_conclusion': run['conclusion'], 'job_status': job['status'],
            'job_conclusion': job['conclusion'],
            'packet_job_snapshot_status': packet['job']['status'],
            'completed_job_corroboration': config['producer_observation']}


def reject_full_three_route(config):
    require(FIELD not in config,
            'A successful Debug job scope cannot enter the full-three Release/device/archive route')
