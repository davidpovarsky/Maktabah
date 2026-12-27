"""Measure the original mixed-precision baseline and estimate CPU encoding cost."""
from collections import defaultdict
from pathlib import Path
import json
import random
import sqlite3
import sys
import time
import zipfile

import numpy as np

from baseline import frozen
from encode import Encoder
from freeze import checked, write
from metrics import ranks, targets
from vector.assets import digest
from vector.search import passage_text

PINS = [
    ('084cf9c784caedaee3e863a4ee19f565210a4fa11713166689c56bf96903d00a',
     'adfdd3f0b982e5ad96850fd66b4e1278a83dfa8d9b5bf052395ee0e429b003d1'),
    ('d136a582ccd32cb506aa6c66c085487ea8dc16466b03a9402ffcb1abf5cb901b',
     '340fb3c131f0ef521ca6ab05787704a08abd03b6768bf38cc66435c7bc864e0d')]


def db(path, pin):
    if digest(path) != pin:
        raise ValueError(path)
    return sqlite3.connect(f'file:{path}?mode=ro&immutable=1', uri=True)


def load_catalog(root, docs):
    index = json.loads(checked(root/'catalog.json', '54289733f04044e121a74add5a7ef03bdf4b7dbd8d864e880cf85b60409799c1'))
    by_edition = {b['editionId']: (fn, b) for fn, b in index['books'].items()}
    selected = defaultdict(list)
    matrix = {}
    rng = random.Random(20261227)
    total = 0
    for part, size, pins in zip(('', 'addons/overlay14'), (1594077, 996873), PINS):
        directory = root / 'semantic' / part
        content = db(directory/'semantic-content.sqlite', pins[0])
        vectors = db(directory/'e5-fp16.sqlite', pins[1])
        low, high, n = content.execute('SELECT min(doc),max(doc),count(*) FROM passages').fetchone()
        assert n == high-low+1 == size
        total += n
        for i in rng.sample(range(low, high+1), round(size*512/2590950)):
            ed, ref = content.execute('SELECT edition_id,ref FROM passages p JOIN editions e '
                                      'ON p.edition=e.id WHERE doc=?', (i,)).fetchone()
            selected[ed].append(ref)
        eds = dict(content.execute('SELECT edition_id,id FROM editions'))
        for i, d in enumerate(docs):
            if d['edition'] not in eds:
                continue
            (doc,), = content.execute('SELECT doc FROM passages WHERE edition=? AND ref=?',
                                      (eds[d['edition']], d['ref']))
            w, e, ref, vector = vectors.execute('SELECT work_id,edition_id,ref,vector FROM docs WHERE id=?',
                                                (doc,)).fetchone()
            assert (w, e, ref) == (d['work'], d['edition'], d['ref'])
            assert len(vector) == 384 and i not in matrix
            matrix[i] = np.frombuffer(vector, np.int8).astype('f')
    x = np.stack([matrix[i] for i in range(len(docs))])
    x /= np.linalg.norm(x, axis=1, keepdims=True)
    return x, selected, by_edition, total


def sample(root, name):
    qs, docs = frozen()
    x, selected, by_edition, total = load_catalog(root, docs)
    if name == 'e5':
        v = np.load('e5/queries.npy')
        np.save('variants/catalog14.npy', ranks(v @ x.T, targets(qs, docs)))
    texts = []
    for ed, refs in selected.items():
        fn, meta = by_edition[ed]
        archive = root / 'Library' / fn
        assert digest(archive) == meta['sha256']
        with zipfile.ZipFile(archive) as z:
            rows = {d['ref']: d['text'] for d in json.loads(z.read(fn[:-4]+'.segments.json'))}
        texts.extend(passage_text(rows[r]) for r in refs)
    assert len(texts) == 512
    model = Encoder(name, 256)
    model.encode(['שלום'])
    start, cpu = time.monotonic(), time.process_time()
    vectors = model.encode(texts, progress=True)
    elapsed, used = time.monotonic()-start, time.process_time()-cpu
    output = 'cost.json' if name == 'e5' else name+'/cost.json'
    write(output, dict(n=len(texts), segments=total, editions_sampled=len(selected),
                            latency_s=elapsed, cpu_s=used, wall_h=elapsed*total/len(texts)/3600,
                            core_hours=used*total/len(texts)/3600, vector_bytes=total*vectors.shape[1]))


if __name__ == '__main__':
    sample(Path(sys.argv[1]), sys.argv[2] if len(sys.argv) > 2 else 'e5')
