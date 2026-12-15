"""Focused negative controls against real committed Vendor history."""
from pathlib import Path
import unittest

import final_integration_source as gate
import reviewed_sefaria_sanitizer as guard


class ZayitTransitionTests(unittest.TestCase):
    root = Path(__file__).resolve().parents[2]

    def setUp(self):
        self.head = gate.text(self.root, "rev-parse", "HEAD")
        self.entries = gate.vendor_entries(self.root, guard.ZAYIT_COMPONENT)

    def verify(self, **changes):
        return guard.zayit_inverse(self.root, self.head, self.head,
                                   dict(vars(gate), **changes), self.entries)

    def test_exact_inverse(self):
        self.assertEqual(self.verify(), gate.vendor_entries(self.root, guard.GESTURE_COMPONENT))

    def test_unrelated_change(self):
        del self.entries[guard.GITLINK]
        with self.assertRaisesRegex(RuntimeError, "inventory"):
            self.verify()

    def test_changed_review(self):
        with self.assertRaisesRegex(RuntimeError, "review changed"):
            self.verify(committed_bytes=lambda root, path: gate.committed_bytes(root, path) + b" ")

    def test_changed_patch(self):
        with self.assertRaisesRegex(RuntimeError, "leaf or patch"):
            self.verify(vendor_patch=lambda *args: {})

    def test_source_without_component(self):
        with self.assertRaisesRegex(RuntimeError, "ancestry"):
            guard.zayit_inverse(self.root, guard.ZAYIT_BASE, self.head, vars(gate), self.entries)

    def test_missing_review_in_consumer(self):
        transition = guard.transition_record(guard.ZAYIT_TREE)
        transition.pop("zayit_schema3_review")
        observation = {
            "vendor_tree": guard.ZAYIT_TREE,
            "native_test_api_transition": guard.original_module(self.root, vars(gate))["native_test_review"](),
            "sefaria_build_source": {"after": guard.AFTER, "sanitizer_source_transition": transition},
        }
        with self.assertRaisesRegex(RuntimeError, "consumer plan"):
            guard.observation_vendor_tree(observation, vars(gate))


if __name__ == "__main__":
    unittest.main()
