"""Intake the exact reviewed SDK-route packet into one new isolated Git branch.

No native or component controls run here. No canonical ref, source worktree,
stored Git configuration, SDK admission or actual runner descriptor is changed.
Execution requires the exact packet and controller SHA256 supplied by the owner.
"""
import argparse
import datetime
import hashlib
import io
import json
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import stat
import subprocess
import tarfile
import uuid

REPO = Path(r'C:\Users\DAVID\Code\Maktabah-release-completion-20261129.git')
WORKTREE = Path(r'C:\Users\DAVID\Code\Maktabah-system-sdk-runner-route-review-20261130')
BRANCH = 'codex/system-sdk-runner-route-review-20261130'
BASE = 'cfda7f576b19c4507597c1bd48f36747b3627e81'
EVIDENCE = Path(r'C:\Users\DAVID\Code\Maktabah-system-integration-evidence-20261130\sdk-runner-route-review-20261130')
REVIEW = 'Tests/HQ/system-integration/sdk-runner-route-review-20261130/'
DRAFTS = 'Tests/HQ/system-integration/source-review-drafts-20261130/'
INTAKE = REVIEW + 'INTAKE.json'
SOURCE_PINS = {
    'Scripts/CI/original_sdk_runner_route.py': '5506234c78d5a6932cae4e70ace69b2e9253da5abff674a9ecf19abfafef108e',
    'Scripts/CI/original_editor_hosted_admission.py': '93e0d4383540faca7f156b59a2450c1756147c3f1eb4a2c4e78c7b7aefa37a9c',
    'Scripts/CI/test-original-editor-hosted-admission.py': 'cfe04f1a2ddebd4e39d37eaf238fb00a83f3b4720bb869ec942e96097f239a26',
    'Scripts/CI/runtime27-original-editor-native.py': 'd9842c7d2072e4dac7db010c8bd30899a90425188ca941bbe20760ff926dee68',
    'Scripts/CI/test_original_editor_hosted_device_signature.py': 'b5cb31875f02985f813ec2863bf02ed27f34a4eae13eedebfdbde6ecda319d5d',
    'Scripts/CI/SDKPrivateMirror/prepare_hosted_admissions.py': '776e701f85ead67d84703bb1a6c8951916017ebffc7157374fe42f8ad7e8ef63',
    'Scripts/CI/SDKPrivateMirror/test_prepare_hosted_admissions.py': 'a7a26ca9703d9d7d5edcddef9876205055e057606769b2092606c9f7d3cf3496',
}
PROTECTED = {
    'codex/system-integration-20261130': BASE,
    'codex/system-stage2-20261130': '99e8ba876ecffd19572bec81935d4fcbec2b0543',
    'codex/system-stage3-20261130': '8d58be78e452bb5953c722ac2751358638fd55e8',
    'codex/system-stage4-20261130': '7ddeae47e00f1b7759a3e854288035799b6ab404',
    'codex/system-stage5-20261130': '278f948e508b2d94e7e73fa10b93f19b32d66ce9',
    'codex/system-stage6-20261130': '6b1a7b9431325e0c00cc04763011596723a04d96',
    'codex/system-surfaces-20261130': '6b1a7b9431325e0c00cc04763011596723a04d96',
}
PRODUCTS = ('Source', 'Vendor', 'Maktabah.xcodeproj', 'Maktabah-iOSNativeTests',
            'Maktabah-iOSUITests', 'Podfile', 'Podfile.lock', '.github/workflows')
APPROVED_REMOTES = ('https://github.com/davidpovarsky/Maktabah.git',
                    'https://github.com/davidpovarsky/Maktabah',
                    'git@github.com:davidpovarsky/Maktabah.git')


def require(value, message):
    if not value:
        raise RuntimeError(message)


def digest(raw):
    return hashlib.sha256(raw).hexdigest()


def encoded(value):
    return (json.dumps(value, indent=2, sort_keys=True) + '\n').encode()


