from contextlib import closing
import json
import importlib.util, os, pathlib, sqlite3, subprocess, sys, tempfile, time, unittest
from unittest import mock

MEETINGS = pathlib.Path(__file__).parents[2]
SERVER = MEETINGS / "server"
spec = importlib.util.spec_from_file_location("keep", MEETINGS / "deploy/site/keep.py")
keep = importlib.util.module_from_spec(spec)
spec.loader.exec_module(keep)


def fake_install(root):
    # Exercise install and atomic renames without requiring root in the test suite.
    install = root / "install"
    install.write_text("""#!/bin/sh
if [ "$1" = -d ]; then shift 5; set -- -d "$@"; else shift 4; fi
exec /usr/bin/install "$@"
""")
    install.chmod(0o700)


class Restart(unittest.TestCase):
    def test_restart_waits_for_all_stops_before_starting_in_dependency_order(self):
        with tempfile.TemporaryDirectory() as folder:
            root = pathlib.Path(folder)
            for name in ("meetings", "compose.yaml"):
                (root / name).write_bytes((MEETINGS / "deploy/site" / name).read_bytes())
            (root / "meetings").chmod(0o700)
            (root / "data").mkdir()
            (root / "data/installation-id").write_text("a"*32+"\n")
            (root / "certs").mkdir()
            for name in ("fullchain.pem", "privkey.pem"):
                (root / "certs" / name).write_text("fixture")
            fake_install(root)
            docker = root / "docker"
            docker.write_text("""#!/bin/sh
echo "$1 $2" >> calls
if [ "$1" = run ] || [ "$2" = exec ]; then cat >/dev/null; fi
case "$*" in *check-network) echo "project db nats room-files" ;; "volume inspect"*) cat data/installation-id ;; esac
""")
            docker.chmod(0o700)
            result = subprocess.run(["./meetings", "restart"], cwd=root, capture_output=True,
                                    env={**os.environ, "PATH": folder + ":" + os.environ["PATH"]})
            self.assertEqual(result.returncode, 0)
            calls = (root / "calls").read_text().splitlines()
            self.assertEqual([line for line in calls if line.startswith("compose ")],
                             ["compose config", "compose stop", "compose up", "compose exec"])


