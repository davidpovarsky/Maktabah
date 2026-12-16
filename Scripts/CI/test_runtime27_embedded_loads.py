import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import runtime27_hosted_communication_products as products


class EmbeddedLoads(unittest.TestCase):
    def test_installed_bundle_requires_both_loads(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            app = root / "Maktabah.app"
            app.mkdir()
            (app / "Maktabah").touch()
            (app / "Maktabah.debug.dylib").touch()
            names = ["LiveKitWebRTC", "RustLiveKitFFI"]
            loads = [f"{name}.framework/{name}" for name in names]
            for relative in loads:
                path = root / relative
                path.parent.mkdir()
                path.write_bytes(b"external")
            listing = "image:\n" + "".join(f"  @rpath/{p} (compatibility version 0.0.0)\n" for p in loads)
            with patch.object(products, "capture", side_effect=["launcher:", listing] * 5):
                for name, relative in zip(names, loads):
                    with self.assertRaisesRegex(ValueError, name):
                        products.verify_embedded_loads(root, app)
                    path = app / "Frameworks" / relative
                    path.parent.mkdir(parents=True)
                    path.write_bytes(b"embedded")
                self.assertEqual(set(products.verify_embedded_loads(root, app)), set(names))
                path.write_bytes(b"")
                with self.assertRaisesRegex(ValueError, names[-1]):
                    products.verify_embedded_loads(root, app)
                path.unlink()
                path.symlink_to(root / loads[-1])
                with self.assertRaisesRegex(ValueError, names[-1]):
                    products.verify_embedded_loads(root, app)

    def test_no_communication_loads(self):
        self.assertEqual(products.embedded_loads(Path("unused"), {"@rpath/Other.framework/Other"}), {})


if __name__ == "__main__":
    unittest.main()