def plain_path(path, *, exists=True):
    path = Path(path)
    require(path.is_absolute(), 'An exact absolute owned path is required')
    for current in reversed([path, *path.parents]):
        if os.path.lexists(current):
            info = current.lstat()
            require(not stat.S_ISLNK(info.st_mode)
                    and not (getattr(info, 'st_file_attributes', 0) & stat.FILE_ATTRIBUTE_REPARSE_POINT),
                    'A reviewed path has become an alias: ' + str(current))
    require(not exists or path.exists(), 'Missing reviewed path: ' + str(path))
    return path


def git(*args, worktree=False, input_bytes=None, allowed=(0,), timeout=90):
    where = ['-C', str(WORKTREE)] if worktree else ['--git-dir', str(REPO)]
    # Command-local text settings preserve exact reviewed bytes; no config is written.
    argv = ['git', '-c', 'core.autocrlf=false', '-c', 'core.eol=lf', *where, *args]
    env = os.environ.copy()
    env.update(GIT_ATTR_NOSYSTEM='1', GIT_OPTIONAL_LOCKS='0')
    result = subprocess.run(argv, input=input_bytes, stdout=subprocess.PIPE,
                            stderr=subprocess.PIPE, env=env, timeout=timeout)
    require(result.returncode in allowed,
            'Git operation refused: ' + repr(args) + '\n' + result.stderr.decode(errors='replace')[-3000:])
    return result.returncode, result.stdout


def protected_refs(*, remote=False):
    refs = ['refs/heads/' + branch for branch in PROTECTED]
    if remote:
        lines = git('ls-remote', '--heads', 'origin', *refs)[1].decode().splitlines()
        result = {ref.removeprefix('refs/heads/'): sha for sha, ref in (line.split() for line in lines)}
    else:
        result = {branch: git('rev-parse', 'refs/heads/' + branch)[1].decode().strip()
                  for branch in PROTECTED}
    require(result == PROTECTED, 'A protected phase ref differs from the approved handoff')
    return result


def product_objects(revision):
    result = {path: None for path in PRODUCTS}
    for line in git('ls-tree', revision, '--', *PRODUCTS)[1].decode().splitlines():
        metadata, path = line.split('\t', 1)
        mode, kind, object_id = metadata.split()
        require(path in result and result[path] is None, 'Unexpected protected tree entry')
        result[path] = {'mode': mode, 'kind': kind, 'git_object': object_id}
    return result


def base_record(path):
    row = git('ls-tree', BASE, '--', path)[1].decode().strip()
    if not row:
        return None
    metadata, actual = row.split('\t', 1)
    mode, kind, blob = metadata.split()
    require(actual == path and kind == 'blob' and mode in ('100644', '100755'),
            'Unexpected exact base entry')
    raw = git('cat-file', 'blob', blob)[1]
    return {'mode': mode, 'kind': kind, 'git_blob': blob,
            'bytes': len(raw), 'sha256': digest(raw)}