class Certificates(unittest.TestCase):
    def test_new_certificate_only_checks_and_reloads_the_gateway(self):
        with tempfile.TemporaryDirectory() as folder:
            root = pathlib.Path(folder)
            for name in ("meetings", "compose.yaml"):
                (root / name).write_bytes((MEETINGS / "deploy/site" / name).read_bytes())
            (root / "certs").mkdir()
            for name in ("fullchain.pem", "privkey.pem"):
                (root / "certs" / name).write_text("fixture")
            (root / "config").mkdir()
            (root / "config/nginx.conf").write_bytes((MEETINGS / "deploy/site/nginx.conf").read_bytes())
            fake_install(root)
            docker = root / "docker"
            docker.write_text('#!/bin/sh\necho "$@" >> calls\n')
            docker.chmod(0o700)
            subprocess.run(["bash", "./meetings", "new-certificate"], cwd=root, check=True,
                           env={**os.environ, "PATH": folder + ":" + os.environ["PATH"]})
            self.assertEqual((root / "certs/gateway/privkey.pem").read_text(), "fixture")
            self.assertEqual((root / "calls").read_text().splitlines(),
                             ["compose exec -T gateway nginx -t", "compose exec -T gateway nginx -s reload"])

    def test_gateway_terminates_turn_tls_and_forwards_the_original_address(self):
        site = MEETINGS / "deploy/site"
        with tempfile.TemporaryDirectory() as folder:
            root = pathlib.Path(folder)
            (root / "nginx.conf").write_bytes((site / "nginx.conf").read_bytes())
            spec = importlib.util.spec_from_file_location("configure", site / "configure.py")
            configure = importlib.util.module_from_spec(spec)
            with mock.patch.object(sys, "path", [str(site), *sys.path]):
                spec.loader.exec_module(configure)
            previous = os.umask(0o077)
            try:
                with mock.patch.object(os, "chown"):
                    configure.main(root, "meet.example.test", "turn.example.test", "203.0.113.10")
            finally:
                os.umask(previous)
            turn = json.loads((root / "config/media.yaml").read_text())["turn"]
            self.assertTrue(turn["external_tls"] and turn["proxy_protocol"])
            self.assertNotIn("cert_file", turn)
            self.assertNotIn("key_file", turn)
            gateway = (root / "config/nginx.conf").read_text()
            self.assertIn("turn.example.test 127.0.0.1:5349", gateway)
            self.assertIn("include /etc/nginx/turn-tls.conf;", gateway)
            self.assertIn("proxy_set_header X-Real-IP $remote_addr;", gateway)
            self.assertIn("client_max_body_size 4m;", gateway)
            relay = (site / "turn-tls.conf").read_text()
            self.assertIn("listen 127.0.0.1:5349 ssl proxy_protocol;", relay)
            self.assertIn("set_real_ip_from 127.0.0.1;", relay)
            self.assertIn("proxy_protocol on;", relay)
            self.assertIn(f"proxy_pass 127.0.0.1:{turn['tls_port']};", relay)
            self.assertIn("turn-tls.conf:/etc/nginx/turn-tls.conf:ro", (site / "compose.yaml").read_text())
            self.assertIn("turn-tls.conf", (site / "release.sh").read_text())

    def test_first_issue_then_only_reload_for_a_matching_changed_pair(self):
        with tempfile.TemporaryDirectory() as folder:
            root = pathlib.Path(folder)
            (root / "certs").mkdir()
            (root / ".env").write_text("DOMAIN=meet.example.test\nTURN_DOMAIN=turn.example.test\n")
            (root / "meetings").write_text('#!/bin/sh\necho "$1" >> calls\n')
            (root / "meetings").chmod(0o700)
            hook = root / "install-certificate"
            hook.write_bytes((MEETINGS / "deploy/site/install-certificate").read_bytes())

            def issue(name, names):
                subprocess.run(["openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "1",
                                "-subj", "/CN=meet.example.test", "-addext", "subjectAltName=" + names,
                                "-keyout", name + ".key", "-out", name + ".pem"], cwd=root,
                               check=True, capture_output=True)

            both = "DNS:meet.example.test,DNS:turn.example.test"
            issue("one", both)
            issue("two", both)
            issue("wrong", "DNS:meet.example.test")
            trust = root / "trust.pem"
            trust.write_bytes(b"".join((root / f"{n}.pem").read_bytes() for n in ("one", "two", "wrong")))

            def install(chain, key):
                return subprocess.run(["bash", str(hook), chain + ".pem", key + ".key"], cwd=root,
                                      env={**os.environ, "SSL_CERT_FILE": str(trust)}, capture_output=True).returncode

            self.assertEqual(install("one", "one"), 0)
            self.assertEqual(install("one", "one"), 0)
            self.assertNotEqual(install("wrong", "wrong"), 0)
            self.assertNotEqual(install("two", "one"), 0)
            self.assertFalse((root / "calls").exists())
            self.assertEqual((root / "certs/fullchain.pem").read_bytes(), (root / "one.pem").read_bytes())
            self.assertEqual(install("two", "two"), 0)
            self.assertEqual(install("two", "two"), 0)
            self.assertEqual((root / "calls").read_text(), "new-certificate\n")
            self.assertEqual((root / "certs/privkey.pem").stat().st_mode & 0o777, 0o600)


