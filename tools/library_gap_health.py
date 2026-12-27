"""Read-only Catalog14 audit. Put fe32b3856:tools/cleanroom/catalog_graph.py on PYTHONPATH."""
import collections
import hashlib
import json
import re
import shutil
import sys
import zipfile
from contextlib import closing
from pathlib import Path

from catalog_graph import check, generation, pinned, readonly, sha

PINS = {
    'semantic-content.sqlite': '084cf9c784caedaee3e863a4ee19f565210a4fa11713166689c56bf96903d00a',
    'e5-fp16.sqlite': 'adfdd3f0b982e5ad96850fd66b4e1278a83dfa8d9b5bf052395ee0e429b003d1',
    'addons/overlay14/semantic-content.sqlite': 'd136a582ccd32cb506aa6c66c085487ea8dc16466b03a9402ffcb1abf5cb901b',
    'addons/overlay14/e5-fp16.sqlite': '340fb3c131f0ef521ca6ab05787704a08abd03b6768bf38cc66435c7bc864e0d',
}


def disk():
    check(shutil.disk_usage('/').free >= 30 * 1024**3, 'disk space')


def audit_db(path):
    disk()
    with closing(readonly(path)) as db:
        return dict(integrity=db.execute('pragma integrity_check').fetchall(),
                    fk_errors=db.execute('pragma foreign_key_check').fetchall(),
                    fk_declared=db.execute('select count(*) from sqlite_master m, '
                                           "pragma_foreign_key_list(m.name) where m.type='table'").fetchone()[0])


def semantic(root, editions, manifest, stats):
    refs = {}
    for name, prefix in [('base', ''), ('overlay14', 'addons/overlay14/')]:
        shard = root / prefix
        with closing(readonly(shard / 'semantic-content.sqlite')) as db:
            db.execute("attach database ? as vec", ((shard / 'e5-fp16.sqlite').as_uri() + '?immutable=1&mode=ro',))
            rows = dict(db.execute('select id,edition_id from editions'))
            work = dict(db.execute('select edition_id,work_id from editions'))
            check(len(rows) == manifest['bundles'][name]['editions'], name)
            check(not set(rows.values()).intersection(refs), 'overlapping shards')
            evidence = dict(db.execute('select edition_id,segments_sha256 from vec.evidence'))
            check(evidence == {ed: editions[ed]['segmentsSHA256'] for ed in work}, 'vector evidence')
            check(all(editions[ed]['workId'] == wid for ed, wid in work.items()), 'semantic work IDs')
            count = db.execute('select count(*) from vec.docs').fetchone()[0]
            check(count == manifest['bundles'][name]['segments'], 'doc count')
            bad = db.execute('''select count(*) from passages p left join editions e on p.edition=e.id
                left join vec.docs d on p.doc=d.id where d.id is null or e.id is null or
                e.edition_id is not d.edition_id or e.work_id is not d.work_id or
                p.ref is not d.ref or length(d.vector) is not 384''').fetchone()[0]
            stats[name] = dict(editions=len(rows), docs=count, bad_join=bad)
            for ed, n in db.execute('select edition,count(*) from passages group by edition'):
                refs[rows[ed]] = [None] * n
            for ed, i, ref in db.execute('select edition,ordinal,ref from passages'):
                check(0 <= i < len(refs[rows[ed]]), 'ordinal')
                refs[rows[ed]][i] = ref
    check(set(refs) == set(editions), 'semantic editions')
    return refs


