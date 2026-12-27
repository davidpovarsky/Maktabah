"""Sequential experiments on the phone-sized E5 candidate. Never fit on evaluation works."""
from functools import lru_cache
import json
from pathlib import Path
import re
from time import perf_counter

import numpy as np

from baseline import frozen
from encode import Encoder
from freeze import disjoint, write
from hybrid.windows import folded, STOP
from lexical import BM25
from metrics import accept, ranks, targets
from text.search import normalize

EXPANSIONS = {'א״ר': 'אמר רבי', 'א״ל': 'אמר ליה', 'ר׳': 'רבי', 'ת״ר': 'תנו רבנן',
              'ת״ח': 'תלמיד חכם', 'ב״ש': 'בית שמאי', 'ב״ה': 'בית הלל',
              'אע״פ': 'אף על פי', 'או׳': 'אומר', 'מאי': 'מה', 'תא שמע': 'בוא ושמע',
              'היכי': 'כיצד', 'איכא': 'יש', 'פליגי': 'נחלקו', 'בעי': 'שאל',
              'תנן': 'שנינו', 'מכדי': 'הרי', 'למה לי': 'מדוע נדרש'}


def expand(text):
    for term, replacement in EXPANSIONS.items():
        text = re.sub(r'(?<!\w)' + term + r'(?!\w)', replacement, text)
    return text


def rrf(semantic, lexical):
    # A document with no lexical evidence gets zero contribution, regardless of tie order.
    sr = np.argsort(np.argsort(-semantic, kind='stable'), kind='stable')
    lr = np.argsort(np.argsort(-lexical, kind='stable'), kind='stable')
    return .7/(61+sr) + .3*(lexical > 0)/(61+lr)


def windows(text):
    words = text.split()
    for start in range(0, len(words), 48):
        yield ' '.join(words[start:start+72])
        if start+72 >= len(words):
            break


@lru_cache(maxsize=5000)
def features(text):
    words = normalize(text).split()
    content = set(words) - STOP
    return (content, set(map(folded, content)), set(zip(words, words[1:])),
            {w[i:i+3] for w in content for i in range(len(w)-2)})


def pair(q, p, cos, lex):
    a, b = features(q), features(p)
    return [cos, lex, *[len(x & y) / max(1, len(x)) for x, y in zip(a, b)]]


def top_features(qs, ps, cos, lex, order):
    return np.array([[pair(q, ps[j], cos[i, j], lex[i, j]) for j in row]
                     for i, (q, row) in enumerate(zip(qs, order, strict=True))])


def rerank(base, top_scores):
    order = np.argsort(-base, kind='stable')
    k = top_scores.shape[1]
    idx = np.argsort(-top_scores, kind='stable')
    order[:, :k] = np.take_along_axis(order[:, :k], idx, axis=1)
    return -np.argsort(order, kind='stable')


def fit_pairwise(qs, ps, cos, lex):
    # Positives are included even if the first stage missed them.
    neg = cos.copy()
    np.fill_diagonal(neg, -np.inf)
    hard = np.argsort(-neg, kind='stable')[:, :50]
    x = top_features(qs, ps, cos, lex, np.column_stack([np.arange(len(qs)), hard]))
    delta = (x[:, :1] - x[:, 1:]).reshape(-1, x.shape[-1])
    scale = delta.std(0).clip(.001)
    delta /= scale
    weights = np.zeros(x.shape[-1])
    for _ in range(150):
        weights += .1 * (delta.T @ (1 / (1 + np.exp(delta @ weights))) / len(delta) - .01 * weights)
    return weights / scale


