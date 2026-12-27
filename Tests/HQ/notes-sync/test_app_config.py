"""The four extensions share AppConfig without linking the iOS account runner."""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
CONFIG = (ROOT / "Source/Core/Configuration/AppConfig.swift").read_text()


class AccountBootstrapTests(unittest.TestCase):
    def test_extension_builds_exclude_account_calls(self):
        project = (ROOT / "Maktabah.xcodeproj/project.pbxproj").read_text()
        settings = re.findall(r"isa = XCBuildConfiguration;(.*?)\n\t\t};", project, re.S)
        for target in ("SystemIntents", "Action", "SpotlightPreview", "Share"):
            configs = [item for item in settings if f'.chavrusatext.{target}";' in item]
            self.assertEqual(len(configs), 2, target)
            for config in configs:
                self.assertRegex(config, r"SWIFT_ACTIVE_COMPILATION_CONDITIONS = .*MAKTABAH_EXTENSION")
        stack = []
        for line in CONFIG.splitlines():
            token = line.strip()
            if token.startswith("#if "):
                stack.append(token)
            elif token.startswith("#else"):
                stack[-1] = token
            elif token == "#endif":
                stack.pop()
            if "NotesSyncAppStore" in line:
                self.assertIn("#if !MAKTABAH_EXTENSION", stack)
                self.assertIn("#if os(iOS)", stack)

    def test_queue_configuration_cannot_throw_into_database_alert(self):
        start = CONFIG.split("static func setupAnnotationsAndResults()", 1)[1]
        setup = start.split("try AnnotationStore.shared.setup", 1)[1].split("} catch", 1)[0]
        self.assertIn("try? NotesSyncAppStore().configure()", setup)


if __name__ == "__main__":
    unittest.main()
