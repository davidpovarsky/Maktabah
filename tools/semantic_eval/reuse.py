"""Exploratory follow-up on the deployed vector format. No re-embedding."""
from pathlib import Path
import sys
from time import perf_counter
import numpy as np

from baseline import frozen, profile
from catalog import load_catalog
from encode import Encoder
from hybrid.windows import STOP
from improve import rrf
from lexical import BM25
from metrics import accept, ranks, targets
from text.search import normalize


def strong(query, best):
    # Short Hebrew function words alone can be poor evidence for lexical fusion.
    return len((set(normalize(query).split()) - STOP) & set(normalize(best).split())) >= 4


def replay(root):
    queries, docs = frozen()
    model = Encoder('e5', 256)
    lexical = BM25(docs)
    matrix, *_ = load_catalog(root, docs)
    model.encode(['שלום'], True)
    base, scores, latency = [], [], []
    used = 0
    for q in queries:
        text = q['text']
        start = perf_counter()
        emb, = model.encode([text], True)
        dense = matrix @ emb
        sparse = lexical.search(text)
        if strong(text, docs[sparse.argmax()]['text']):
            used += 1
            result = rrf(dense, sparse)
        else:
            result = dense
        np.argsort(-result, kind='stable')
        latency.append(1000*(perf_counter()-start))
        base.append(dense)
        scores.append(result)
    gold = targets(queries, docs)
    current = ranks(np.stack(base), gold)
    # Single-query BLAS and matrix BLAS can break near-ties differently.
    reference = np.load('variants/catalog14.npy')
    np.testing.assert_allclose(np.stack(base), np.load('e5/queries.npy') @ matrix.T, atol=1e-5)
    assert np.array_equal(current <= 10, reference <= 10)
    candidate = ranks(np.stack(scores), gold)
    np.save('variants/conditional.npy', candidate)
    Path('conditional').mkdir(exist_ok=True)
    profile('conditional', latency, active=used, rank_diffs=int(sum(current != reference)), keep=accept(queries, candidate, current, current),
            lexical_bytes=lexical.size(), hits=int(sum(candidate <= 10)))


if __name__ == '__main__':
    replay(Path(sys.argv[1]))
