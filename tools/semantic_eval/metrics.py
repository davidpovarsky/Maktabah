"""Exact rankings with single-address judgments, and paired, work-clustered bootstrap."""
from pathlib import Path

import numpy as np

from baseline import frozen
from freeze import write


def ranks(scores, gold):
    if len(gold) != len(scores) or np.any(np.asarray(gold) < 0) or np.any(np.asarray(gold) >= scores.shape[1]):
        raise ValueError("missing gold target")
    if not np.isfinite(scores).all():
        raise ValueError('invalid score')
    order = np.argsort(-scores, axis=1, kind='stable')
    return (order == np.asarray(gold)[:, None]).argmax(axis=1) + 1


def measures(rank):
    return np.stack([rank == 1, rank <= 10, 1 / rank,
                     (rank <= 10) / np.log2(1 + rank)], axis=1)


def subsets(queries):
    kind = np.array([q['kind'] for q in queries])
    yield 'all', np.ones(len(kind), bool)
    for k in sorted(set(kind)):
        yield k, kind == k
    yield 'new600', np.array([not k.startswith('fixed') for k in kind])
    for lang in ('he', 'en'):
        yield 'fixed20_' + lang, np.array([q.get('lang') == lang for q in queries]) & (kind == 'fixed20')
    for bavli in (False, True):
        yield 'bavli' if bavli else 'yerushalmi', (kind == 'ein') & np.array([
            q['work'].startswith('sefaria:jerusalem-talmud-') != bavli for q in queries])


def accept(queries, candidate, current, original):
    # The two-point budget also applies cumulatively against the starting E5.
    hits = [np.asarray(r) <= 10 for r in (candidate, current, original)]
    if hits[0].sum() <= hits[1].sum():
        return False
    for k in {q['kind'] for q in queries}:
        mask = np.array([q['kind'] == k for q in queries])
        if any(100 * (h[mask].sum() - hits[0][mask].sum()) > 2 * mask.sum() for h in hits[1:]):
            return False
    return True


def summary(values, groups):
    _, ids = np.unique(groups, return_inverse=True)
    n = max(ids) + 1
    totals = np.zeros((n, values.shape[1]))
    np.add.at(totals, ids, values)
    samples = np.random.default_rng(20261227).multinomial(n, np.full(n, 1/n), size=5000)
    draw = (samples @ totals) / (samples @ np.bincount(ids))[:, None]
    lo, hi = np.percentile(draw, [2.5, 97.5], axis=0)
    return dict(n=len(values), works=int(n), point=values.mean(0).tolist(), lo=lo.tolist(), hi=hi.tolist())


def targets(queries, docs):
    labels = {(d['edition'], d['ref']): i for i, d in enumerate(docs)}
    return [labels[tuple(q['gold'])] for q in queries]


def scores(name):
    if name == 'lexical':
        return np.load('lexical/scores.npy')
    return np.load(name+'/queries.npy') @ np.load(name+'/docs.npy').T


def report(names):
    queries, docs = frozen()
    gold = targets(queries, docs)
    data = {m: ranks(scores(m), gold) for m in names}
    for path in sorted(Path('variants').glob('*.npy')):
        data[path.stem] = np.load(path)
    groups = np.array([q['work'] for q in queries])
    rows = {}
    metrics = {m: measures(r) for m, r in data.items()}
    for name, values in metrics.items():
        rows[name] = {k: summary(values[mask], groups[mask]) for k, mask in subsets(queries)}
        if 'e5' in metrics:
            rows[name]['delta_e5'] = summary(values - metrics['e5'], groups)
        if 'catalog14' in metrics:
            rows[name]['delta_catalog14'] = summary(values - metrics['catalog14'], groups)
        print(name, np.round(rows[name]['all']['point'], 4),
              [round(v['point'][1], 3) for v in list(rows[name].values())[1:7]])
    write('metrics.json', dict(columns=['R1', 'R10', 'MRR', 'nDCG10'], rows=rows))
    write('ranks.json', {m: r.tolist() for m, r in data.items()})


if __name__ == '__main__':
    import sys
    report(sys.argv[1:] or ['lexical', 'e5', 'mini', 'potion', 'bge', 'qwen', 'gemma'])
