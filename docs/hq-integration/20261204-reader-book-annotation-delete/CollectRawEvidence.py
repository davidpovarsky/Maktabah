#!/usr/bin/env python3
"""Pack only this component's terminal receipts; never build or rerun it."""
from pathlib import Path
import gzip
import hashlib
import io
import json
import tarfile

ROOT = Path('/Users/m1/builds/Maktabah-6d5f7cd5-book-annotation-delete-29cba681')
PHASES = ['baseline01', 'baseline02', 'candidate01']

def digest(raw):
    return hashlib.sha256(raw).hexdigest()

def read_json(path):
    return json.loads(path.read_text())

def main():
    selected = {}
    exclusions = []
    for phase in PHASES:
        wrapper = read_json(ROOT / (phase + '-WRAPPER.json'))
        assert wrapper['started'] and wrapper['inputsUnchanged']
        assert not wrapper['ownProcessGroup'] and not wrapper['cleanup']
        assert not wrapper['outerTimedOut'] and wrapper['orchestrationError'] is None
        for path in (ROOT / phase).rglob('*'):
            if not path.is_file():
                continue
            rel = path.relative_to(ROOT)
            if 'module-cache' in rel.parts or path.name == 'checks':
                exclusions.append(str(rel))
                continue
            assert not path.is_symlink()
            selected[str(rel)] = path.read_bytes()
        for path in ROOT.glob(phase + '-*'):
            if path.is_file():
                assert not path.is_symlink()
                selected[path.name] = path.read_bytes()
    for name in ['ReaderBookDeleteNativePhase.py', 'ReaderBookDeleteNativePhase02.py',
                 'STAGED01.json', 'STAGED02.json', 'CANDIDATE-STAGED.json',
                 'PRE-NATIVE-FIT01.json', 'PRE-NATIVE-FIT02.json', 'PRE-CANDIDATE-FIT01.json']:
        path = ROOT / name
        assert path.is_file() and not path.is_symlink()
        selected[name] = path.read_bytes()
    baseline = read_json(ROOT / 'baseline02/RESULT.json')
    candidate = read_json(ROOT / 'candidate01/RESULT.json')
    assert baseline['behavior_qualified'] and candidate['behavior_qualified']
    assert baseline['product_failed'] > 0 and candidate['product_failed'] == 0
    assert baseline['qualification_passed'] == candidate['qualification_passed'] == 8
    assert baseline['qualification_failed'] == candidate['qualification_failed'] == 0
    assert baseline['compile_exit'] == candidate['compile_exit'] == 0
    assert baseline['run_exit'] == 1 and candidate['run_exit'] == 0
    assert baseline['wrapper_exit'] == 1 and candidate['wrapper_exit'] == 0
    first = read_json(ROOT / 'baseline01/RESULT.json')
    assert first['compile_exit'] == 1 and first['run_exit'] is None
    assert not first['behavior_qualified'] and not (ROOT / 'baseline01/CASES.json').exists()
    rows = [{'path': path, 'bytes': len(raw), 'sha256': digest(raw)} for path, raw in sorted(selected.items())]
    index = {'schema': 'otz-reader-book-delete-raw-index/1', 'files': rows,
             'total_bytes': sum(x['bytes'] for x in rows), 'file_count': len(rows),
             'phases': PHASES, 'qualified_pair': ['baseline02', 'candidate01'],
             'unqualified': {'phase': 'baseline01', 'reason': 'Fixture Thread.isMainThread direct async-call compile error; no runtime or behavioral evidence.'},
             'excluded_from_transport': 'Private compiler module caches and executable checks binaries remain on the owned Mac. Their contents are not presented as source or raw assertion evidence; executable SHA256 is retained in each qualified RESULT.',
             'excluded_path_count': len(exclusions)}
    index_bytes = (json.dumps(index, indent=2) + '\n').encode()
    index_path = ROOT / 'RAW-FILE-INDEX.json'
    archive = ROOT / 'RAW-EVIDENCE01.tar.gz'
    assert not index_path.exists() and not archive.exists()
    index_path.write_bytes(index_bytes)
    selected['RAW-FILE-INDEX.json'] = index_bytes
    buffer = io.BytesIO()
    with tarfile.open(fileobj=buffer, mode='w') as tar:
        for name, raw in sorted(selected.items()):
            item = tarfile.TarInfo(name)
            item.size = len(raw); item.mode = 0o644; item.mtime = 0
            item.uid = item.gid = 0; item.uname = item.gname = ''
            tar.addfile(item, io.BytesIO(raw))
    raw_archive = gzip.compress(buffer.getvalue(), mtime=0)
    archive.write_bytes(raw_archive)
    check = {}
    with tarfile.open(fileobj=io.BytesIO(raw_archive), mode='r:gz') as tar:
        for member in tar.getmembers():
            assert member.isfile() and member.name not in check
            data = tar.extractfile(member).read()
            check[member.name] = data
    assert check == selected
    assert all((ROOT / path).read_bytes() == raw for path, raw in selected.items())
    result = {'archive': str(archive), 'archive_bytes': len(raw_archive), 'archive_sha256': digest(raw_archive),
              'raw_index': str(index_path), 'raw_index_sha256': digest(index_bytes),
              'raw_file_count': len(rows), 'archive_member_count': len(selected), 'raw_total_bytes': index['total_bytes']}
    print(json.dumps(result))

if __name__ == '__main__':
    main()