def packet_input(path, expected):
    raw = plain_path(path).read_bytes()
    require(len(raw) <= 2_000_000 and digest(raw) == expected, 'Approved intake packet differs')
    with tarfile.open(fileobj=io.BytesIO(raw), mode='r:gz') as archive:
        members = archive.getmembers()
        require(0 < len(members) < 30 and len({m.name for m in members}) == len(members),
                'Repeated or excessive packet members')
        require(all(m.isfile() and not m.pax_headers and 0 < m.size <= 1_000_000 for m in members),
                'Packet contains a non-regular, aliased or oversized member')
        values = {m.name: archive.extractfile(m).read() for m in members}
    manifest = json.loads(values.pop('PAYLOAD_MANIFEST.json'))
    require(manifest['schema'] == 'otzaria.sdk-runner-isolated-git-intake/1'
            and manifest['base'] == BASE and manifest['branch'] == BRANCH
            and manifest['worktree'] == str(WORKTREE), 'Unreviewed Git intake destination')
    rows = manifest['files']
    require(len(rows) == len({row['path'] for row in rows}) == len(values)
            and set(values) == {row['path'] for row in rows}, 'Packet membership changed')
    extra = {REVIEW + name for name in ('README.md', 'SOURCE_MANIFEST.json',
        'CONTROL_MANIFEST.json', 'controls-and-review.tar.gz', 'INTAKE_CONTROLLER.py')}
    extra |= {DRAFTS + name for name in ('README.md', 'MANIFEST.json',
        'r2-r5-source-review-drafts.tar.gz')}
    require(set(values) == set(SOURCE_PINS) | extra, 'Packet has an unapproved source or evidence path')
    for row in rows:
        name = row['path']
        path = PurePosixPath(name)
        require(path.as_posix() == name and not path.is_absolute() and '..' not in path.parts,
                'Unsafe packet-relative path')
        body = values[name]
        require(len(body) == row['bytes'] and digest(body) == row['sha256'], 'Packet file bytes differ')
        require(base_record(name) == row['before'], 'Exact Git preimage differs: ' + name)
        if name in SOURCE_PINS:
            require(row['sha256'] == SOURCE_PINS[name], 'Reviewed source checkpoint changed')
        else:
            require(row['before'] is None, 'Evidence would replace existing source')
    return manifest, values


def save(path, value):
    plain_path(path.parent)
    with path.open('xb') as stream:
        stream.write(encoded(value))
        stream.flush()
        os.fsync(stream.fileno())


def verify_commit(commit, parent, files):
    require(git('rev-parse', commit + '^')[1].decode().strip() == parent,
            'Unexpected committed review ancestry')
    changed = git('diff', '--no-renames', '--name-only', '-z', parent, commit)[1]
    paths = {name.decode() for name in changed.split(b'\0') if name}
    require(paths == set(files), 'Actual committed path set differs from the reviewed packet')
    for name, expected in files.items():
        row = git('ls-tree', commit, '--', name)[1].decode().strip()
        metadata, actual = row.split('\t', 1)
        mode, kind, object_id = metadata.split()
        require(actual == name and mode == '100644' and kind == 'blob',
                'Actual committed path mode/type differs: ' + name)
        require(git('cat-file', 'blob', object_id)[1] == expected,
                'Actual committed source or evidence bytes differ: ' + name)


