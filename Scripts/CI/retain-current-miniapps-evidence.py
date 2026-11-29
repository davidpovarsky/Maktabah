#!/usr/bin/env python3
"""Retain this dedicated MiniApps job's observed files in an unpublished draft.

Transport success grants no native acceptance. Original results remain unchanged
inside the complete artifact closure, including failed or incomplete execution.
"""
from datetime import datetime, timezone
import hashlib
import io
import json
import os
from pathlib import Path, PurePosixPath
import platform
import re
import selectors
import shutil
import stat
import subprocess
import tarfile
import time

REPOSITORY = 'davidpovarsky/Maktabah'
ROOT = Path(__file__).resolve().parents[2]
SCRIPT = 'Scripts/CI/retain-current-miniapps-evidence.py'
WORKFLOW = '.github/workflows/otzaria-current-miniapps-native.yml'
DISCOVERY_BRANCH = 'codex/otzaria-current-miniapps-native-20261129'
PART_BYTES = 512 * 1024**2
HQ_SUFFIXES = {'.json', '.log', '.txt'}
FORBIDDEN_COMPONENTS = {'.git', '.ssh', '.aws', '.azure', '.gnupg', '.netrc', '.npmrc', '.pypirc', '.env'}
FORBIDDEN_SUFFIXES = {'.p8', '.p12', '.pfx', '.pem', '.key'}
ASSET_KEYS = ('id', 'name', 'size', 'digest', 'state')


def require(value, reason):
    if not value:
        raise RuntimeError(reason)


def digest(path):
    value = hashlib.sha256()
    with Path(path).open('rb') as stream:
        for data in iter(lambda: stream.read(1024**2), b''):
            value.update(data)
    return value.hexdigest()


def write_new(path, value):
    with path.open('x', encoding='utf-8') as stream:
        json.dump(value, stream, sort_keys=True, indent=2)
        stream.write('\n')


def git(root, *arguments):
    return subprocess.check_output(['git', '-C', str(root), *arguments], timeout=90).decode().strip()


def identity(root, environment, run):
    head = git(root, 'rev-parse', 'HEAD')
    event, ref = environment.get('GITHUB_EVENT_NAME'), environment.get('GITHUB_REF', '')
    require(event == 'workflow_dispatch' or
            (event == 'push' and ref == 'refs/heads/' + DISCOVERY_BRANCH),
            'Retention allows manual dispatch or only the exact owned discovery push')
    require(environment.get('GITHUB_ACTIONS') == 'true'
            and environment.get('GITHUB_REPOSITORY') == REPOSITORY
            and environment.get('RUNNER_OS') == 'macOS' and environment.get('RUNNER_ARCH') == 'ARM64'
            and re.fullmatch('[a-f0-9]{40}', head)
            and head == environment.get('EXPECTED_CHECKOUT_SHA') == environment.get('GITHUB_SHA'),
            'Private retention requires the exact authorized hosted Apple checkout')
    numbers = {}
    for name in ('GITHUB_RUN_ID', 'GITHUB_RUN_ATTEMPT'):
        value = environment.get(name, '')
        require(re.fullmatch('[1-9][0-9]*', value), 'Missing actual run or attempt identity')
        numbers[name] = int(value)
    workflow_ref = environment.get('GITHUB_WORKFLOW_REF', '')
    require(ref.startswith('refs/heads/') and len(ref) > len('refs/heads/')
            and workflow_ref == REPOSITORY + '/' + WORKFLOW + '@' + ref
            and environment.get('GITHUB_JOB'), 'Missing or different pinned workflow/job identity')
    workflow = WORKFLOW
    inputs = {}
    for name in (SCRIPT, workflow):
        path = root / name
        require(path.is_file() and not path.is_symlink() and path.resolve() == path,
                'Retainer or workflow input is aliased')
        raw = path.read_bytes()
        require(raw == subprocess.check_output(['git', '-C', str(root), 'show', 'HEAD:' + name], timeout=90),
                'Retainer or workflow differs from its committed execution source')
        inputs[name] = {'bytes': len(raw), 'sha256': hashlib.sha256(raw).hexdigest()}
    require(run.get('id') == numbers['GITHUB_RUN_ID'] and run.get('run_attempt') == numbers['GITHUB_RUN_ATTEMPT']
            and run.get('head_sha') == head and run.get('event') == event
            and run.get('head_branch') == ref.removeprefix('refs/heads/')
            and run.get('path') == workflow
            and run.get('repository', {}).get('full_name') == REPOSITORY
            and run.get('head_repository', {}).get('full_name') == REPOSITORY,
            'Authenticated current GitHub run differs from the actual checkout/workflow')
    return {'repository': REPOSITORY, 'source_sha': head, 'run_id': numbers['GITHUB_RUN_ID'],
            'run_attempt': numbers['GITHUB_RUN_ATTEMPT'], 'job': environment['GITHUB_JOB'],
            'event': event, 'head_branch': run['head_branch'],
            'workflow_path': workflow, 'workflow_ref': workflow_ref, 'execution_inputs': inputs}


