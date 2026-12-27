"""CPU-only ONNX embedding adapters. Run from the evidence directory."""
import json
import hashlib
import shutil
import os
import sys
import time
from pathlib import Path

import numpy as np
import onnxruntime as ort
from tokenizers import Tokenizer


class Encoder:
    def __init__(self, name, limit=None):
        self.name = name
        root = Path(name)
        self.tok = Tokenizer.from_file(str(root / 'tokenizer.json'))
        self.tok.no_padding()
        if name == 'potion':
            from safetensors.numpy import load_file
            self.table = load_file(root / 'model.safetensors')['embeddings']
            self.prefix = ('', '')
            if limit:
                self.tok.enable_truncation(limit)
            return
        maximum = dict(e5=512, mini=128, gemma=2048, qwen=8192, bge=8192)[name]
        self.tok.enable_truncation(min(maximum, limit or maximum))
        opts = ort.SessionOptions()
        opts.intra_op_num_threads = int(os.environ.get('THREADS', 1))
        opts.add_session_config_entry('session.intra_op.allow_spinning', '0')
        self.session = ort.InferenceSession(str(root / 'model.onnx'), opts,
                                            providers=['CPUExecutionProvider'])
        self.prefix = dict(e5=('query: ', 'passage: '),
                           gemma=('task: search result | query: ', 'title: none | text: '),
                           qwen=('Instruct: Retrieve the relevant source passage for the query\nQuery: ', '')
                           ).get(name, ('', ''))
        self.output = 'sentence_embedding' if name in ('bge', 'gemma') else 'last_hidden_state'

    def batch(self, ids):
        if self.name == 'potion':
            summed = np.stack([self.table[[i for i in seq if i != 1]].sum(0) for seq in ids])
            return summed / np.maximum(np.linalg.norm(summed, axis=1, keepdims=True), 1e-9)
        n, width = len(ids), max(map(len, ids))
        x = np.full((n, width), dict(gemma=0, qwen=151643).get(self.name, 1), dtype=np.int64)
        mask = np.zeros_like(x)
        for i, seq in enumerate(ids):
            x[i, :len(seq)] = seq
            mask[i, :len(seq)] = 1
        inputs = dict(input_ids=x, attention_mask=mask)
        if self.name in ('e5', 'mini'):
            inputs['token_type_ids'] = np.zeros_like(x)
        if self.name == 'qwen':
            inputs['position_ids'] = np.tile(np.arange(width), (n, 1))
            for key in self.session.get_inputs()[3:]:
                inputs[key.name] = np.empty((n, 8, 0, 128), np.float32)
        y = self.session.run([self.output], inputs)[0]
        if self.name == 'qwen':
            y = y[np.arange(n), mask.sum(1) - 1]
        elif y.ndim == 3:
            y = (y * mask[:, :, None].astype('f')).sum(1)
        norms = np.linalg.norm(y, axis=1, keepdims=True)
        if not np.all(np.isfinite(norms) & (norms > 0)):
            raise ValueError('bad embedding')
        return y / norms

    def encode(self, texts, query=False, progress=False):
        start = time.monotonic()
        ids = [self.tok.encode(self.prefix[0 if query else 1] + t).ids for t in texts]
        order = sorted(range(len(ids)), key=lambda i: len(ids[i]))
        out = [None] * len(ids)
        i = 0
        while i < len(ids):
            batch = order[i:i+24]
            while len(batch) > 1 and len(ids[batch[-1]]) * len(batch) > 1024:
                batch.pop()
            for j, vec in zip(batch, self.batch([ids[k] for k in batch]), strict=True):
                out[j] = vec
            if progress and i // 250 != (i+len(batch)) // 250:
                print(query, i+len(batch), len(ids[batch[-1]]), round(time.monotonic()-start), flush=True)
            i += len(batch)
        return np.stack(out)


def leaderboard(name, he, en):
    # Use the pinned Sefaria Space evaluation.py for rankings and negative sampling.
    sys.path.append(str(Path.cwd()))
    import evaluation
    pairs = json.loads(Path('benchmark.json').read_text())
    assert len(pairs) == 3708
    assert len(he) == len(en) == len(pairs)
    sim = evaluation.compute_similarity_matrix(he, en)
    metrics = evaluation.compute_retrieval_metrics(sim)
    metrics['bitext_true_random'] = evaluation.compute_bitext_accuracy(sim)
    metrics['n'] = len(pairs)
    print(metrics)
    Path(name, 'sefaria.json').write_text(json.dumps(metrics))
    np.save(Path(name, 'sefaria.npy'), sim)


def space_model(name):
    # The Space defaults to empty prompts for unlisted custom encoders.
    model = Encoder(name, 2048 if name == 'gemma' else 512)
    if name != 'gemma':
        model.prefix = ('', '')
    return model


def run_shards(names):
    import fcntl
    data = Path('benchmark.json').read_bytes()
    if hashlib.sha256(data).hexdigest() != '5114ccf96807dafbf72d3dc8a156b019ac4e33b5d1add41e7b1aa94c4157099e':
        raise ValueError('benchmark drift')
    pairs = json.loads(data)
    for name in names:
        model = None
        folder = Path(name, 'space')
        folder.mkdir(exist_ok=True)
        files = []
        for k in ('he', 'en'):
            parts = []
            for i in range(0, len(pairs), 128):
                out = folder / f'{k}-{i:04}.npy'
                parts.append(out)
                if out.exists():
                    continue
                with out.with_suffix('.lock').open('a') as lock:
                    try:
                        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
                    except BlockingIOError:
                        continue
                    if out.exists():
                        continue
                    if shutil.disk_usage('/').free < 30 * 10**9:
                        raise OSError('disk floor')
                    if model is None:
                        model = space_model(name)
                    start = time.monotonic()
                    embeddings = model.encode([p[k] for p in pairs[i:i+128]], k == 'he')
                    with out.with_suffix('.part').open('wb') as f:
                        np.save(f, embeddings)
                    out.with_suffix('.part').rename(out)
                    print(name, k, i, round(time.monotonic()-start, 2), flush=True)
            files.append(parts)
        del model
        with (folder / 'score.lock').open('a') as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            if all(p.exists() for parts in files for p in parts) and not Path(name, 'sefaria.json').exists():
                leaderboard(name, *(np.vstack([np.load(p) for p in parts]) for parts in files))


if __name__ == '__main__':
    run_shards(sys.argv[1:])
