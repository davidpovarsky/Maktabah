#!/usr/bin/env python3
"""Archive only this completed component's exact retained inputs and outputs."""
import gzip
import hashlib
import io
import json
from pathlib import Path
import tarfile

ROOT = Path('/Users/m1/validation/otz-completion-reader-jump-source-integrity-29cba681')
ARCHIVE = ROOT / 'RAW-EVIDENCE01.tar.gz'
INDEX = ROOT / 'RAW-FILE-INDEX.json'
PHASES = ('dependency-build01', 'baseline01', 'candidate01')

def digest(raw):
    return hashlib.sha256(raw).hexdigest()

def main():
    assert ROOT.is_dir() and not ROOT.is_symlink()
    assert not ARCHIVE.exists() and not INDEX.exists()
    for phase in PHASES:
        assert (ROOT / phase / 'RESULT.json').is_file()
        wrapper = json.loads((ROOT / (phase + '-WRAPPER.json')).read_text())
        expected_exit = 1 if phase == 'baseline01' else 0
        assert wrapper['exit'] == wrapper['childExit'] == expected_exit, wrapper
        assert wrapper['started'] is True and wrapper['outerTimedOut'] is False
        assert wrapper['orchestrationError'] is None and wrapper['inputsUnchanged'] is True
        assert wrapper['ownProcessGroup'] == [] and wrapper['cleanup'] == []
        after = json.loads((ROOT / (phase + '-AFTER.json')).read_text())
        assert after['ownProcessGroup'] == [] and after['cleanup'] == []
    paths = []
    excluded = []
    for directory in (*PHASES, 'dependency-source01'):
        for path in (ROOT / directory).rglob('*'):
            if not path.is_file():
                continue
            relative = path.relative_to(ROOT)
            assert not path.is_symlink(), str(relative)
            if 'module-cache' in relative.parts or 'tmp' in relative.parts:
                excluded.append(str(relative))
            else:
                paths.append(path)
    root_names = ['STAGED01.json', 'CANDIDATE-STAGED.json', 'ReaderJumpNativePhase.py',
                  'DEPENDENCY-PLAN01.json', 'DEPENDENCY-PLAN01.stdout', 'DEPENDENCY-PLAN01.stderr',
                  'DEPENDENCY-VERIFIED01.json']
    for phase in PHASES:
        root_names += [phase + suffix for suffix in ('-LAUNCH.json', '-FIT.json', '-AFTER.json',
                      '-WRAPPER.json', '-wrapper.stdout', '-wrapper.stderr')]
    for name in root_names:
        path = ROOT / name
        assert path.is_file() and not path.is_symlink(), name
        paths.append(path)
    paths = sorted(paths, key=lambda x: str(x.relative_to(ROOT)))
    assert len(paths) == len(set(paths))
    rows = []
    for path in paths:
        raw = path.read_bytes()
        rows.append({'path': str(path.relative_to(ROOT)), 'bytes': len(raw), 'sha256': digest(raw)})
    record = {'files': rows, 'excluded_reproducible_cache_paths': sorted(excluded),
              'boundary': 'Only this component. Includes actual binaries, original private dependency objects/archive, disposable fixture DBs, full inputs/generated bodies and raw commands/fit/exit logs. No original campaign or user data.'}
    index_raw = (json.dumps(record, indent=2) + '\n').encode()
    INDEX.write_bytes(index_raw)
    with ARCHIVE.open('xb') as output:
        with gzip.GzipFile(fileobj=output, mode='wb', filename='', mtime=0) as compressed:
            with tarfile.open(fileobj=compressed, mode='w') as tar:
                for path in paths + [INDEX]:
                    raw = path.read_bytes()
                    name = str(path.relative_to(ROOT))
                    member = tarfile.TarInfo(name)
                    member.size = len(raw)
                    member.mode = 0o644
                    member.mtime = 0
                    member.uid = member.gid = 0
                    member.uname = member.gname = ''
                    tar.addfile(member, io.BytesIO(raw))
    with tarfile.open(ARCHIVE, 'r:gz') as tar:
        members = tar.getmembers()
        assert len(members) == len(rows) + 1
        assert {m.name for m in members} == {r['path'] for r in rows} | {INDEX.name}
        for row in rows:
            raw = tar.extractfile(row['path']).read()
            assert len(raw) == row['bytes'] and digest(raw) == row['sha256'], row['path']
        assert tar.extractfile(INDEX.name).read() == index_raw
    for row in rows:
        assert digest((ROOT / row['path']).read_bytes()) == row['sha256'], row['path']
    print(json.dumps({'raw_files': len(rows), 'archive_members': len(rows) + 1,
                      'raw_bytes': sum(r['bytes'] for r in rows),
                      'archive_bytes': ARCHIVE.stat().st_size,
                      'archive_sha256': digest(ARCHIVE.read_bytes()),
                      'index_sha256': digest(index_raw),
                      'excluded_cache_file_count': len(excluded)}))

if __name__ == '__main__':
    main()
