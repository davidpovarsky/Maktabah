"""Exercise two real Rust C bridges in an isolated SQLite migration fixture.

Pass the schema-4 and schema-12 compiled fixture drivers, never a user data path.
"""
import hashlib
import json
from pathlib import Path
import sqlite3
import subprocess
import sys
import tempfile


def digest(root):
    return {str(p.relative_to(root)): hashlib.sha256(p.read_bytes()).hexdigest()
            for p in root.rglob('*') if p.is_file()}


def source(path):
    with sqlite3.connect(path) as db:
        db.executescript("""
        CREATE TABLE book (id INTEGER PRIMARY KEY, title TEXT, fileType TEXT, orderIndex INTEGER);
        CREATE TABLE line (bookId INTEGER, lineIndex INTEGER, content TEXT, PRIMARY KEY(bookId,lineIndex));
        INSERT INTO book VALUES (17,'ספר שני','txt',2),(23,'ספר ראשון','txt',1),(41,'דף סרוק','pdf',3);
        INSERT INTO line VALUES
        (17,1,'משה משה'),(17,2,'רמב"ם רמב״ם רמבם'),
        (23,1,'מֹשֶׁה'),(23,2,'שלום עולם'),
        (41,1,'משה במסמך'),(41,2,'טקסט נוסף');
        """)
    db.close()


def rows(path):
    db = sqlite3.connect(path.as_uri() + '?mode=ro', uri=True)
    try:
        db.execute('PRAGMA query_only = ON')
        db.execute('BEGIN')
        for key, title, kind, ordinal in db.execute('SELECT * FROM book ORDER BY orderIndex,id'):
            book = dict(title=title, filePath=f'otzaria-book:{key}', topics='/fixtures',
                        catalogueOrder=ordinal, generationOrder=5, extraFacets=[f'/book/{key}'])
            lines = list(db.execute(
                'SELECT lineIndex, content FROM line WHERE bookId=? ORDER BY lineIndex', (key,)))
            if kind == 'pdf':
                book['pages'] = [dict(reference=f'page {n}', pageIndex=n, text=t) for n, t in lines]
            else:
                book['text'] = '\n'.join(text for _, text in lines)
            yield ('P' if kind == 'pdf' else 'T') + json.dumps(book, ensure_ascii=False) + '\n'
    finally:
        db.close()


def invoke(driver, mode, index, records=()):
    output = subprocess.run([driver, mode, str(index)], input=''.join(records),
                            text=True, capture_output=True, timeout=90)
    if output.returncode:
        raise RuntimeError((mode, output.returncode, output.stderr[-1000:]))
    results = [json.loads(line) for line in output.stdout.splitlines()]
    if not all(row['ok'] for row in results):
        raise RuntimeError(results)
    return [row['value'] for row in results]


def check(old, new, root):
    db = root / 'seforim.db'
    source(db)
    db_hash = hashlib.sha256(db.read_bytes()).digest()
    legacy = root / 'legacy'
    legacy.mkdir()
    index4 = legacy / 'fixture'
    index4.mkdir()
    invoke(old, 'build', index4, rows(db))
    original = invoke(old, 'read', index4)
    assert original[0]['indexSchemaVersion'] == original[1]['foundSchemaVersion'] == 4
    assert original[1]['compatible']
    assert original[0]['upstreamCommit'] == 'd5d59d1269bdf87fb0a6901cf31941726a0c699b'
    for suffix in ['building', 'previous']:
        (legacy / ('fixture.' + suffix)).mkdir()
        (legacy / ('fixture.' + suffix) / 'owner').write_text('preserve')
    before = digest(legacy)
    build, rejected = invoke(new, 'reject', index4)
    assert build['upstreamCommit'] == Path(__file__).resolve().parents[2].joinpath(
        'Upstream/UPSTREAM_COMMIT').read_text().strip()
    assert rejected['foundSchemaVersion'] == 4 and rejected['requiredSchemaVersion'] == 12
    assert not rejected['compatible'] and digest(legacy) == before

    stage = legacy / 'schema-12' / 'fixture.building'
    stage.mkdir(parents=True)
    invoke(new, 'build', stage, rows(db))
    reopened = invoke(new, 'read', stage)
    assert reopened[1]['compatible'] and reopened[1]['foundSchemaVersion'] == 12
    assert reopened[-3] == original[-3] == 6, (original[-3], reopened[-3])
    assert set(reopened[-2]) == set(original[-2]) == {f'otzaria-book:{n}' for n in (17,23,41)}
    def hits(report):
        return [r['filePath'] for r in report[-1]['results']]
    assert hits(reopened) == hits(original) == ['otzaria-book:23','otzaria-book:17','otzaria-book:41'], (hits(reopened), hits(original))
    final = stage.with_name('fixture')
    stage.rename(final)
    assert hits(invoke(new, 'read', final)) == hits(original)
    assert digest(legacy) | before == digest(legacy)
    assert hashlib.sha256(db.read_bytes()).digest() == db_hash
    assert not db.with_name('seforim.db-wal').exists()
    print(json.dumps(dict(source='SQLite fixture', previous=original[0]['upstreamCommit'],
                          current=build['upstreamCommit'], schema=[4,12], documents=6,
                          legacy_files_unchanged=len(before), ordered_matches=hits(reopened))))


if __name__ == '__main__':
    if not __debug__ or len(sys.argv) != 3:
        raise SystemExit('Usage: python3 verify.py OLD_DRIVER NEW_DRIVER (assertions required)')
    with tempfile.TemporaryDirectory(prefix='otzaria-index-generation-') as directory:
        check(*sys.argv[1:], Path(directory))