class HostCode(unittest.TestCase):
    def issue(self, folder, *extra):
        return subprocess.run([sys.executable, str(SERVER / "broker.py"), "--db", f"{folder}/db", "issue-owner",
                               "--output", "-", *extra], capture_output=True, text=True, cwd=folder)

    def test_a_host_code_can_last_for_hours_but_not_longer_than_three_days(self):
        with tempfile.TemporaryDirectory() as folder:
            for hours, seconds in ((None, 900), ("24", 86400), ("72", 259200)):
                with self.subTest(hours=hours):
                    before = time.time()
                    result = self.issue(folder, *(["--hours", hours] if hours else []))
                    self.assertEqual(result.returncode, 0, result.stderr)
                    self.assertGreater(len(result.stdout.strip()), 20)
                    with closing(sqlite3.connect(f"{folder}/db")) as db:
                        expires = db.execute("SELECT max(expires) FROM codes").fetchone()[0]
                    self.assertAlmostEqual(expires - before, seconds, delta=15)
            for hours in ("0", "-1", "73", "nan"):
                with self.subTest(hours=hours):
                    self.assertNotEqual(self.issue(folder, "--hours", hours).returncode, 0)


class Backup(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.old, self.new = pathlib.Path(folder.name, "old"), pathlib.Path(folder.name, "new")
        (self.old / "config/broker").mkdir(parents=True)
        (self.old / "data/broker").mkdir(parents=True)
        self.new.mkdir()
        (self.old / ".env").write_text("DOMAIN=meet.example.test\n")
        (self.old / "config/broker/broker.json").write_text("{}")
        (self.old / "config/media.yaml").write_text(json.dumps({
            "turn": {"allow_restricted_peer_cidrs": ["172.31.250.2/32"]}, "port": 7880}))
        with closing(sqlite3.connect(self.old / "data/broker/meetings.sqlite3")) as db, db:
            for table, columns in keep.TABLES.items():
                db.execute(f"CREATE TABLE {table} ({columns})")
            db.execute("INSERT INTO m_account_hosts VALUES ('a-host',1)")
            db.execute("CREATE TABLE m_messages (body TEXT)")
            db.execute("INSERT INTO m_messages VALUES ('private words')")

    def at(self, root):
        return mock.patch.multiple(keep, ROOT=root, DATABASE=root / "data/broker/meetings.sqlite3")

    def test_a_restore_brings_back_hosts_and_configuration_but_never_what_was_said(self):
        with self.at(self.old):
            keep.backup()
        copy, = (self.old / "backups").iterdir()
        self.assertEqual(copy.stat().st_mode & 0o077, 0)
        with self.at(self.new), mock.patch.object(os, "chown"):
            keep.restore(copy)
            with self.assertRaises(SystemExit):
                keep.restore(copy)
        self.assertEqual((self.new / ".env").read_text(), "DOMAIN=meet.example.test\n")
        self.assertTrue((self.new / "config/broker/broker.json").exists())
        self.assertTrue((self.new / "certs").is_dir())
        self.assertTrue((self.new / "acme").is_dir())
        database = self.new / "data/broker/meetings.sqlite3"
        with closing(sqlite3.connect(database)) as db:
            self.assertEqual(db.execute("SELECT owner FROM m_account_hosts").fetchall(), [("a-host",)])
        self.assertNotIn(b"private words", database.read_bytes())
        self.assertNotIn("m_messages", keep.rows(database))

    def test_start_refuses_unmigrated_turn_even_on_the_new_subnet(self):
        path = self.old / "config/media.yaml"
        media = json.loads(path.read_text())
        media["turn"].update(allow_restricted_peer_cidrs=["10.213.77.2/32"], tls_port=5349)
        path.write_text(json.dumps(media))
        network = {"services": {"net": {"networks": {"site": {"ipv4_address": "10.213.77.2"}}}}}
        with self.at(self.old), self.assertRaises(SystemExit):
            keep.check_network(network)

    def test_restore_moves_existing_turn_tls_to_gateway(self):
        path = self.old / "config/media.yaml"
        media = json.loads(path.read_text())
        media["turn"].update(tls_port=5349, proxy_protocol=True, cert_file="/certs/fullchain.pem",
                             key_file="/certs/privkey.pem", domain="turn.example.test")
        path.write_text(json.dumps(media))
        (self.old / "config/nginx.conf").write_text(
            "stream {\n    map $ssl_preread_server_name $target { turn.example.test 127.0.0.1:5349; default 127.0.0.1:8443; }\n}\n# custom\n")
        with self.at(self.old):
            keep.backup()
        copy, = (self.old / "backups").iterdir()
        with self.at(self.new), mock.patch.object(os, "chown"):
            keep.restore(copy)
            turn = json.loads((self.new / "config/media.yaml").read_text())["turn"]
            self.assertTrue(turn["external_tls"] and turn["proxy_protocol"])
            self.assertEqual(turn["tls_port"], 5350)
            self.assertEqual(turn["allow_restricted_peer_cidrs"], ["10.213.77.2/32"])
            self.assertNotIn("key_file", turn)
            gateway = (self.new / "config/nginx.conf").read_text()
            self.assertIn("include /etc/nginx/turn-tls.conf;", gateway)
            self.assertIn("# custom", gateway)
            keep.check_network({"services": {"net": {"networks": {"site": {"ipv4_address": "10.213.77.2"}}}}})

    def test_restore_migrates_only_the_old_turn_address(self):
        with self.at(self.old):
            keep.backup()
        copy, = (self.old / "backups").iterdir()
        with self.at(self.new), mock.patch.object(os, "chown"):
            keep.restore(copy)
            media = json.loads((self.new / "config/media.yaml").read_text())
            self.assertEqual(media, {"turn": {"allow_restricted_peer_cidrs": ["10.213.77.2/32"]}, "port": 7880})
            network = {"services": {"net": {"networks": {"site": {"ipv4_address": "10.213.77.2"}}}}}
            media["turn"].update(tls_port=5350, external_tls=True, proxy_protocol=True)
            (self.new / "config/media.yaml").write_text(json.dumps(media))
            (self.new / "config/nginx.conf").write_text("include /etc/nginx/turn-tls.conf;")
            keep.check_network(network)
            network["services"]["net"]["networks"]["site"]["ipv4_address"] = "10.213.77.3"
            with self.assertRaises(SystemExit):
                keep.check_network(network)

    def test_compose_uses_the_new_range(self):
        compose = (MEETINGS / "deploy/site/compose.yaml").read_text()
        self.assertIn("subnet: 10.213.77.0/29", compose)
        self.assertIn("ipv4_address: " + keep.INTERNAL_IP, compose)

    def test_setup_refuses_partial_installations_before_writing(self):
        for name in (".env", "data/broker/files/existing"):
            with self.subTest(name=name):
                root = self.new / name.split("/")[0].strip(".")
                existing = root / name
                existing.parent.mkdir(parents=True)
                existing.write_text("keep")
                result = subprocess.run([sys.executable, str(MEETINGS / "deploy/site/configure.py"),
                                         str(root), "meet.example.test", "turn.example.test", "127.77.0.1"],
                                        capture_output=True, text=True)
                self.assertIn("already configured", result.stderr)
                self.assertNotEqual(result.returncode, 0)
                self.assertEqual(existing.read_text(), "keep")
                self.assertFalse((root / "config").exists())

    def test_restore_refuses_partial_installations_before_writing(self):
        with self.at(self.old):
            keep.backup()
        copy, = (self.old / "backups").iterdir()
        for name in (".env", "data/broker/files/existing"):
            with self.subTest(name=name):
                root = self.new / name.split("/")[0].strip(".")
                existing = root / name
                existing.parent.mkdir(parents=True)
                existing.write_text("keep")
                with self.at(root), mock.patch.object(os, "chown"):
                    with self.assertRaises(SystemExit):
                        keep.restore(copy)
                self.assertEqual(existing.read_text(), "keep")
                self.assertFalse((root / "config").exists())

    def test_only_the_newest_copies_are_kept(self):
        (self.old / "backups").mkdir()
        for day in range(10, 30):
            (self.old / f"backups/meetings-202001{day}-000000.tar.gz").touch()
        with self.at(self.old):
            keep.backup()
        names = sorted(path.name for path in (self.old / "backups").iterdir())
        self.assertEqual(len(names), keep.KEEP)
        self.assertEqual(names[0], "meetings-20200117-000000.tar.gz")


if __name__ == "__main__":
    unittest.main()
