"""Read-only observation of the original private Nucleus npm output.

Nucleus deletes its caches after packaging. Preserve exact small provenance
documents while its unchanged command is active; never keep/delete its cache.
"""
import hashlib
import json
import os
import pathlib
import stat
import time


class NpmProvenance:
    def __init__(self, root):
        self.root = root.resolve()
        self.destination = root / 'npm-provenance'
        self.destination.mkdir(mode=0o700)
        self.seen = set()
        self.bytes = 0
        self.records = []
        self.last_sample = 0.0

    def read_stable(self, path):
        if not path.parent.resolve().is_relative_to(self.root):
            raise RuntimeError('npm_provenance_path_outside_private_root')
        try:
            fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW)
        except FileNotFoundError:
            return None
        with os.fdopen(fd, 'rb') as stream:
            before = os.fstat(stream.fileno())
            if not stat.S_ISREG(before.st_mode) or before.st_size > 2**20:
                raise RuntimeError('npm_provenance_document_type_or_size')
            data = stream.read(2**20 + 1)
            after = os.fstat(stream.fileno())
        if len(data) > 2**20:
            raise RuntimeError('npm_provenance_document_growth_bound')
        if (before.st_ino, before.st_size, before.st_mtime_ns) != (after.st_ino, after.st_size, after.st_mtime_ns):
            return None
        try:
            value = json.loads(data)
        except (json.JSONDecodeError, UnicodeDecodeError):
            return None  # Original npm may still be writing; not acceptance.
        return data, value, after

    def sample(self, force=False):
        now = time.monotonic()
        if not force and now - self.last_sample < 0.5:
            return
        self.last_sample = now
        graph = self.read_stable(self.root / 'EFFECTIVE-GRADLE-GRAPH.json')
        if graph is None:
            return
        output = pathlib.Path(graph[1]['packagingOutputDir']).resolve()
        if not output.is_relative_to(self.root / 'source'):
            raise RuntimeError('npm_provenance_output_outside_original_source')
        cache = output / '.npm-cache' / '_npx'
        try:
            invocations = sorted(cache.iterdir())
        except FileNotFoundError:
            return
        if len(invocations) > 64:
            raise RuntimeError('npm_provenance_invocation_bound')
        for invocation in invocations:
            if not invocation.is_dir() or invocation.is_symlink():
                continue
            documents = [
                ('package', invocation / 'node_modules/electron-builder/package.json'),
                ('lock', invocation / 'package-lock.json'),
                ('lock', invocation / 'node_modules/.package-lock.json'),
            ]
            for kind, path in documents:
                observed = self.read_stable(path)
                if observed is None:
                    continue
                data, value, info = observed
                if kind == 'package':
                    if value.get('name') != 'electron-builder' or not isinstance(value.get('version'), str):
                        continue
                    entry = {'version': value['version']}
                else:
                    entry = value.get('packages', {}).get('node_modules/electron-builder')
                    if not entry or not entry.get('integrity') or not entry.get('resolved', '').startswith('https://'):
                        continue
                digest = hashlib.sha256(data).hexdigest()
                identity = (str(path), digest)
                if identity in self.seen:
                    continue
                if len(self.records) >= 64 or self.bytes + len(data) > 8 * 2**20:
                    raise RuntimeError('npm_provenance_aggregate_bound')
                copy = self.destination / (kind + '-' + digest + '.json')
                if not copy.exists():
                    with copy.open('xb') as stream:
                        stream.write(data)
                elif copy.read_bytes() != data:
                    raise RuntimeError('npm_provenance_hash_copy_mismatch')
                self.records.append({'kind': kind, 'source': str(path), 'invocation': str(invocation), 'copy': str(copy), 'bytes': len(data), 'sha256': digest, 'inode': info.st_ino, 'mtime_ns': info.st_mtime_ns, 'entry': entry})
                self.bytes += len(data)
                self.seen.add(identity)

    def finish(self):
        receipt = {'scope': 'Exact read-only copies observed before original Nucleus cleanup; missing observation does not pass acceptance', 'records': self.records, 'copied_bytes': self.bytes}
        with (self.root / 'NPM-PROVENANCE.json').open('x') as stream:
            json.dump(receipt, stream, indent=2)
            stream.write('\n')
        return receipt
