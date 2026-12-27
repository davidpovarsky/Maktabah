"""Check the leading encoder with signed-byte documents and conditional fusion."""
import numpy as np

from baseline import frozen
from freeze import write
from improve import rrf
from metrics import accept, ranks, scores, targets
from reuse import strong


def compress(matrix):
    # Same per-document scale as CleanRoom vector.search, independent of embedding width.
    scale = 127 / np.max(np.abs(matrix), axis=1, keepdims=True)
    quantized = np.rint(matrix * scale).astype(np.int8)
    return quantized


def evaluate():
    queries, docs = frozen()
    gold = targets(queries, docs)
    q = np.load('bge/queries.npy')
    compressed = compress(np.load('bge/docs.npy'))
    p = compressed.astype('f')
    p /= np.linalg.norm(p, axis=1, keepdims=True)
    dense = q @ p.T
    lexical = scores('lexical')
    active = np.array([strong(query['text'], docs[i]['text'])
                       for query, i in zip(queries, lexical.argmax(1))])
    combined = np.where(active[:, None], rrf(dense, lexical), dense)
    current = np.load('variants/catalog14.npy')
    base = ranks(scores('bge'), gold)
    verdicts = {}
    for name, matrix in [('bge_byte', dense), ('bge_byte_fusion', combined)]:
        result = ranks(matrix, gold)
        np.save('variants/'+name, result)
        verdicts[name] = dict(hits=int(sum(result <= 10)),
                              improves_catalog=accept(queries, result, current, current),
                              improves_bge=accept(queries, result, base, base))
    write('bge/storage.json', verdicts)


if __name__ == '__main__':
    evaluate()
