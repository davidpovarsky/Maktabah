import json
import pathlib
import shutil
import tempfile
import unittest
from NpmProvenance import NpmProvenance


class ProvenanceControls(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix='zayit-npm-observer-')
        self.root = pathlib.Path(self.temp.name)
        self.output = self.root / 'source/SeforimApp/build/compose/binaries/graalvm-dmg'
        self.invocation = self.output / '.npm-cache/_npx/original'
        self.package = self.invocation / 'node_modules/electron-builder/package.json'
        self.package.parent.mkdir(parents=True)
        (self.root / 'EFFECTIVE-GRADLE-GRAPH.json').write_text(json.dumps({'packagingOutputDir': str(self.output)}))
        self.observer = NpmProvenance(self.root)

    def tearDown(self):
        self.temp.cleanup()

    def seed(self):
        self.package.write_text(json.dumps({'name': 'electron-builder', 'version': '26.0.0'}))
        (self.invocation / 'package-lock.json').write_text(json.dumps({'packages': {'node_modules/electron-builder': {'version': '26.0.0', 'resolved': 'https://registry.npmjs.org/electron-builder/-/electron-builder-26.0.0.tgz', 'integrity': 'sha512-fixture-only'}}}))

    def test_complete_original_documents_copied_exactly(self):
        self.seed()
        self.observer.sample(force=True)
        self.assertEqual({r['kind'] for r in self.observer.records}, {'package', 'lock'})
        for row in self.observer.records:
            self.assertEqual(pathlib.Path(row['source']).read_bytes(), pathlib.Path(row['copy']).read_bytes())

    def test_original_cache_cleanup_preserves_evidence(self):
        self.seed()
        self.observer.sample(force=True)
        shutil.rmtree(self.output / '.npm-cache')
        self.observer.sample(force=True)
        receipt = self.observer.finish()
        self.assertEqual(len(receipt['records']), 2)
        self.assertTrue(all(pathlib.Path(row['copy']).is_file() for row in receipt['records']))

    def test_partial_writer_is_not_acceptance(self):
        self.package.write_bytes(b'{"name":')
        self.observer.sample(force=True)
        self.assertEqual(self.observer.records, [])
        self.seed()
        self.observer.sample(force=True)
        self.assertEqual(len(self.observer.records), 2)

    def test_file_symlink_refused(self):
        target = self.root / 'other.json'
        target.write_text('{}')
        self.package.symlink_to(target)
        with self.assertRaises(OSError):
            self.observer.sample(force=True)

    def test_oversized_document_refused_before_copy(self):
        self.package.write_bytes(b' ' * (2**20 + 1))
        with self.assertRaisesRegex(RuntimeError, 'document_type_or_size'):
            self.observer.sample(force=True)
        self.assertEqual(self.observer.records, [])

    def test_duplicate_samples_have_no_growth(self):
        self.seed()
        self.observer.sample(force=True)
        before = (len(self.observer.records), self.observer.bytes)
        self.observer.sample(force=True)
        self.assertEqual((len(self.observer.records), self.observer.bytes), before)


if __name__ == '__main__':
    unittest.main(verbosity=2)