def adapt(x, y):
    # A shared residual bottleneck on the frozen E5 output, trained by in-batch contrast.
    import torch
    import torch.nn.functional as F
    torch.manual_seed(20261227)
    net = torch.nn.Sequential(torch.nn.Linear(x.shape[1], 32, bias=False),
                              torch.nn.Linear(32, x.shape[1], bias=False))
    torch.nn.init.zeros_(net[1].weight)
    opt = torch.optim.AdamW(net.parameters(), lr=.003)
    a, b = torch.from_numpy(x), torch.from_numpy(y)
    losses = []
    for _ in range(6):
        for idx in torch.randperm(len(x)).split(32):
            u, v = [F.normalize(z + net(z)) for z in (a[idx], b[idx])]
            logits = (u @ v.T) / .03
            loss = F.cross_entropy(logits, torch.arange(len(idx)))
            opt.zero_grad()
            loss.backward()
            opt.step()
            losses.append(loss.item())
    write('adapter-loss.json', losses)
    np.savez('adapter.npz', down=net[0].weight.detach().numpy(), up=net[1].weight.detach().numpy())
    def project(z):
        with torch.no_grad():
            t = torch.from_numpy(z)
            return F.normalize(t + net(t)).numpy()
    return project


def experiment():
    queries, docs = frozen()
    gold = targets(queries, docs)
    path = Path('variants')
    path.mkdir(exist_ok=True)
    model = Encoder('e5', 256)
    qtext = [q['text'] for q in queries]
    ptext = [p['text'] for p in docs]
    qvec, pvec = [np.load('e5/'+name+'.npy') for name in ('queries', 'docs')]
    cos = qvec @ pvec.T
    original = current = ranks(cos, gold)
    log = []

    def trial(name, candidate):
        nonlocal current
        rid = ranks(candidate, gold)
        keep = accept(queries, rid, current, original)
        np.save(path/name, rid)
        log.append(dict(name=name, hits=int(sum(rid <= 10)), keep=keep))
        write('decisions.json', log)
        print(log[-1], flush=True)
        if keep:
            current = rid
        return keep

    expanded = list(map(expand, qtext))
    alternative = qvec.copy()
    changed = [i for i, t in enumerate(expanded) if t != qtext[i]]
    for i in changed:
        alternative[i], = model.encode([expanded[i]], True)
    if trial('01_expand', alternative @ pvec.T):
        qtext, qvec = expanded, alternative

    headings = [p['ref'] + ' | ' for p in docs]
    contextual = model.encode([h + t for h, t in zip(headings, ptext)], progress=True)
    if trial('02_heading', qvec @ contextual.T):
        pvec = contextual
    else:
        headings = [''] * len(docs)

    extra = [(i, headings[i]+chunk) for i, t in enumerate(ptext) if len(t.split()) > 72
             for chunk in windows(t)]
    ids = [i for i, _ in extra]
    chunks = model.encode([t for _, t in extra], progress=True)

    def similarity(q, p, c=None):
        result = q @ p.T
        if c is not None:
            np.maximum.at(result.T, ids, (q @ c.T).T)
        return result

    if not trial('03_windows', similarity(qvec, pvec, chunks)):
        chunks = None
    cos = similarity(qvec, pvec, chunks)
    index = BM25(docs)
    lex = np.stack([index.search(q) for q in qtext])
    fused = trial('04_weighted_rrf', rrf(cos, lex))
    base = rrf(cos, lex) if fused else cos

    train = json.loads(Path('train.json').read_text())
    disjoint(json.loads(Path('split.json').read_text())['held_out'],
             {d['work'] for _, q, p in train for d in (q, p)})
    tq, tp = [[item[i]['text'] for item in train] for i in (1, 2)]
    tquery, tdocs = model.encode(tq, True), model.encode(tp)
    index = BM25([item[2] for item in train])
    weights = fit_pairwise(tq, tp, tquery @ tdocs.T, np.stack([index.search(q) for q in tq]))
    write('weights.json', weights.tolist())

    def second_stage(first, semantic):
        order = np.argsort(-first, kind='stable')[:, :50]
        top = top_features(qtext, ptext, semantic, lex, order) @ weights
        return rerank(first, top)

    start = perf_counter()
    reranked = second_stage(base, cos)
    write('rerank-time.json', (perf_counter()-start)*1000/len(queries))
    use_second = trial('05_pairwise', reranked)
    project = adapt(tquery, tdocs)
    tuned = similarity(project(qvec), project(pvec), project(chunks) if chunks is not None else None)
    candidate = rrf(tuned, lex) if fused else tuned
    trial('06_adapter', second_stage(candidate, tuned) if use_second else candidate)
    print(len(changed), 'expanded', len(extra), 'extra chunks')


if __name__ == '__main__':
    experiment()
