"""One fresh process per model. Include warm, unbatched tokenization and exact search."""
from pathlib import Path
import json
import resource
import sys
from time import perf_counter

import numpy as np

from encode import Encoder
from freeze import checked, write


def frozen():
    manifest = checked(Path('FROZEN.sha256'), '8c0403f38c636da57bf7738c6883658bad3ca75ff49e7b66cde84f806d9421fd')
    for line in manifest.decode().splitlines():
        digest, name = line.split()
        checked(Path(name), digest)
    return [json.loads(Path(f+'.json').read_text()) for f in ('test', 'corpus')]


def profile(name, latency, **fields):
    write(name+'/profile.json', dict(ms=np.percentile(latency, [50, 95]).tolist(),
          rss_kib=resource.getrusage(resource.RUSAGE_SELF).ru_maxrss, n=len(latency), **fields))


def run(name):
    queries, docs = frozen()
    if name == 'lexical':
        from lexical import BM25
        Path(name).mkdir(exist_ok=True)
        index = BM25(docs)
        index.search('שלום')
        latency, scores = [], []
        for q in queries:
            start = perf_counter()
            scores.append(index.search(q['text']))
            np.argsort(-scores[-1], kind='stable')
            latency.append(1000*(perf_counter()-start))
        np.save(name+'/scores.npy', scores)
        profile(name, latency, bytes=index.size())
        return
    model = Encoder(name, 256)
    model.encode(['שלום'])
    start = perf_counter()
    matrix = model.encode([d['text'] for d in docs], progress=True)
    elapsed = perf_counter()-start
    np.save(name+'/docs.npy', matrix)
    latency, embeddings = [], []
    for q in queries:
        start = perf_counter()
        v, = model.encode([q['text']], True)
        np.argsort(-(matrix @ v), kind='stable')
        latency.append(1000*(perf_counter()-start))
        embeddings.append(v)
    np.save(name+'/queries.npy', embeddings)
    size = sum(f.stat().st_size for f in Path(name).glob('model.*'))
    profile(name, latency, bytes=size, tokenizer=Path(name, 'tokenizer.json').stat().st_size,
            dimensions=matrix.shape[1], doc_seconds=elapsed, doc_n=len(docs))


if __name__ == '__main__':
    run(sys.argv[1])