def execute(packet, packet_sha, controller_sha):
    require(os.name == 'nt', 'This exact isolated intake is Windows-owned')
    require(digest(Path(__file__).read_bytes()) == controller_sha, 'Reviewed intake controller changed')
    plain_path(REPO)
    plain_path(WORKTREE, exists=False)
    require(not os.path.lexists(WORKTREE), 'Refusing an existing worktree path')
    require(git('rev-parse', '--is-bare-repository')[1].strip() == b'true', 'Unexpected common repository')
    require(git('rev-parse', BASE + '^{commit}')[1].decode().strip() == BASE, 'Base commit unavailable')
    origin = git('remote', 'get-url', 'origin')[1].decode().strip()
    require(origin in APPROVED_REMOTES, 'Unexpected repository remote')
    push_urls = git('remote', 'get-url', '--push', '--all', 'origin')[1].decode().splitlines()
    require(len(push_urls) == 1 and push_urls[0] in APPROVED_REMOTES,
            'Unexpected or multiple publication destinations')
    require(git('config', '--get', 'remote.origin.mirror', allowed=(0, 1))[1].strip() != b'true',
            'A mirror remote cannot receive this single review ref')
    require(git('show-ref', '--verify', '--quiet', 'refs/heads/' + BRANCH, allowed=(0, 1))[0] == 1,
            'Review branch already exists')
    require(not git('ls-remote', '--heads', 'origin', 'refs/heads/' + BRANCH)[1].strip(),
            'Remote review branch already exists')
    before_refs = protected_refs()
    before_remote = protected_refs(remote=True)
    before_products = product_objects(BASE)
    config_sha = digest((REPO / 'config').read_bytes())
    manifest, values = packet_input(packet, packet_sha)
    require(values[REVIEW + 'INTAKE_CONTROLLER.py'] == Path(__file__).read_bytes(),
            'Retained intake controller is not the actual reviewed controller')
    require(shutil.disk_usage(WORKTREE.parent).free >= 300_000_000,
            'Insufficient bounded space for sparse review worktree and receipts')
    plain_path(EVIDENCE, exists=False)
    EVIDENCE.mkdir(parents=True, exist_ok=True)
    evidence = EVIDENCE / ('intake-' + uuid.uuid4().hex)
    evidence.mkdir()
    record = {'schema': 'otzaria.sdk-runner-isolated-git-custody/1',
        'status': 'RUNNING', 'base': BASE, 'branch': BRANCH, 'worktree': str(WORKTREE),
        'packetSHA256': packet_sha, 'controllerSHA256': controller_sha,
        'sourceFiles': SOURCE_PINS, 'protectedRefsBefore': before_refs,
        'protectedRemoteRefsBefore': before_remote, 'protectedProductObjects': before_products,
        'originURL': origin, 'pushURL': push_urls[0],
        'commonConfigSHA256': config_sha, 'controlsReplayed': 0,
        'sdkAcceptance': False, 'nativeAcceptance': False, 'canonicalWrites': 0}
    save(evidence / 'PRECHECK.json', record)
    try:
        git('worktree', 'add', '--no-checkout', '-b', BRANCH, str(WORKTREE), BASE)
        actual_common = Path(git('rev-parse', '--path-format=absolute', '--git-common-dir',
                                worktree=True)[1].decode().strip())
        require(os.path.normcase(str(actual_common)) == os.path.normcase(str(REPO)),
                'New worktree uses a different common object repository')
        git('read-tree', BASE, worktree=True)
        tracked = git('ls-files', '-z', worktree=True)[1].split(b'\0')
        keep = set(SOURCE_PINS) | {'AGENTS.md', 'PROJECT_AGENT_GUIDANCE.md',
            'docs/architecture/UPSTREAM_INTEGRITY_POLICY.md', 'PROJECT_BOARD.md'}
        omitted = [name for name in tracked if name and name.decode() not in keep]
        git('update-index', '--skip-worktree', '-z', '--stdin', worktree=True,
            input_bytes=b'\0'.join(omitted) + b'\0')
        for encoded_name in tracked:
            if not encoded_name or encoded_name.decode() not in keep:
                continue
            name = encoded_name.decode()
            data = git('show', BASE + ':' + name)[1]
            path = WORKTREE / name
            path.parent.mkdir(parents=True, exist_ok=True)
            with path.open('xb') as out:
                out.write(data)
        git('update-index', '--refresh', worktree=True)
        require(not git('status', '--porcelain', '--untracked-files=all', worktree=True)[1].strip(),
                'New exact sparse base is not clean')
        for row in manifest['files']:
            path = WORKTREE / row['path']
            plain_path(path, exists=row['before'] is not None)
            if row['before'] is not None:
                require(digest(path.read_bytes()) == row['before']['sha256'], 'Physical preimage differs')
            else:
                require(not os.path.lexists(path), 'Unexpected new-path collision')
            path.parent.mkdir(parents=True, exist_ok=True)
            with path.open('wb' if row['before'] is not None else 'xb') as out:
                out.write(values[row['path']])
        names = sorted(values)
        git('add', '--', *names, worktree=True)
        staged = git('diff', '--cached', '--name-only', '-z', worktree=True)[1]
        require(set(staged.rstrip(b'\0').decode().split('\0')) == set(names), 'Staged source scope changed')
        for name in names:
            require(git('show', ':' + name, worktree=True)[1] == values[name], 'Staged bytes changed')
        git('commit', '-m', 'Preserve isolated SDK runner-route review and component evidence', worktree=True)
        source_commit = git('rev-parse', 'HEAD', worktree=True)[1].decode().strip()
        verify_commit(source_commit, BASE, values)
        require(product_objects(source_commit) == before_products, 'Product or workflow objects changed')
        require(protected_refs() == before_refs and protected_refs(remote=True) == before_remote,
                'A canonical phase moved during intake')
        require(digest((REPO / 'config').read_bytes()) == config_sha, 'Stored common Git configuration changed')
        require(not git('status', '--porcelain', '--untracked-files=all', worktree=True)[1].strip(),
                'Review source commit is not clean')
        record.update(status='SOURCE_COMMITTED_NOT_YET_PUSHED', sourceCommit=source_commit,
                      committedPaths=names, protectedRefsAfter=protected_refs())
        intake_bytes = encoded(record)
        save(WORKTREE / INTAKE, record)
        git('add', '--', INTAKE, worktree=True)
        require(git('diff', '--cached', '--name-only', worktree=True)[1].decode().strip() == INTAKE,
                'Custody commit would include another path')
        git('commit', '-m', 'Record exact isolated runner-route Git intake custody', worktree=True)
        head = git('rev-parse', 'HEAD', worktree=True)[1].decode().strip()
        verify_commit(head, source_commit, {INTAKE: intake_bytes})
        require(product_objects(head) == before_products, 'Custody commit changed a protected tree')
        require(not git('ls-remote', '--heads', 'origin', 'refs/heads/' + BRANCH)[1].strip(),
                'Review remote was concurrently created')
        require(git('remote', 'get-url', '--push', '--all', 'origin')[1].decode().splitlines() == push_urls,
                'Publication destination changed before push')
        # The empty expected value is create-only: any existing remote ref is refused.
        git('push', '--no-follow-tags', '--force-with-lease=refs/heads/' + BRANCH + ':',
            'origin', 'HEAD:refs/heads/' + BRANCH, worktree=True, timeout=180)
        expected_remote = head + '\trefs/heads/' + BRANCH
        require(git('ls-remote', '--heads', 'origin', 'refs/heads/' + BRANCH)[1].decode().strip() == expected_remote,
                'New review branch readback differs')
        require(not git('status', '--porcelain', '--untracked-files=all', worktree=True)[1].strip(),
                'Review branch is not clean after push')
        require(protected_refs() == before_refs and protected_refs(remote=True) == before_remote,
                'A canonical phase moved during publication')
        require(digest((REPO / 'config').read_bytes()) == config_sha, 'Stored Git configuration changed')
        record.update(status='CLEAN_PUSHED_ISOLATED_REVIEW_BRANCH', head=head,
                      remoteReadback=head, protectedRefsAfter=protected_refs())
    except BaseException as error:
        record.update(status='FAILED_RETAIN_OWNED_STATE', error={'type': type(error).__name__, 'message': str(error)})
        raise
    finally:
        record['finishedAt'] = datetime.datetime.now(datetime.timezone.utc).isoformat()
        record['freeBytes'] = shutil.disk_usage(WORKTREE.parent).free
        save(evidence / 'RESULT.json', record)
        print(json.dumps({'status': record['status'], 'result': str(evidence / 'RESULT.json'),
            'resultSHA256': digest((evidence / 'RESULT.json').read_bytes()),
            'head': record.get('head'), 'sourceCommit': record.get('sourceCommit')}), flush=True)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--packet', type=Path, required=True)
    parser.add_argument('--packet-sha256', required=True)
    parser.add_argument('--controller-sha256', required=True)
    parser.add_argument('--execute', action='store_true', required=True)
    args = parser.parse_args()
    require(re.fullmatch('[a-f0-9]{64}', args.packet_sha256)
            and re.fullmatch('[a-f0-9]{64}', args.controller_sha256), 'Exact reviewed hashes are required')
    execute(args.packet, args.packet_sha256, args.controller_sha256)
