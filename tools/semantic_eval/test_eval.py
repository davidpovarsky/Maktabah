import unittest

import numpy as np

from freeze import disjoint
from improve import expand, rerank, rrf, windows
from lexical import BM25
from reuse import strong
from storage import compress
from metrics import accept, measures, ranks, summary


class RetrievalTests(unittest.TestCase):
    def test_work_overlap_fails_even_if_edition_differs(self):
        with self.assertRaises(ValueError):
            disjoint(['a', 'b'], ['b', 'c'])

    def test_rank_cutoffs_stable_ties_and_metric_definitions(self):
        matrix = np.zeros((3, 11))
        rank = ranks(matrix, [0, 9, 10])
        np.testing.assert_array_equal(rank, [1, 10, 11])
        np.testing.assert_allclose(measures(rank), [[1, 1, 1, 1], [0, 1, .1, 1/np.log2(11)],
                                                    [0, 0, 1/11, 0]])
        with self.assertRaises(ValueError):
            ranks(np.array([[np.nan]]), [0])

    def test_fusion_requires_distinct_content_words(self):
        self.assertFalse(strong('דין דין דין דין של מי', 'דין של מי'))
        self.assertTrue(strong('דין אכילת מצה בערב פסח', 'אכילת מצה בערב פסח'))

    def test_signed_bytes_use_independent_document_scales(self):
        matrix = np.array([[-1, .5], [0, .05]], dtype='f')
        np.testing.assert_array_equal(compress(matrix), [[-127, 64], [0, 127]])

    def test_gate_uses_percentage_points_per_kind_and_cumulative_floor(self):
        queries = [{'kind': k} for k in 'ab' for _ in range(50)]
        initial = [1]*50 + [11]*50
        step = [11] + [1]*52 + [11]*47
        later = [11]*2 + [1]*56 + [11]*42
        self.assertTrue(accept(queries, step, initial, initial))
        self.assertFalse(accept(queries, later, step, initial))
        self.assertFalse(accept(queries, step, step, initial))

    def test_zero_lexical_evidence_does_not_change_order(self):
        sem = np.array([[.1, .8, .4]])
        np.testing.assert_array_equal(np.argsort(rrf(sem, sem*0)), np.argsort(sem))

    def test_reranker_cannot_promote_below_cutoff(self):
        order = rerank(np.arange(60)[None, :], np.arange(50)[None, :])
        self.assertEqual(order.argmax(), 10)
        np.testing.assert_array_equal(order[0, :10], np.arange(-59, -49))

    def test_overlapping_windows_reach_the_last_word(self):
        parts = list(windows(' '.join(map(str, range(121)))))
        self.assertEqual(len(parts), 3)
        self.assertEqual(parts[-1].split()[-1], '120')
        self.assertEqual(parts[1].split()[0], '48')

    def test_hebrew_and_aramaic(self):
        self.assertEqual(expand('א״ל מאי'), 'אמר ליה מה')
        index = BM25([dict(text='רַבִּי אמר'), dict(text='תנו רבנן')])
        self.assertGreater(index.search('רבי')[0], 0)
        self.assertEqual(index.search('רבי')[1], 0)

    def test_bootstrap_resamples_whole_works(self):
        res = summary(np.array([[1.], [0.], [1.]]), ['a', 'a', 'b'])
        self.assertEqual(res['lo'], [.5])
        self.assertEqual(res['hi'], [1.])


if __name__ == '__main__':
    unittest.main()
