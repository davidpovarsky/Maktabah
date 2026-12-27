"""Synthetic checks for the catalogue importer. No network or book text."""
from pathlib import Path
import runpy
import unittest

importer = runpy.run_path(str(Path(__file__).resolve().parents[1] / "import-default-editions.py"))


class DefaultEditionsTests(unittest.TestCase):
    def setUp(self):
        self.row = dict(workKey="Example", role="source", language="he", languageFamilyName="hebrew",
                        versionTitle="Edition ", license="Public Domain", sourceURL="https://example.org/",
                        verdict="REPLACE_WHERE_PRESENT", excludeSections=["Example 2"])
        self.audit = dict(sections=[["Example 1", 3, 3, 3], ["Example 2", 4, 4, 4]], ineligible=["Example 2"])

    def test_exact_titles_and_whole_licence_labels(self):
        for label in ["Public Domain", "CC0", "CC BY", "CC-BY-SA"]:
            item = importer["edition"](dict(self.row, license=label))
            self.assertEqual(item["selection"]["title"], "Edition ")
        for label in ["", "Copyright", "unknown", "CC BY-NC", "CC-BY-NC-SA", "CC BY-ND", "CC BY (personal use)"]:
            with self.assertRaises(ValueError):
                importer["edition"](dict(self.row, license=label))
        with self.assertRaises(ValueError):
            importer["edition"](dict(self.row, role="translation"))

    def test_inclusions_and_exclusions_are_bounded_by_the_audit(self):
        self.assertEqual(importer["sections"](self.row, self.audit), {" 1": 3})
        del self.row["excludeSections"]
        self.row["includeSections"] = ["Example 1"]
        self.assertEqual(importer["sections"](self.row, self.audit), {" 1": 3})
        for bad in [["Example 2"], ["Example 10"], ["Other 1"]]:
            with self.assertRaises(ValueError):
                importer["sections"](dict(self.row, includeSections=bad), self.audit)

    def test_equal_counts_cannot_override_displaced_addresses(self):
        full = dict(workKey="Example", verdict="REPLACE")
        with self.assertRaises(ValueError):
            importer["sections"](full, self.audit)
        with self.assertRaises(ValueError):
            importer["sections"](full, dict(sections=[["Example 1", 3, 3, 2]], ineligible=[]))


if __name__ == "__main__":
    unittest.main()
