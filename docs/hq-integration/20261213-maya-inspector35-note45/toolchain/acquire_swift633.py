#!/usr/bin/env python3
"""Prepared only. One isolated, signed Swift download; never invokes Swift.

Required forecast JSON: owner {agent_id, conversation_id, run_id}, reviewed_at,
valid_until, ownership_confirmed:true, os_ram_reserve_bytes,
os_disk_reserve_bytes, peers:[{owner,scope,ram_bytes,remaining_new_bytes,evidence}].
An empty peers list additionally requires no_other_committed_peers:true.
No implicit RAM/disk reserve, absent-owner inference, retries or installations.
"""
import argparse
import datetime as dt
import fcntl
import hashlib
import json
import math
import os
from pathlib import Path, PurePosixPath
import platform
import resource
import shutil
import signal
import stat
import subprocess
import sys
import tarfile
import time
import urllib.parse
import urllib.request
from collections import deque

ROOT = Path('/mnt/development/projects/otz-maya-v2-6302672b/swift633-runtime01')
TOP = 'swift-6.3.3-RELEASE-ubuntu24.04'
URL = 'https://download.swift.org/swift-6.3.3-release/ubuntu2404/swift-6.3.3-RELEASE/swift-6.3.3-RELEASE-ubuntu24.04.tar.gz'
KEY_URL = 'https://swift.org/keys/release-key-swift-6.x.asc'
FINGERPRINT = '52BB7E3DE28A71BE22EC05FFEF80A866B47A981F'
ARCHIVE_BYTES = 1069589818
MIB = 1024 ** 2
RAM_BYTES, NEW_BYTES = 512 * MIB, 6 * 1024 ** 3
WORK_SECONDS, CLEANUP_SECONDS, WHOLE_SECONDS = 420, 20, 450
CONTROL_RESERVE, CHUNK = 16 * MIB, MIB
EXPECTED_OWNER = 'agent-65fd71f2fada479eba99a2d312831a30'
EXPECTED_CONVERSATION = 'conv-6302672b71f846e3b4fe23d66b29d1e9'


def utc():
    return dt.datetime.now(dt.timezone.utc).isoformat()


def require(value, reason):
    if not value:
        raise RuntimeError(reason)


def stamp(value):
    result = dt.datetime.fromisoformat(value.replace('Z', '+00:00'))
    require(result.tzinfo is not None, 'Forecast timestamps need a timezone')
    return result.timestamp()


def digest(path):
    h = hashlib.sha256()
    with open(path, 'rb') as stream:
        for chunk in iter(lambda: stream.read(CHUNK), b''):
            h.update(chunk)
    return h.hexdigest()


def process_identity(pid):
    try:
        raw = Path('/proc', str(pid), 'stat').read_text()
        fields = raw[raw.rfind(')') + 2:].split()
        return {'pid': pid, 'pgid': int(fields[2]), 'start_ticks': int(fields[19])}
    except FileNotFoundError:
        return None


def group_absent(pgid):
    try:
        os.killpg(pgid, 0)
        return False
    except ProcessLookupError:
        return True
    except PermissionError:
        return False


def allocated_bytes():
    total, seen = 0, set()
    for current, dirs, files in os.walk(ROOT, followlinks=False):
        for path in [Path(current)] + [Path(current, n) for n in dirs + files]:
            item = path.lstat()
            key = (item.st_dev, item.st_ino)
            if key not in seen:
                total += item.st_blocks * 512
                seen.add(key)
    return total


def write_json(name, value):
    with open(ROOT / name, 'x', encoding='utf-8') as stream:
        json.dump(value, stream, indent=2, ensure_ascii=False)
        stream.write('\n')
        stream.flush()
        os.fsync(stream.fileno())


class OfficialRedirects(urllib.request.HTTPRedirectHandler):
    max_redirections = 3

    def redirect_request(self, req, fp, code, msg, headers, newurl):
        parsed = urllib.parse.urlsplit(newurl)
        require(parsed.scheme == 'https' and parsed.hostname in
                {'swift.org', 'www.swift.org', 'download.swift.org'} and
                not parsed.username and not parsed.password and
                parsed.port in (None, 443), 'Refuse redirect outside official HTTPS hosts')
        return super().redirect_request(req, fp, code, msg, headers, newurl)


