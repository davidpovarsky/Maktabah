"""Full segment BM25 with the existing CleanRoom Hebrew tokenizer."""
from collections import Counter, defaultdict
import math
import pickle

import numpy as np

from text.search import normalize


class BM25:
    def __init__(self, docs):
        self.n = len(docs)
        counts = [Counter(normalize(d['text']).split()) for d in docs]
        avg = sum(c.total() for c in counts) / self.n
        inverted = defaultdict(list)
        for i, doc in enumerate(counts):
            bias = 1.2 * (.25 + .75 * doc.total() / avg)
            for word, tf in doc.items():
                inverted[word].append((i, 2.2 * tf / (tf + bias)))
        self.postings = {}
        for token, pairs in inverted.items():
            ids, weights = zip(*pairs)
            idf = math.log((self.n + 1) / (len(ids) + .5))
            self.postings[token] = np.array(ids, 'i'), np.array(weights, 'f') * idf

    def search(self, text):
        scores = np.zeros(self.n, 'f')
        for token in dict.fromkeys(normalize(text).split()):
            if token in self.postings:
                ids, weights = self.postings[token]
                scores[ids] += weights
        return scores

    def size(self):
        return len(pickle.dumps(self.postings, protocol=5))