def scan(root, books, refs, stats):
    by_work = collections.defaultdict(set)
    report = []
    check({p.name for p in (root/'Library').glob('*.zip')} == set(books), 'ZIP set')
    for i, (filename, book) in enumerate(books.items()):
        if i % 500 == 0:
            disk()
        path = root / 'Library' / filename
        ed, wid = book['editionId'], book['workId']
        check(path.stat().st_size == book['size'] and sha(path.read_bytes()) == book['sha256'], ed)
        with zipfile.ZipFile(path) as z:
            info = json.loads(z.read(path.stem + '_index.json'))
            data = z.read(path.stem + '.segments.json')
        check(sha(data) == book['segmentsSHA256'], ed)
        p = info['provenance']
        check(info['workId'] == p['work_id'] == wid and info['editionId'] == p['edition_id'] == ed, ed)
        segments = json.loads(data)
        addresses = [s.get('ref', '') for s in segments]
        unique = set(addresses)
        by_work[wid].update(unique)
        semantic_refs = refs.pop(ed)
        chars = sum(len(s['text'].strip()) for s in segments)
        report.append(dict(work=wid, edition=ed, title=book['title'], category=info.get('categories'),
                           author=info.get('author') or info.get('authors'), era=info.get('era'),
                           license=p.get('license'), attribution=bool((p.get('attribution') or '').strip()),
                           approved=p.get('approved'), url=p.get('source_url'), segments=len(segments),
                           chars=chars, empty_segments=sum(not s['text'].strip() for s in segments),
                           blank_refs=sum(not r.strip() for r in addresses),
                           repeat_refs=len(addresses)-len(unique), semantic_mismatch=addresses != semantic_refs,
                           segment_hash=book['segmentsSHA256']))
    stats['segments'] = sum(r['segments'] for r in report)
    return report, by_work


def graph(path, editions, by_work):
    # Graph v2 can name a section. Count prefix-only hits apart from exact source addresses.
    with closing(readonly(path)) as db:
        works = dict(db.execute('select id,work from books'))
        pairs = list(db.execute('select work,edition from editions'))
        stats = dict(works=len(works), editions=len(pairs),
                     bad_editions=sum(editions.get(ed, {}).get('workId') != w for w, ed in pairs),
                     bad_works=len(set(works.values()) - by_work.keys()))
        counts = collections.Counter()
        misses = collections.Counter()
        for a, ra, b, rb, ae, be in db.execute('select a,ra,b,rb,raEnd,rbEnd from edges'):
            counts['edges'] += 1
            for work, ref in ((a, ra), (b, rb), (a, ae), (b, be)):
                if ref is not None:
                    if ref in by_work[works[work]]:
                        counts['exact'] += 1
                    else:
                        misses[works[work], ref] += 1
        parents = set()
        for wid in {w for w, _ in misses}:
            for address in by_work[wid]:
                for m in re.finditer('[: ,]', address):
                    key = (wid, address[:m.start()])
                    if key in misses:
                        parents.add(key)
        examples = []
        for key, n in misses.items():
            kind = 'section_candidate' if key in parents else 'unresolved'
            counts[kind] += n
            if len(examples) < 20 or (kind == 'unresolved' and len(examples) < 40):
                examples.append((kind, *key, n))
        return dict(**stats, **counts, examples=examples)


def main(root, out):
    disk()
    catalog, _ = generation(root)
    books = catalog['books']
    editions = {b['editionId']: b for b in books.values()}
    check(len(editions) == len(books), 'duplicate edition IDs')
    stats = {'edition_count': len(editions)}
    sem = root / 'semantic'
    manifest = pinned(sem / 'addons/manifest.json',
                      '7da43df58d0af65adcfe20b75f384a0c2c2f3635e58e09efb576e1c4f8f6c539')
    for name, digest in (PINS | manifest['assets']).items():
        with (sem/name).open('rb') as f:
            check(hashlib.file_digest(f, 'sha256').hexdigest() == digest, name)
    for path in [root/'relationships.sqlite', *(sem/name for name in PINS)]:
        stats[str(path.relative_to(root))] = audit_db(path)
    refs = semantic(sem, editions, manifest, stats)
    report, by_work = scan(root, books, refs, stats)
    (out/'editions.json').write_text(json.dumps(report, ensure_ascii=False))
    stats['graph'] = graph(root/'relationships.sqlite', editions, by_work)
    (out/'checks.json').write_text(json.dumps(stats, ensure_ascii=False, indent=2))


if __name__ == '__main__':
    main(*(Path(p).resolve() for p in sys.argv[1:]))
