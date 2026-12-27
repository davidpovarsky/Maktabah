import importlib.util
from pathlib import Path
import tempfile
import unittest


class ConversionLimit(unittest.TestCase):
    def setUp(self):
        spec = importlib.util.spec_from_file_location("converter", Path(__file__).parents[2]/"deploy/site/converter.py")
        self.converter = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(self.converter)
        root = tempfile.TemporaryDirectory()
        self.addCleanup(root.cleanup)
        self.out = Path(root.name)/"published"
        self.stage = Path(root.name)/"stage"
        self.out.mkdir()
        self.stage.mkdir()

    def test_parallel_page_batches_share_limit_with_pdf_and_sidecars(self):
        (self.out/"converted.pdf").write_bytes(b"a"*8192)
        (self.stage/"page_1.png").write_bytes(b"b")
        self.converter.publish(self.stage,self.out,False,limit=35000)
        self.assertTrue((self.out/"page_1.png").exists())
        (self.stage/"page_2.png").write_bytes(b"c")
        with self.assertRaises(ValueError):
            self.converter.publish(self.stage,self.out,False,limit=35000)
        self.assertFalse((self.out/"page_2.png").exists())

    def test_export_size_checked_before_copy_and_no_links(self):
        (self.stage/"export.pdf").write_bytes(b"a"*8192)
        with self.assertRaises(ValueError):
            self.converter.publish(self.stage,self.out,True,limit=4096)
        self.assertFalse(list(self.out.iterdir()))
        (self.stage/"extra").symlink_to(self.stage/"export.pdf")
        with self.assertRaises(ValueError):
            self.converter.publish(self.stage,self.out,True)
