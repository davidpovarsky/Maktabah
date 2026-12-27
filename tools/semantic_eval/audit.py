"""Independent post-freeze checks on the exact inputs to every score."""
from collections import Counter
from pathlib import Path
import json
import re

from baseline import frozen
from freeze import disjoint
from vector.search import terms
from text.search import normalize


def audit():
    queries, docs = frozen()
    by_address = {(d['edition'], d['ref']): d for d in docs}
    assert len(docs) == len(by_address) == len({d['text'] for d in docs})
    assert len(queries) == len(set(q['text'] for q in queries)) == 660
    assert sum(bool(re.search('[א-ת]', q['text'])) for q in queries) >= 600
    training = json.loads(Path('train.json').read_text())
    split = json.loads(Path('split.json').read_text())
    assert Counter(q['kind'] for q in queries) == split['kinds']
    works = set()
    for q in queries:
        d = by_address[tuple(q['gold'])]
        assert q['work'] == d['work']
        works.add(d['work'])
        assert q['neighbors']
        for k in q['neighbors']:
            neighbor = by_address[tuple(k)]
            assert neighbor['edition'] == d['edition']
            assert abs(neighbor['ordinal']-d['ordinal']) == 1
        if q['kind'] == 'learners':
            assert q['machine_written'] and q['review'] == 'second pass'
            assert not set(terms(d['text'])).intersection(terms(q['text']))
        if q['kind'] == 'quote':
            excerpt = ' '.join(normalize(d['text']).split()[q['start']:q['start']+12])
            assert q['text'] != excerpt and q['edit'][1] in q['text']
        if q['kind'] == 'ein':
            works.add(q['origin']['work'])
            assert q['origin']['work'].startswith(('sefaria:mishneh-torah-', 'sefaria:shulchan-arukh-'))
    assert sorted(works) == split['held_out']
    train = {d['work'] for _, a, b in training for d in (a, b)}
    assert sorted(train) == split['train']
    disjoint(works, train)
    assert len(training) == 288
    assert {k for k, _, _ in training} == {'bitext', 'ein', 'commentary'}
    test_text = {normalize(d['text']) for d in docs+queries}
    collisions = [(k, d['ref']) for k, a, b in training for d in (a, b)
                  if normalize(d['text']) in test_text]
    assert not collisions, collisions
    print('Validated', len(queries), 'queries,', len(docs), 'documents,', len(training), 'training pairs')


if __name__ == '__main__':
    audit()