def credential_name(path):
    return (any(part.casefold() in FORBIDDEN_COMPONENTS for part in path.parts)
            or path.suffix.casefold() in FORBIDDEN_SUFFIXES
            or path.name.casefold().startswith('authkey_'))


def inventory(root):
    """Complete artifacts; only direct HQ diagnostic files, never general cache."""
    artifacts, hq = root / 'build/artifacts', root / 'build/hq-stage2'
    result = {}

    def add(path, allowed, recurse):
        require(not credential_name(path.relative_to(root)), 'Credential/source-control path cannot enter retention')
        info = path.lstat()
        relative = path.relative_to(root).as_posix()
        row = {'path': relative, 'mode': stat.S_IMODE(info.st_mode), 'mtime_ns': info.st_mtime_ns,
               'inode': info.st_ino}
        require(not row['mode'] & ~0o777, 'Privileged file mode cannot enter retention')
        if stat.S_ISLNK(info.st_mode):
            target = os.readlink(path)
            require(not Path(target).is_absolute() and path.resolve(strict=True).is_relative_to(allowed),
                    'Artifact link leaves the explicit retained artifact root')
            row.update(kind='symlink', target=target)
        elif stat.S_ISREG(info.st_mode):
            require(path.resolve() == path, 'Artifact file has an aliased parent')
            row.update(kind='file', bytes=info.st_size, sha256=digest(path))
        elif stat.S_ISDIR(info.st_mode):
            require(path.resolve() == path, 'Artifact directory has an aliased parent')
            row.update(kind='directory')
        else:
            raise RuntimeError('Special file cannot enter private evidence retention')
        require(relative not in result, 'Repeated artifact inventory member')
        result[relative] = row
        if row['kind'] == 'directory' and recurse:
            for child in sorted(path.iterdir()):
                add(child, allowed, True)

    if artifacts.exists() or artifacts.is_symlink():
        require(artifacts.is_dir() and not artifacts.is_symlink() and artifacts.resolve() == artifacts,
                'Original artifact root is aliased')
        add(artifacts, artifacts, True)
    if hq.exists() or hq.is_symlink():
        require(hq.is_dir() and not hq.is_symlink() and hq.resolve() == hq, 'Original HQ diagnostic root is aliased')
        for path in sorted(hq.iterdir()):
            if path.suffix in HQ_SUFFIXES:
                require(path.is_file() and not path.is_symlink(), 'HQ diagnostic entry is not a regular direct file')
                add(path, hq, False)
    require(any(row['kind'] == 'file' for row in result.values()), 'No actual output files exist to retain')
    return result


