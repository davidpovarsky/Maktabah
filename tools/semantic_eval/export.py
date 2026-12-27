"""Prepare the separately attributable subset and tabular evidence outside Git."""
import csv
from pathlib import Path
import json
import numpy as np

from baseline import frozen
from freeze import write
from metrics import measures, summary


def subset():
    queries, docs = frozen()
    provenance = json.loads(Path('sources.json').read_text())
    pool = {(d['edition'], d['ref']): d for d in docs}
    rows = []
    editions = set()
    for q in queries:
        if q['kind'].startswith('fixed'):
            continue
        ed, ref = q['gold']
        source = q['origin'] or pool[ed, ref]
        editions.update((ed, source['edition']))
        editions.update(n[0] for n in q['neighbors'])
        license_id = 'CC BY 4.0' if q.get('machine_written') else provenance[source['edition']]['license']
        rows.append(dict(q, license=license_id, source_edition=source['edition']))
    assert len(rows) == 600
    write('candidates.json', [dict(work=d['work'], edition=d['edition'], ref=d['ref'])
                              for d in docs])
    write('open600.json', dict(queries=rows, sources={e: provenance[e] for e in editions},
                               credit='Sefaria links, CC BY, https://www.sefaria.org, filtered. '
                               'See edition attributions for source text. Quotes modified as marked. '
                               'Maayanot machine-written learner and concept items, CC BY 4.0.'))


def tables():
    stats = json.loads(Path('metrics.json').read_text())
    ranks = json.loads(Path('ranks.json').read_text())
    queries, _ = frozen()
    with open('report.tsv', 'w') as output:
        writer = csv.writer(output, delimiter='\t')
        writer.writerow(['local only, Meivin untested', 'kind', 'n', 'works', 'metric', 'estimate', 'lo95', 'hi95'])
        for model, sections in stats['rows'].items():
            for kind, values in sections.items():
                for i, name in enumerate(stats['columns']):
                    writer.writerow([model, kind, values['n'], values['works'], name,
                                     *(round(values[k][i], 6) for k in ('point', 'lo', 'hi'))])
    with open('hits.tsv', 'w') as output:
        writer = csv.writer(output, delimiter='\t')
        kinds = list(sorted({q['kind'] for q in queries}))
        writer.writerow(['local only, Meivin untested', 'total'] + kinds)
        for model, rr in ranks.items():
            writer.writerow([model, sum(r <= 10 for r in rr)] +
                            [sum(r <= 10 and q['kind'] == k for r, q in zip(rr, queries)) for k in kinds])


def board(names):
    data = json.loads(Path('benchmark.json').read_text())
    works = np.array([r['ref'].split('.')[0] for r in data])
    out = {}
    for m in names:
        matrix = np.load(m+'/sefaria.npy')
        stats = json.loads(Path(m, 'sefaria.json').read_text())
        assert matrix.shape == (3708, 3708) and np.isfinite(matrix).all()
        order = np.argsort(-matrix, axis=1)
        rank = (order == np.arange(len(data))[:, None]).argmax(1) + 1
        overall = summary(measures(rank), works)
        assert abs(overall['point'][1] - stats['recall_at_10']) < 1e-10
        out[m] = dict(stats, ci_R1_R10_MRR_nDCG=overall)
    write('leaderboard-local.json', out)


if __name__ == '__main__':
    subset()
    tables()
    board(['e5', 'mini', 'potion', 'bge', 'qwen', 'gemma'])