class Acquisition:
    def __init__(self):
        self.start = time.monotonic()
        self.deadline = self.start + WORK_SECONDS
        self.children, self.lock = [], None
        self.created = False
        self.report = {'schema': 1, 'status': 'NOT_STARTED', 'started_at': utc(),
                       'root': str(ROOT), 'swift_bin': str(ROOT / 'expanded' / TOP / 'usr/bin'),
                       'owner': None, 'downloads': {}, 'gpg': [], 'finalizer_errors': [],
                       'budget': {'ram_bytes': RAM_BYTES, 'new_bytes': NEW_BYTES,
                                  'whole_seconds': WHOLE_SECONDS, 'work_seconds': WORK_SECONDS,
                                  'cleanup_seconds': CLEANUP_SECONDS, 'download_seconds': 240},
                       'compiler_invoked': False, 'tests_run': False}

    def arm(self, seconds=None):
        remaining = self.deadline - time.monotonic()
        require(remaining > 0, 'Work deadline exhausted')
        signal.setitimer(signal.ITIMER_REAL, min(remaining, seconds or remaining))

    def entry(self, args):
        require(os.getuid() == 999, 'Require normal UID999')
        require(platform.node() == 'development-server', 'Require development-server host')
        require(sys.platform == 'linux' and platform.machine() == 'x86_64', 'Require Linux x86_64')
        release = platform.freedesktop_os_release()
        require(release.get('ID') == 'ubuntu' and release.get('VERSION_ID') == '24.04', 'Require Ubuntu24.04')
        require(digest(Path(__file__)) == args.script_sha256, 'Controller SHA mismatch')
        raw = Path(args.forecast).read_bytes()
        require(len(raw) <= MIB and hashlib.sha256(raw).hexdigest() == args.forecast_sha256,
                'Forecast size/SHA mismatch')
        forecast = json.loads(raw)
        self.report['owner'] = forecast['owner']
        require(forecast['owner']['agent_id'] == EXPECTED_OWNER and
                forecast['owner']['conversation_id'] == EXPECTED_CONVERSATION and
                bool(forecast['owner']['run_id']), 'Require actual Maya ownership')
        require(forecast.get('ownership_confirmed') is True, 'Current ownership join not confirmed')
        require(stamp(forecast['reviewed_at']) <= time.time() < stamp(forecast['valid_until']),
                'Forecast expired or future-dated')
        peers = forecast['peers']
        require(isinstance(peers, list), 'Named peer list required')
        require(peers or forecast.get('no_other_committed_peers') is True,
                'Empty peer set needs an explicit current-owner declaration')
        for peer in peers:
            require(all(isinstance(peer.get(k), str) and peer[k] for k in ('owner', 'scope', 'evidence')),
                    'Peer needs actual owner/scope/evidence; unknown cannot be omitted')
        values = [forecast['os_ram_reserve_bytes'], forecast['os_disk_reserve_bytes']]
        values += [p[k] for p in peers for k in ('ram_bytes', 'remaining_new_bytes')]
        require(all(type(x) is int and x >= 0 for x in values), 'Unknown/invalid forecast is not zero')
        require(ROOT.is_absolute() and ROOT.parent.is_dir() and ROOT.parent.resolve() == ROOT.parent,
                'Parent must already exist without symlink redirection')
        require(not os.path.lexists(ROOT), 'Preserve existing root; no overwrite or retry')
        mem = dict(line.split(':', 1) for line in Path('/proc/meminfo').read_text().splitlines())
        available = int(mem['MemAvailable'].split()[0]) * 1024
        free = shutil.disk_usage(ROOT.parent).free
        needed_ram = RAM_BYTES + forecast['os_ram_reserve_bytes'] + sum(p['ram_bytes'] for p in peers)
        needed_disk = NEW_BYTES + forecast['os_disk_reserve_bytes'] + sum(p['remaining_new_bytes'] for p in peers)
        self.report['entry'] = {'observed_at': utc(), 'uid': os.getuid(), 'mem_available_bytes': available,
                                'disk_free_bytes': free, 'required_ram_bytes': needed_ram,
                                'required_disk_bytes': needed_disk, 'forecast': forecast,
                                'forecast_sha256': args.forecast_sha256,
                                'script_sha256': args.script_sha256}
        require(available >= needed_ram and free >= needed_disk, 'Fresh resource/peer gate refused')
        ROOT.mkdir(mode=0o700)
        self.created = True
        self.lock = open(ROOT / '.owner.lock', 'x+b')
        fcntl.flock(self.lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        resource.setrlimit(resource.RLIMIT_AS, (384 * MIB, 384 * MIB))
        write_json('ADMISSION.json', self.report['entry'])
        (ROOT / 'gnupg').mkdir(mode=0o700)
        self.gpg_binary = shutil.which('gpg')
        require(self.gpg_binary, 'Existing gpg required; no installation')

    def download(self, url, name, maximum, expected=None, timeout=30):
        self.arm(timeout)
        path, count, h = ROOT / name, 0, hashlib.sha256()
        record = self.report['downloads'][name] = {'url': url, 'started_at': utc(), 'complete': False}
        try:
            request = urllib.request.Request(url, headers={'Accept-Encoding': 'identity'})
            opener = urllib.request.build_opener(OfficialRedirects())
            with opener.open(request, timeout=min(15, timeout)) as response:
                require(response.status == 200, 'Require HTTP200')
                require(response.headers.get('Content-Encoding', 'identity') == 'identity', 'Unexpected content encoding')
                lengths = response.headers.get_all('Content-Length', [])
                if expected is not None:
                    require(len(lengths) == 1 and int(lengths[0]) == expected, 'Archive Content-Length changed')
                record.update(final_url=response.url, content_length=lengths)
                with open(path, 'xb') as output:
                    while True:
                        chunk = response.read(CHUNK)
                        if not chunk:
                            break
                        require(count + len(chunk) <= maximum, 'Download byte ceiling exceeded')
                        output.write(chunk)
                        h.update(chunk)
                        count += len(chunk)
                    output.flush()
                    os.fsync(output.fileno())
            require(count > 0 and (expected is None or count == expected), 'Incomplete download')
            record['complete'] = True
            return path
        finally:
            record.update(bytes_received=count, sha256_received=h.hexdigest(), ended_at=utc())
            self.arm()

    def gpg(self, label, arguments):
        log = ROOT / (label + '.log')
        command = [self.gpg_binary, '--no-options', '--homedir', str(ROOT / 'gnupg'),
                   '--batch', '--no-tty', '--no-autostart', '--disable-dirmngr',
                   '--no-auto-key-retrieve', '--auto-key-locate', 'clear', *arguments]
        env = dict(os.environ, GNUPGHOME=str(ROOT / 'gnupg'), LC_ALL='C')
        def child_limit():
            resource.setrlimit(resource.RLIMIT_AS, (128 * MIB, 128 * MIB))
            resource.setrlimit(resource.RLIMIT_FSIZE, (MIB, MIB))
        with open(log, 'xb') as output:
            process = subprocess.Popen(command, stdin=subprocess.DEVNULL, stdout=output,
                                       stderr=subprocess.STDOUT, env=env, start_new_session=True,
                                       preexec_fn=child_limit)
            identity = process_identity(process.pid)
            record = {'phase': label, 'pid': process.pid, 'pgid': process.pid,
                      'identity': identity, 'started_at': utc()}
            self.children.append((process, record))
            self.report['gpg'].append(record)
            require(identity is None or identity['pgid'] == process.pid, 'Child is not its own group')
            code = process.wait(timeout=max(.1, min(30, self.deadline - time.monotonic())))
            record.update(exit_code=code, ended_at=utc())
        require(log.stat().st_size <= MIB, 'GPG log limit')
        text = log.read_text(errors='replace')
        require(code == 0, 'GPG failure in ' + label)
        return text

    def verify(self):
        key = self.download(KEY_URL, 'release-key.asc', MIB)
        signature = self.download(URL + '.sig', 'archive.sig', 65536)
        listing = self.gpg('key-show', ['--with-colons', '--show-keys', str(key)])
        primary, pending = [], False
        for line in listing.splitlines():
            fields = line.split(':')
            if fields[0] == 'pub':
                pending = True
            elif fields[0] == 'fpr' and pending:
                primary.append(fields[9].upper())
                pending = False
        require(primary == [FINGERPRINT], 'Downloaded key does not match pinned primary fingerprint')
        self.gpg('key-import', ['--import', str(key)])
        archive = self.download(URL, TOP + '.tar.gz', ARCHIVE_BYTES, ARCHIVE_BYTES, 240)
        output = self.gpg('archive-verify', ['--status-fd', '1', '--verify', str(signature), str(archive)])
        statuses = [line.split()[1:] for line in output.splitlines() if line.startswith('[GNUPG:] ')]
        bad = {'BADSIG', 'ERRSIG', 'NO_PUBKEY', 'EXPSIG', 'EXPKEYSIG', 'REVKEYSIG', 'KEYREVOKED'}
        require(not any(parts[0] in bad for parts in statuses), 'GPG rejected signature/key state')
        valid = [parts[1:] for parts in statuses if parts[0] == 'VALIDSIG']
        require(len(valid) == 1 and len(valid[0]) >= 9, 'Exactly one machine-readable VALIDSIG required')
        primary_fpr = valid[0][9] if len(valid[0]) >= 10 else valid[0][0]
        require(primary_fpr.upper() == FINGERPRINT, 'VALIDSIG primary fingerprint mismatch')
        self.report['verified_signature'] = {'primary_fingerprint': primary_fpr,
                                             'signer_fingerprint': valid[0][0], 'status': 'VALIDSIG'}
        return archive

    def extract(self, archive):
        items, manifest = {}, hashlib.sha256()
        block = os.statvfs(ROOT).f_frsize
        estimate = allocated_bytes() + CONTROL_RESERVE
        with tarfile.open(archive, mode='r|gz') as tar:
            for member in tar:
                path = PurePosixPath(member.name)
                require(not path.is_absolute() and '..' not in path.parts and path.parts and
                        path.parts[0] == TOP and '\x00' not in member.name, 'Unsafe tar member path')
                name = str(path)
                require(name not in items and len(items) < 100000, 'Duplicate/excessive tar metadata')
                require(member.isdir() or member.isreg() or member.issym() or member.islnk(), 'Special tar member refused')
                require(not member.sparse and not member.mode & 0o7000 and member.size >= 0 and
                        math.isfinite(float(member.mtime)), 'Unsafe tar metadata')
                items[name] = member
                manifest.update(json.dumps([name, member.type.hex(), member.size, member.mode,
                                             member.linkname, member.mtime], separators=(',', ':')).encode() + b'\n')
                estimate += block + (((member.size + block - 1) // block) * block if member.isreg() else 0)
                require(estimate <= NEW_BYTES, 'Signed archive expansion exceeds retained+expanded6GiB')
        require(TOP in items and items[TOP].isdir(), 'Unexpected archive root')
        for name in items:
            for parent in PurePosixPath(name).parents:
                if str(parent) != '.':
                    require(str(parent) in items and items[str(parent)].isdir(), 'Missing/non-directory member parent')

        def resolved_target(name):
            member = items[name]
            require(not PurePosixPath(member.linkname).is_absolute() and '\x00' not in member.linkname, 'Absolute/invalid link')
            current = list(PurePosixPath(name).parent.parts) if member.issym() else []
            queue, expansions = deque(PurePosixPath(member.linkname).parts), 0
            while queue:
                part = queue.popleft()
                if part == '.':
                    continue
                if part == '..':
                    require(len(current) > 1, 'Link escapes archive root')
                    current.pop()
                    continue
                current.append(part)
                require(current[0] == TOP, 'Link escapes archive root')
                target = items.get('/'.join(current))
                require(target is not None, 'Dangling link target')
                if target.issym() or target.islnk():
                    expansions += 1
                    require(expansions <= len(items), 'Cyclic link')
                    require(not PurePosixPath(target.linkname).is_absolute(), 'Absolute link chain')
                    current = current[:-1] if target.issym() else []
                    queue.extendleft(reversed(PurePosixPath(target.linkname).parts))
                elif queue:
                    require(target.isdir(), 'Non-directory link traversal')
            return '/'.join(current)

        link_targets = {name: resolved_target(name) for name, m in items.items() if m.issym() or m.islnk()}
        for name, target in link_targets.items():
            require(not items[name].islnk() or items[target].isreg(), 'Hardlink must resolve to regular file')
        self.report['tar_plan'] = {'members': len(items), 'manifest_sha256': manifest.hexdigest(),
                                   'projected_total_new_bytes': estimate}
        self.arm()
        expanded = ROOT / 'expanded'
        expanded.mkdir(mode=0o700)
        directories = sorted((n for n, m in items.items() if m.isdir()), key=lambda n: len(PurePosixPath(n).parts))
        for name in directories:
            (expanded / name).mkdir(mode=0o700)
        with tarfile.open(archive, mode='r|gz') as tar:
            for member in tar:
                name = str(PurePosixPath(member.name))
                expected = items[name]
                require((member.size, member.type, member.linkname) ==
                        (expected.size, expected.type, expected.linkname), 'Archive metadata changed')
                if member.isreg():
                    with tar.extractfile(member) as source, open(expanded / name, 'xb') as output:
                        copied = 0
                        while chunk := source.read(CHUNK):
                            copied += len(chunk)
                            require(copied <= member.size, 'Member size exceeded')
                            output.write(chunk)
                        require(copied == member.size, 'Truncated member')
                        output.flush()
                        os.fsync(output.fileno())
                    os.chmod(expanded / name, member.mode & 0o777)
                    os.utime(expanded / name, (member.mtime, member.mtime))
        for name, target in link_targets.items():
            if items[name].islnk():
                os.link(expanded / target, expanded / name, follow_symlinks=False)
        for name in link_targets:
            if items[name].issym():
                os.symlink(items[name].linkname, expanded / name)
        for name in reversed(directories):
            os.chmod(expanded / name, items[name].mode & 0o777)
            os.utime(expanded / name, (items[name].mtime, items[name].mtime))
        require(digest(archive) == self.report['downloads'][TOP + '.tar.gz']['sha256_received'], 'Archive changed after verification')
        require(allocated_bytes() + MIB <= NEW_BYTES, 'Final allocated bytes exceed budget')
        require((Path(self.report['swift_bin']) / 'swiftc').is_file(), 'Expected swiftc is absent')
        self.report['status'] = 'ACQUIRED_VERIFIED_EXTRACTED'

    def finish(self):
        signal.setitimer(signal.ITIMER_REAL, 0)
        end = min(self.start + WHOLE_SECONDS - 2, time.monotonic() + CLEANUP_SECONDS)
        for process, record in self.children:
            try:
                if process.poll() is None:
                    current = process_identity(process.pid)
                    require(current == record['identity'] and current['pgid'] == process.pid,
                            'Refuse signal without exact own PID/birth/group fence')
                    os.killpg(process.pid, signal.SIGTERM)
                    try:
                        process.wait(timeout=max(.01, min(2, end - time.monotonic())))
                    except subprocess.TimeoutExpired:
                        require(process_identity(process.pid) == record['identity'], 'PID identity changed before KILL')
                        os.killpg(process.pid, signal.SIGKILL)
                        process.wait(timeout=max(.01, min(2, end - time.monotonic())))
                record['reaped'] = process.returncode is not None
                samples = [group_absent(process.pid)]
                time.sleep(.05)
                samples.append(group_absent(process.pid))
                record['group_absence_samples'] = samples
                require(record['reaped'] and all(samples), 'Owned process group remains; no closure claim')
            except Exception as error:
                self.report['finalizer_errors'].append(str(error))
        lock_free = not self.created
        if self.lock is not None:
            fcntl.flock(self.lock, fcntl.LOCK_UN)
            self.lock.close()
            try:
                with open(ROOT / '.owner.lock', 'rb') as check:
                    fcntl.flock(check, fcntl.LOCK_EX | fcntl.LOCK_NB)
                    fcntl.flock(check, fcntl.LOCK_UN)
                lock_free = True
            except Exception as error:
                self.report['finalizer_errors'].append('Lock: ' + str(error))
        identity = process_identity(os.getpid())
        self.report['physical_process_return'] = {
            'all_owned_children_reaped': all(r.get('reaped') for _, r in self.children),
            'all_owned_process_groups_absent_two_samples': all(r.get('group_absence_samples') == [True, True] for _, r in self.children),
            'root_lock_released': lock_free, 'controller_pid': os.getpid(),
            'controller_start_ticks': identity['start_ticks'] if identity else None,
            'controller_absence': 'ROOT_POSTFLIGHT_REQUIRED', 'future_resources_returned': False}
        if self.created:
            self.report['retained_allocated_bytes_before_result'] = allocated_bytes()
        self.report.update(ended_at=utc(), elapsed_seconds=time.monotonic() - self.start)
        if self.report['finalizer_errors'] or self.report['elapsed_seconds'] > WHOLE_SECONDS:
            self.report['status'] = 'FAILED_CLOSURE_OR_DEADLINE'
        if self.created:
            try:
                write_json('RESULT.json', self.report)
            except Exception as error:
                self.report['status'] = 'FAILED_RESULT_WRITE'
                self.report['finalizer_errors'].append(str(error))
        print(json.dumps(self.report, ensure_ascii=False, indent=2), flush=True)


def interrupted(signum, frame):
    raise RuntimeError('Interrupted/deadline signal ' + str(signum))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--forecast', required=True)
    parser.add_argument('--forecast-sha256', required=True)
    parser.add_argument('--script-sha256', required=True)
    args = parser.parse_args()
    job = Acquisition()
    for signum in (signal.SIGALRM, signal.SIGTERM, signal.SIGINT):
        signal.signal(signum, interrupted)
    try:
        job.arm()
        job.entry(args)
        archive = job.verify()
        job.extract(archive)
    except BaseException as error:
        job.report.update(status='FAILED', error=type(error).__name__ + ': ' + str(error))
    finally:
        job.finish()
    return 0 if job.report['status'] == 'ACQUIRED_VERIFIED_EXTRACTED' else 1


if __name__ == '__main__':
    raise SystemExit(main())
