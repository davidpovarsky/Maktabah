"""Assemble an internal, source-addressed evaluation from admitted Catalog14 editions."""
from collections import Counter, defaultdict
from functools import cache
import hashlib
import importlib.util
import json
from pathlib import Path
import random
import re
import sqlite3
import sys
import zipfile

from text.search import normalize
from vector.search import passage_text, terms


def sha(data):
    return hashlib.sha256(data).hexdigest()


def checked(path, fingerprint):
    data = path.read_bytes()
    if sha(data) != fingerprint:
        raise ValueError(path)
    return data


def write(name, value):
    Path(name).write_text(json.dumps(value, ensure_ascii=False, sort_keys=True) + '\n')


def disjoint(test, train):
    overlap = set(test) & set(train)
    if overlap:
        raise ValueError(f'work leakage {sorted(overlap)}')


def main(stage):
    rng = random.Random(20261227)
    root = stage / 'maayanot-combined-qa-evidence-1221/input/Catalog14'
    pilot_dir = stage / 'otz-cr3b-pair-1221584638260718'
    spec = importlib.util.spec_from_file_location('pilot', pilot_dir / 'pilot.py')
    pilot = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(pilot)
    pilot.SAMPLE = root
    groups = list(pilot.inputs())
    if pilot.freeze(groups) != json.loads((pilot_dir / 'slice.json').read_bytes()):
        raise ValueError('CR3B slice drift')
    index = json.loads((root / 'catalog.json').read_bytes())['books']
    books = {b['editionId']: (fn, b) for fn, b in index.items()}
    graph = root / 'relationships.sqlite'
    pilot.pin(graph, 'accc9263f0afdf5c69b50b6093bc684678c399f5a28936925740af30fbaede6c')
    db = sqlite3.connect(f'file:{graph}?mode=ro&immutable=1', uri=True)
    provenance = {}
    rows = {}
    docs = {}
    questions = []
    hold = set()
    training = []

    def edition(w):
        choices = sorted(e for e in books if books[e][1]['workId'] == w)
        for tag in ('tanach-with-nikkud', 'romm-vilna-1913', 'wikisource-bavli', 'broad-'):
            for e in choices:
                if e.startswith(w + ':' + tag):
                    return e
        return choices[0]

    @cache
    def book(e):
        fn, meta = books[e]
        path = pilot.pin(root / 'Library' / fn, meta['sha256'])
        with zipfile.ZipFile(path) as z:
            info = json.loads(z.read(fn[:-4] + '_index.json'))['provenance']
            if info['license'] not in ('PD', 'CC0', 'CC-BY', 'CC-BY-SA') or not info['approved']:
                raise ValueError((e, info['license']))
            provenance[e] = info
            data = z.read(fn[:-4] + '.segments.json')
            if sha(data) != meta['segmentsSHA256']:
                raise ValueError(e)
            seg = json.loads(data)
            rows[e] = {s['ref']: i for i, s in enumerate(seg)}
            if len(rows[e]) != len(seg):
                raise ValueError('duplicate ref in ' + e)
            return seg

    def rows_after_load(e):
        book(e)
        return rows[e]

    def source(e, ref):
        seg = book(e)
        i = rows[e][ref]
        return dict(work=books[e][1]['workId'], edition=e, ref=ref,
                    text=passage_text(seg[i]['text']).strip(), ordinal=i)

    def add(kind, query, d, origin=None, **extra):
        e, i = d['edition'], d['ordinal']
        assert d['text'] and query
        neighbors = []
        for j in (i-1, i+1):
            if 0 <= j < len(book(e)):
                neg = source(e, book(e)[j]['ref'])
                if neg['text'] and neg['text'] != d['text']:
                    neighbors.append((e, neg['ref']))
                    docs[e, neg['ref']] = neg
        if not neighbors:
            raise ValueError(('no neighbor', d['ref']))
        docs[e, d['ref']] = d
        hold.add(d['work'])
        if origin:
            hold.add(origin['work'])
        questions.append(dict(kind=kind, text=query, gold=[e, d['ref']], work=d['work'],
                              neighbors=neighbors, origin=origin, **extra))

    for name, queries, pool in groups:
        for q in queries:
            target = next(z for z in pool if z['id'] == q['target'])
            add('fixed40' if name == 'CR5' else 'fixed20', q['text'],
                source(q['edition'], target['ref']), id=q['id'], lang=q['lang'])
    for kind in ('learners', 'concepts'):
        for line in Path(kind+'.tsv').read_text().splitlines():
            w, ref, q = line.split('\t')
            d = source(edition(w), ref)
            if kind == 'learners':
                if set(terms(q)) & set(terms(d['text'])) or set(normalize(q).split()) & set(normalize(d['text']).split()):
                    raise ValueError((ref, q))
            add(kind, q, d, machine_written=True, review='second pass' if kind == 'learners' else 'author')

    def links(kind, condition):
        sql = """SELECT x.work,ra,y.work,rb FROM edges
                 JOIN books x ON x.id=a JOIN books y ON y.id=b
                 WHERE rawKind=? AND raEnd IS NULL AND rbEnd IS NULL AND """
        edges = sorted(db.execute(sql + condition, (kind,)))
        rng.shuffle(edges)
        return edges

    edges = links('ein mishpat', """(y.work LIKE 'sefaria:mishneh-torah-%'
                  OR y.work LIKE 'sefaria:shulchan-arukh-%') AND x.work NOT LIKE 'sefaria:rif-%'""")
    mult = Counter(r[3] for r in edges)
    seen = set()
    for bavli, count in ((True, 45), (False, 135)):
        for a, ra, b, rb in edges:
            if bavli != bool(re.fullmatch(r'.+ \d+[ab]:\d+', ra)):
                continue
            if not bavli and not a.startswith('sefaria:jerusalem-talmud-'):
                continue
            if b in train_works or a in train_works or mult[rb] > 1 or ra in seen:
                continue
            if any(ref not in rows_after_load(edition(w)) for w, ref in ((a, ra), (b, rb))):
                continue
            s, t = source(edition(b), rb), source(edition(a), ra)
            if not (8 <= len(terms(s['text'])) <= 80 and 8 <= len(terms(t['text'])) <= 200):
                continue
            if s['text'] in seen:
                continue
            add('ein', s.pop('text'), t, s)
            seen.update((ra, questions[-1]['text']))
            count -= 1
            if not count:
                break
        if count:
            raise ValueError(('insufficient links', bavli, count))

    # Introduce a real spelling or abbreviation change in every quotation.
    changes = {'אמר רבי': 'א״ר', 'אמר רב': 'א״ר', 'רבי': 'ר׳', 'בית שמאי': 'ב״ש',
               'בית הלל': 'ב״ה', 'תנו רבנן': 'ת״ר', 'אמר ליה': 'א״ל', 'תלמידי חכמים': 'ת״ח',
               'אף על פי': 'אע״פ', 'דברי': 'דיברי', 'חכמים': 'חכמ׳', 'אומר': 'או׳',
               'כל': 'כול', 'לאמר': 'לאמור'}
    for tractate in ('berakhot', 'bava-kamma', 'pesachim', 'bava-metzia', 'megillah', 'yevamot'):
        e = edition('sefaria:' + tractate)
        choices = list(book(e))
        rng.shuffle(choices)
        count = 30
        for row in choices:
            d = source(e, row['ref'])
            words = normalize(d['text']).split()
            if not 12 <= len(words) <= 110:
                continue
            start = rng.randint(0, len(words)-12)
            excerpt = ' '.join(words[start:start+12])
            for original, replacement in changes.items():
                q = re.sub(r'(?<!\S)' + original + r'(?!\S)', replacement, excerpt, count=1)
                if q != excerpt and q not in seen:
                    add('quote', q, d, edit=[original, replacement], start=start)
                    seen.add(q)
                    count -= 1
                    break
            if not count:
                break
        if count:
            raise ValueError(tractate)

    def train(kind, candidates, count):
        used = set()
        for a, ra, b, rb in candidates:
            if a not in train_works or b not in train_works or ra in used or rb in used:
                continue
            one, two = source(edition(a), ra), source(edition(b), rb)
            if all(5 <= len(terms(r['text'])) <= 100 for r in (one, two)):
                training.append([kind, two, one])
                used.update((ra, rb))
                count -= 1
                if not count:
                    return
        raise ValueError((kind, count))

    train('ein', edges, 96)
    train('commentary', links('commentary', "x.work='sefaria:rashi-on-zevachim' AND y.work='sefaria:zevachim'"), 96)
    jps = json.loads(checked(Path('isaiah.json'), 'a01e25f1ae43c97749568ada9a5d0e69b613cd3c319610df282981912fea01df'))
    assert jps['license'] == 'Public Domain'
    w = 'sefaria:isaiah'
    for i, row in enumerate(book(edition(w))[:96]):
        ref = row['ref']
        ch, v = map(int, ref.split()[1].split(':'))
        training.append(['bitext', dict(work=w, ref=ref, edition=jps['versionTitle'],
                                         text=passage_text(jps['text'][ch-1][v-1])), source(edition(w), ref)])
    used = {d['work'] for _, q, p in training for d in (q, p)}
    disjoint(hold, used)
    assert len(questions) == len({q['text'] for q in questions}) == 660
    ordered = sorted(docs.values(), key=lambda d: sha(str((d['edition'], d['ref'])).encode()))
    write('corpus.json', ordered)
    write('test.json', questions)
    write('train.json', training)
    write('sources.json', provenance)
    write('split.json', dict(held_out=sorted(hold), train=sorted(used),
                             kinds=Counter(q['kind'] for q in questions), documents=len(ordered),
                             seed=20261227, primary='Recall@10', max_kind_loss=.02))
    print(len(ordered), len(hold), len(used), Counter(q['kind'] for q in questions))


train_works = {'sefaria:' + w for w in ('isaiah', 'zevachim', 'rashi-on-zevachim',
               'jerusalem-talmud-eruvin', 'mishneh-torah-eruvin', 'mishneh-torah-sabbath',
               'jerusalem-talmud-bava-metzia', 'mishneh-torah-hiring', 'mishneh-torah-sales')}

if __name__ == '__main__':
    main(Path(sys.argv[1]))
