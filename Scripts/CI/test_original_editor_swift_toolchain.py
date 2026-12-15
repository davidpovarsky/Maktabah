"""Keep host-default drift distinct from compiler, SDK or producer target drift."""
import json
from pathlib import Path
import runpy
import unittest
from unittest.mock import patch

HERE = Path(__file__).parent
verify = runpy.run_path(str(HERE / "hq-original-editor-distribution.py"))["verify_swift_toolchain"]
config = json.loads((HERE / "original-editor-split-debug-917570b6.inputs.json").read_text())
pins = config["toolchain"]
compiler, target = pins["swift"].split("\nTarget: ")
host = compiler + "\nTarget: arm64-apple-macosx27.2.0"


class ToolchainTests(unittest.TestCase):
    def probe(self, native=host, expected=pins["swift"], sdk="27.2", **drift):
        answers = dict(xcode=pins["xcode"], native=native, producer=expected,
                       target=json.dumps(dict(compilerVersion=compiler, target=dict(triple=target))))
        answers.update(drift)
        def observe(argv, *, root, evidence, label):
            if label == "swift-producer":
                self.assertEqual(argv, ["xcrun", "swiftc", "-frontend", "-target", target, "-version"])
            return answers[label[6:]]
        with patch.dict(verify.__globals__, command=observe):
            verify(".", ".", config, expected, native, sdk)

    def test_identical_and_reproduced(self):
        self.probe(native=pins["swift"])
        self.probe()

    def test_reject_changes(self):
        for change in (dict(native=host.replace("clang-2100", "clang-2101")),
                       dict(native=host.replace("arm64", "x86_64")),
                       dict(native=host.replace("27.2.0", "27.3.0")),
                       dict(expected=pins["swift"].replace("27.0.0", "27.1.0")),
                       dict(sdk="27.0"), dict(xcode="Xcode 27.2\nBuild version 27B53"),
                       dict(producer=host), dict(target="{}"),
                       dict(target=json.dumps(dict(compilerVersion=compiler, target=dict(triple="arm64-apple-ios27.0"))))):
            with self.subTest(change=change), self.assertRaises(RuntimeError):
                self.probe(**change)


if __name__ == "__main__":
    unittest.main()
