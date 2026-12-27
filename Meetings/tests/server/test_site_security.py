import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

SITE = Path(__file__).resolve().parents[2] / "deploy/site"
with patch.object(sys, "path", [str(SITE), *sys.path]):
    import configure
    import keep


class SiteSecurity(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = root = Path(folder.name)
        for name in ("compose.yaml", "nginx.conf"):
            shutil.copy(SITE / name, root)
        previous = os.umask(0o077)
        self.addCleanup(os.umask, previous)
        with patch.object(os, "chown") as owners:
            configure.main(root, "meet.example.test", "turn.example.test", "203.0.113.10")
        self.owners = {str(path.relative_to(root)): (uid, gid) for (path, uid, gid), _ in owners.call_args_list}

    @unittest.skipUnless(shutil.which("docker"), "Compose required")
    def test_rendered_least_privilege_and_mount_boundaries(self):
        result = subprocess.run(["docker", "compose", "config", "--format", "json"],
                                cwd=self.root, capture_output=True, check=True)
        services = json.loads(result.stdout)["services"]
        writable = {"db": {"/var/lib/mysql"}, "broker": {"/data"}, "nats": {"/data"}, "room": {"/app/upload"}}
        for name, spec in services.items():
            with self.subTest(name=name):
                self.assertRegex(spec.get("user", ""), r"^[1-9]\d*:[1-9]\d*$")
                self.assertEqual(spec.get("cap_drop"), ["ALL"])
                self.assertFalse(spec.get("cap_add"))
                self.assertTrue(spec["read_only"])
                self.assertIn("no-new-privileges:true", spec["security_opt"])
                if name != "net":
                    self.assertEqual(spec["network_mode"], "service:net")
                    self.assertFalse(spec.get("ports"))
                mounts = spec.get("volumes", [])
                self.assertEqual({m["target"] for m in mounts if not m.get("read_only")}, writable.get(name,set()))
                for mount in mounts:
                    source = mount["source"]
                    self.assertNotIn(source, [str(self.root / n) for n in ("app", "config", "config/broker")])
                    if source == str(self.root / "certs"):
                        self.assertEqual(name, "gateway")
                    if "/config/" in source:
                        self.assertEqual(self.owners[str(Path(source).relative_to(self.root))][1],
                                         int(spec["user"].split(":")[1]))
        self.assertEqual(len(services["net"]["ports"]), 5)
        self.assertEqual(services["net"]["sysctls"]["net.ipv4.ip_unprivileged_port_start"], "80")
        self.assertEqual(services["uploads"]["volumes"][0]["target"], "/app/guard")
        self.assertFalse(services["media"].get("ulimits") or services["media"].get("pids_limit"))

    def test_private_settings_and_shared_cache_password(self):
        config = self.root / "config"
        room = json.loads((config / "room.yaml").read_text())
        password = room["redis_info"]["password"]
        self.assertGreaterEqual(len(password), 48)
        self.assertTrue(password == json.loads((config / "media.yaml").read_text())["redis"]["password"])
        self.assertTrue(("requirepass " + password) in (config / "valkey.conf").read_text())
        self.assertFalse(password in (config / "broker/broker.json").read_text())
        for name in ("broker/broker.json", "room.yaml", "media.yaml", "nats.conf", "valkey.conf", "db.env"):
            self.assertFalse((config / name).stat().st_mode & 0o007)
        self.assertEqual((config / "db.env").stat().st_mode & 0o777, 0o600)

    def test_only_public_ca_reaches_room(self):
        certs = self.root / "certs"
        certs.mkdir()
        (certs / "local.pem").write_text("-----BEGIN CERTIFICATE-----\nQUJD\n-----END CERTIFICATE-----\nprivate")
        with patch.object(keep, "ROOT", self.root):
            keep.public_ca({"services": {"room": {"environment": {"SSL_CERT_FILE": "/certs/local.pem"}}}})
        result = (certs / "room-ca/local.pem").read_text()
        self.assertIn("QUJD", result)
        self.assertNotIn("private", result)

    def test_incompatible_data_volume_is_not_chowned_in_place(self):
        (self.root / "existing").write_text("old")
        with patch.object(os, "chown") as chown, self.assertRaisesRegex(SystemExit, "backup"):
            keep.prepare_volume(self.root, 12002)
        chown.assert_not_called()