class GitHub:
    def request(self, endpoint, method='GET', payload=None):
        require(endpoint.startswith('repos/' + REPOSITORY + '/'), 'Foreign retention repository')
        command = ['gh', 'api', '--method', method, endpoint]
        data = None
        if payload is not None:
            command += ['--input', '-']
            data = json.dumps(payload).encode()
        completed = subprocess.run(command, input=data, capture_output=True, timeout=120)
        require(completed.returncode == 0, 'Authenticated GitHub metadata request failed')
        return json.loads(completed.stdout)

    def paged(self, endpoint):
        rows, page = [], 1
        while True:
            part = self.request(endpoint + '?per_page=100&page=' + str(page))
            require(isinstance(part, list), 'GitHub list response differs')
            rows.extend(part)
            if len(part) < 100:
                return rows
            page += 1

    def upload(self, release_id, path, name):
        command = ['gh', 'api', '--method', 'POST',
                   'https://uploads.github.com/repos/' + REPOSITORY + '/releases/' + str(release_id) + '/assets?name=' + name,
                   '-H', 'Content-Type: application/octet-stream', '--input', str(path)]
        completed = subprocess.run(command, capture_output=True, timeout=1800)
        require(completed.returncode == 0, 'Private draft upload failed; original output files remain retained')
        return json.loads(completed.stdout)

    def readback(self, asset):
        process = subprocess.Popen(['gh', 'api', 'repos/' + REPOSITORY + '/releases/assets/' + str(asset['id']),
                                    '-H', 'Accept: application/octet-stream'],
                                   stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        value, size, deadline = hashlib.sha256(), 0, time.monotonic() + 1800
        selector = selectors.DefaultSelector()
        selector.register(process.stdout, selectors.EVENT_READ)
        try:
            while True:
                require(time.monotonic() < deadline, 'Authenticated asset readback timed out')
                if not selector.select(timeout=min(15, max(0, deadline - time.monotonic()))):
                    continue
                data = os.read(process.stdout.fileno(), 1024**2)
                if not data:
                    break
                value.update(data)
                size += len(data)
                require(size <= asset['size'], 'Private readback exceeds the uploaded byte count')
            require(process.wait(timeout=30) == 0, 'Authenticated asset readback failed')
        finally:
            selector.close()
            process.stdout.close()
            if process.poll() is None:
                process.kill()
                process.wait(timeout=30)
        return {'bytes': size, 'sha256': value.hexdigest()}


def release_guard(value, context, tag, release_id=None):
    require(type(value.get('id')) is int and value['id'] > 0
            and (release_id is None or value['id'] == release_id)
            and value.get('draft') is True and 'published_at' in value and value['published_at'] is None
            and value.get('tag_name') == tag and value.get('target_commitish') == context['source_sha'],
            'Evidence release must remain the exact unpublished current-source draft')
    return value


def create_draft(api, context, tag):
    require(not any(row.get('tag_name') == tag for row in api.paged('repos/' + REPOSITORY + '/releases')),
            'This source/run/attempt draft already exists; replacement is forbidden')
    commit = api.request('repos/' + REPOSITORY + '/commits/' + context['source_sha'])
    require(commit.get('sha') == context['source_sha'], 'Exact current source is not published in its owned repository')
    value = api.request('repos/' + REPOSITORY + '/releases', 'POST',
                        {'tag_name': tag, 'target_commitish': context['source_sha'], 'name': tag,
                         'draft': True, 'prerelease': False, 'generate_release_notes': False,
                         'body': 'Private observed MiniApps evidence. Retention is not native or release acceptance.'})
    release_guard(value, context, tag)
    require(sum(row.get('tag_name') == tag for row in api.paged('repos/' + REPOSITORY + '/releases')) == 1,
            'Concurrent draft creation produced an ambiguous release')
    return value['id']


class Publisher:
    def __init__(self, api, context, tag, release_id):
        self.api, self.context, self.tag, self.release_id = api, context, tag, release_id

    def current(self):
        return release_guard(self.api.request('repos/' + REPOSITORY + '/releases/' + str(self.release_id)),
                             self.context, self.tag, self.release_id)

    def assets(self):
        return self.api.paged('repos/' + REPOSITORY + '/releases/' + str(self.release_id) + '/assets')

    def publish(self, path, name):
        require(re.fullmatch('[A-Za-z0-9][A-Za-z0-9._-]*', name), 'Unsafe private asset name')
        require(path.is_file() and not path.is_symlink() and path.resolve() == path,
                'Private upload input must be a canonical regular file')
        self.current()
        require(not any(row.get('name') == name for row in self.assets()), 'Private asset replacement is forbidden')
        size, sha = path.stat().st_size, digest(path)
        row = self.api.upload(self.release_id, path, name)
        expected = {key: row.get(key) for key in ASSET_KEYS}
        require(type(expected['id']) is int and expected['id'] > 0 and expected['name'] == name
                and expected['state'] == 'uploaded' and type(expected['size']) is int and expected['size'] == size
                and expected['digest'] == 'sha256:' + sha, 'Uploaded private asset metadata differs')
        actual = self.api.readback(expected)
        require(actual == {'bytes': size, 'sha256': sha}, 'Authenticated uploaded-byte readback differs')
        self.current()
        matches = [item for item in self.assets() if item.get('id') == expected['id'] or item.get('name') == name]
        require(len(matches) == 1 and {key: matches[0].get(key) for key in ASSET_KEYS} == expected,
                'Private asset identity changed during authenticated readback')
        require(path.stat().st_size == size and digest(path) == sha, 'Local output changed during its private upload')
        return {'asset': expected, 'authenticated_readback': actual}


class Parts(io.RawIOBase):
    def __init__(self, directory, prefix, publisher, limit=PART_BYTES):
        require(type(limit) is int and 0 < limit <= PART_BYTES, 'Unbounded evidence part size')
        self.directory, self.prefix, self.publisher, self.limit = directory, prefix, publisher, limit
        self.parts, self.stream, self.path = [], None, None
        self.position, self.size, self.hash = 0, 0, hashlib.sha256()

    def writable(self):
        return True

    def tell(self):
        return self.position

    def write(self, data):
        self.hash.update(data)
        view = memoryview(data)
        while view:
            if self.stream is None:
                self.path = self.directory / (self.prefix + '.tar.gz.part%04d' % (len(self.parts) + 1))
                self.stream = self.path.open('xb')
                self.size = 0
            count = min(len(view), self.limit - self.size)
            require(shutil.disk_usage(self.directory).free > count, 'Insufficient capacity for the next owned archive chunk')
            self.stream.write(view[:count])
            self.position += count
            self.size += count
            view = view[count:]
            if self.size == self.limit:
                self.finish_part()
        return len(data)

    def finish_part(self):
        if self.stream is not None:
            self.stream.close()
            self.stream = None
            proof = self.publisher.publish(self.path, self.path.name)
            self.parts.append(proof)
            write_new(self.directory / ('part-%04d.json' % len(self.parts)), proof)
            # Only this closed temporary part, after exact authenticated readback.
            self.path.unlink()


class CheckedReader:
    def __init__(self, stream):
        self.stream, self.hash, self.size = stream, hashlib.sha256(), 0

    def read(self, count):
        data = self.stream.read(count)
        self.hash.update(data)
        self.size += len(data)
        return data


def archive(root, entries, parts):
    with tarfile.open(fileobj=parts, mode='w|gz', compresslevel=3) as output:
        for name, row in sorted(entries.items()):
            path = root / name
            observed = path.lstat()
            require(observed.st_ino == row['inode'] and observed.st_mtime_ns == row['mtime_ns']
                    and stat.S_IMODE(observed.st_mode) == row['mode'], 'Actual output changed before archival')
            member = tarfile.TarInfo(name)
            member.mode, member.mtime = row['mode'], row['mtime_ns'] // 10**9
            if row['kind'] == 'directory':
                require(path.is_dir() and not path.is_symlink(), 'Artifact directory changed kind')
                member.type = tarfile.DIRTYPE
                output.addfile(member)
            elif row['kind'] == 'symlink':
                require(path.is_symlink() and os.readlink(path) == row['target'], 'Artifact link changed')
                member.type, member.linkname = tarfile.SYMTYPE, row['target']
                output.addfile(member)
            else:
                require(path.is_file() and not path.is_symlink() and observed.st_size == row['bytes'],
                        'Actual output file changed kind or size')
                member.size = row['bytes']
                with path.open('rb') as source:
                    reader = CheckedReader(source)
                    output.addfile(member, reader)
                    require(reader.size == row['bytes'] and reader.hash.hexdigest() == row['sha256']
                            and not source.read(1), 'Archived bytes differ from the original file inventory')
    parts.finish_part()


def main():
    require(platform.system() == 'Darwin' and platform.machine() == 'arm64'
            and bool(os.environ.get('GH_TOKEN')), 'Actual authorized hosted Apple retention is required')
    root = ROOT.resolve()
    require(root == ROOT, 'Current checkout is aliased')
    api = GitHub()
    run_id = os.environ.get('GITHUB_RUN_ID', '')
    require(re.fullmatch('[1-9][0-9]*', run_id), 'Missing actual hosted run')
    observed_run = api.request('repos/' + REPOSITORY + '/actions/runs/' + run_id)
    context = identity(root, os.environ, observed_run)
    prefix = 'otzaria-miniapps-native-' + context['source_sha'][:12] + '-run' + run_id + '-a' + str(context['run_attempt'])
    directory = root / 'build/private-miniapps-native-retention' / prefix
    require(not directory.exists() and directory.resolve(strict=False) == directory, 'Retention workspace must be fresh and owned')
    directory.mkdir(parents=True)
    entries = inventory(root)
    write_new(directory / 'SOURCE_INPUTS.json', {'context': context, 'observed_run': observed_run, 'files': entries})
    release_id = create_draft(api, context, prefix)
    publisher = Publisher(api, context, prefix, release_id)
    write_new(directory / 'DRAFT.json', publisher.current())
    parts = Parts(directory, prefix, publisher)
    archive(root, entries, parts)
    require(inventory(root) == entries, 'Observed output closure changed during retention')
    final_run = api.request('repos/' + REPOSITORY + '/actions/runs/' + run_id)
    require(identity(root, os.environ, final_run) == context,
            'Current execution source changed during retention')
    publisher.current()
    closure = {'schema': 'otzaria.private-miniapps-native-evidence/1',
               'status': 'EXACT_OBSERVED_FILES_PRIVATELY_RETAINED', 'at_utc': datetime.now(timezone.utc).isoformat(),
               'producer_kind': 'github-actions', 'artifact_kind': 'private-release-asset', **context,
               'authenticated_run_before': observed_run, 'authenticated_run_after': final_run,
               'release_id': release_id, 'tag_name': prefix, 'target_commitish': context['source_sha'],
               'draft': True, 'published_at': None, 'archive_format': 'tar.gz.split',
               'parts': parts.parts, 'compressed_bytes': parts.position, 'compressed_sha256': parts.hash.hexdigest(),
               'files': entries, 'regular_files': sum(row['kind'] == 'file' for row in entries.values()),
               'uncompressed_bytes': sum(row.get('bytes', 0) for row in entries.values()),
               'selection': ['Complete build/artifacts closure', 'Direct build/hq-stage2 .json/.log/.txt diagnostics only'],
               'original_outcomes_modified': False, 'native_acceptance_inferred': False,
               'producer_native_acceptance_inferred': False, 'full_release_acceptance_inferred': False}
    index = directory / (prefix + '-INDEX.json')
    write_new(index, closure)
    index_proof = publisher.publish(index, index.name)  # Final closure asset, after every part is durable.
    publisher.current()
    receipt = {'schema': 'otzaria.private-miniapps-native-retention/1',
               'status': 'PRIVATE_RETENTION_COMPLETE_NO_ACCEPTANCE_INFERRED', **context,
               'release_id': release_id, 'draft': True, 'index': index_proof,
               'parts': parts.parts, 'original_output_files_deleted': 0, 'original_outcomes_modified': False,
               'native_acceptance_inferred': False, 'full_release_acceptance_inferred': False}
    write_new(directory / 'RETENTION.json', receipt)
    print(json.dumps({'status': receipt['status'], 'release_id': release_id,
                      'index_asset_id': index_proof['asset']['id'], 'parts': len(parts.parts),
                      'receipt': str((directory / 'RETENTION.json').relative_to(root))}))
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
