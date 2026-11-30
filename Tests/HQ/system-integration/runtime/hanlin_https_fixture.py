#!/usr/bin/env python3
"""A real, bounded loopback HTTPS/SSE peer for the ORIGINAL Hanlin transport.

This is a protocol fixture, never a model, provider implementation or native
acceptance result. Only genuine XCTest/OS evidence can qualify the application.
TLS validation is normal: the disposable runtime trusts the freshly generated
test CA. No application URLSession delegate or product setting is changed.
"""
import hashlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
import re
import shutil
import socket
import ssl
import subprocess
import tempfile
import threading
import time
import uuid
from hanlin_runtime_evidence import validate_original_request

MAX_REQUEST_BYTES = 65_536
MAX_MODEL_REQUESTS = 12
MAX_CASES = 8
MAX_EVENTS = 64
MAX_STALL_SECONDS = 35
SCENARIOS = {"stop", "eof", "length", "oversize", "stall"}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def atomic_json(path, value):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = path.with_name(path.name + "." + uuid.uuid4().hex + ".tmp")
    try:
        with temporary.open("xb") as stream:
            os.chmod(temporary, 0o600)
            stream.write((json.dumps(value, ensure_ascii=False, indent=2) + "\n").encode())
        os.replace(temporary, path)
    finally:
        if temporary.exists():
            temporary.unlink()


def generate_certificates(private_directory, evidence_directory):
    """Keys remain outside retained artifacts; only public certs are retained."""
    private, evidence = Path(private_directory), Path(evidence_directory)
    private.mkdir(parents=True, exist_ok=True, mode=0o700)
    os.chmod(private, 0o700)
    evidence.mkdir(parents=True, exist_ok=True)
    openssl = shutil.which("openssl")
    require(openssl is not None, "The real TLS fixture requires installed OpenSSL")
    identity = uuid.uuid4().hex
    ca, leaf = private / "ca.pem", private / "server.pem"
    ca_key, leaf_key = private / "ca.key", private / "server.key"
    config = private / "certificate.cnf"
    config.write_text("""[req]
distinguished_name=subject
prompt=no
[subject]
CN=127.0.0.1
[server]
basicConstraints=critical,CA:FALSE
keyUsage=critical,digitalSignature,keyEncipherment
extendedKeyUsage=serverAuth
subjectAltName=IP:127.0.0.1,DNS:localhost
""", encoding="ascii")
    commands = [
        [openssl, "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-sha256", "-days", "1",
         "-subj", "/CN=Maktabah R6 disposable fixture " + identity,
         "-addext", "basicConstraints=critical,CA:TRUE",
         "-addext", "keyUsage=critical,keyCertSign,cRLSign",
         "-keyout", str(ca_key), "-out", str(ca)],
        [openssl, "req", "-new", "-newkey", "rsa:2048", "-nodes", "-sha256", "-config", str(config),
         "-keyout", str(leaf_key), "-out", str(private / "server.csr")],
        [openssl, "x509", "-req", "-in", str(private / "server.csr"), "-CA", str(ca),
         "-CAkey", str(ca_key), "-CAcreateserial", "-days", "1", "-sha256",
         "-extfile", str(config), "-extensions", "server", "-out", str(leaf)],
        [openssl, "verify", "-CAfile", str(ca), "-verify_ip", "127.0.0.1", str(leaf)],
    ]
    for command in commands:
        subprocess.run(command, check=True, capture_output=True, timeout=30)
    for path in private.iterdir():
        if path.is_file():
            os.chmod(path, 0o600)
    public = {}
    for name, path in (("ca", ca), ("server", leaf)):
        destination = evidence / (name + ".pem")
        shutil.copyfile(path, destination)
        public[name] = {"path": str(destination), "sha256": sha(destination.read_bytes()),
                        "bytes": destination.stat().st_size}
    return {"id": identity, "ca": ca, "certificate": leaf, "key": leaf_key, "public": public}


class TLSHTTPServer(ThreadingHTTPServer):
    def get_request(self):
        connection, address = self.socket.accept()
        connection.settimeout(5)
        try:
            return self.tls_context.wrap_socket(connection, server_side=True), address
        except BaseException:
            connection.close()
            raise


class HTTPSPeer:
    """One source-bound peer; every case and request has separate identity."""
    def __init__(self, output, certificates, source_revision, simulator_udid, evidence_root=None):
        self.output = Path(output)
        self.output.mkdir(parents=True, exist_ok=True)
        self.evidence_root = Path(evidence_root or self.output).resolve(strict=True)
        require(self.output.resolve().is_relative_to(self.evidence_root), "Fixture output escapes evidence root")
        self.source_revision, self.simulator_udid = source_revision, simulator_udid
        self.fixture_id = str(uuid.uuid4())
        self.lock, self.stopping = threading.RLock(), threading.Event()
        self.cases, self.faults = {}, []
        self.server = TLSHTTPServer(("127.0.0.1", 0), Handler)
        self.server.daemon_threads = True
        self.server.peer = self
        context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        context.minimum_version = ssl.TLSVersion.TLSv1_2
        context.load_cert_chain(str(certificates["certificate"]), str(certificates["key"]))
        self.server.tls_context = context
        self.origin = "https://127.0.0.1:" + str(self.server.server_port)
        self.thread = threading.Thread(target=self.server.serve_forever, daemon=True)
        self.thread.start()

    def add_case(self, selected, original):
        with self.lock:
            require(len(self.cases) < MAX_CASES, "R6 fixture case bound exceeded")
            token = str(uuid.uuid4())
            value = {"version": 1, "fixtureID": self.fixture_id, "caseID": selected["id"],
                "token": token, "sourceRevision": self.source_revision, "simulatorUDID": self.simulator_udid,
                "origin": self.origin, "controlURL": self.origin + "/control/" + token,
                "endpoint": self.origin + "/model/" + token + "/v1",
                "modelID": "maktabah-r6-" + token,
                "credential": "non-production-r6-fixture-" + str(uuid.uuid4()),
                "credentialScope": "Synthetic fixture value, never a production credential",
                "question": "מהו תוכן הקטע? בדיקת תעבורה " + token,
                "answer": "תשובת בדיקת התעבורה לקטע שנבחר: " + token,
                "sourceSHA256": original["source"]["sourceSHA256"],
                "sourceText": original["source"]["text"],
                "scenario": "stop", "requests": [], "events": [], "activeRequests": 0,
                "modelAttemptCount": 0, "refusals": []}
            self.cases[token] = value
            self._retain(value)
            return {key: value[key] for key in ("version", "fixtureID", "caseID", "token",
                "sourceRevision", "simulatorUDID", "origin", "controlURL", "endpoint", "modelID",
                "credential", "credentialScope", "question", "answer", "sourceSHA256")}

    def _public(self, value):
        return {key: item for key, item in value.items() if key not in {"credential", "sourceText"}}

    def _retain(self, value):
        atomic_json(self.output / value["token"] / "observation.json", self._public(value))

    def snapshot(self, token):
        with self.lock:
            require(token in self.cases, "Unknown fixture case")
            return json.loads(json.dumps(self._public(self.cases[token])))

    def control(self, token, document):
        with self.lock:
            require(token in self.cases, "Unknown fixture case")
            value = self.cases[token]
            if set(document) == {"scenario"}:
                require(document["scenario"] in SCENARIOS and value["activeRequests"] == 0,
                        "Cannot rearm an active or unknown original request")
                value["scenario"] = document["scenario"]
            elif set(document) in ({"event"}, {"event", "callerElapsedSeconds"}):
                require(document["event"] in {"before-run", "after-run", "before-native-cancel",
                    "after-native-cancel", "before-snippet-toggle", "after-snippet-toggle",
                    "before-disable", "after-disabled-invocation", "after-unavailable-invocation",
                    "before-deadline-expiration", "after-deadline-expiration"},
                    "Unknown native evidence marker")
                expiration = document["event"] == "after-deadline-expiration"
                require(("callerElapsedSeconds" in document) == expiration,
                        "Only actual deadline return records its caller interval")
                interval = {}
                if expiration:
                    seconds = float(document["callerElapsedSeconds"])
                    require(0 <= seconds <= 300, "Invalid native caller interval")
                    interval["callerElapsedSeconds"] = seconds
                require(len(value["events"]) < MAX_EVENTS, "R6 evidence marker bound exceeded")
                value["events"].append({"name": document["event"], "monotonicSeconds": time.monotonic(),
                    "requestCount": len(value["requests"]), "activeRequests": value["activeRequests"], **interval})
            else:
                raise ValueError("Unsupported fixture control")
            self._retain(value)
            return self.snapshot(token)

    def admit(self, token, body, authorization, tls_version):
        with self.lock:
            require(token in self.cases, "Unknown model fixture")
            value = self.cases[token]
            require(authorization == "Bearer " + value["credential"], "Wrong synthetic credential")
            require(len(value["requests"]) < MAX_MODEL_REQUESTS, "Model request bound exceeded")
            text = validate_original_request(body, value, value["sourceText"])
            request_id = str(uuid.uuid4())
            request_path = self.output / token / (request_id + "-request.json")
            request_path.parent.mkdir(parents=True, exist_ok=True)
            with request_path.open("xb") as stream:
                os.chmod(request_path, 0o600)
                stream.write(body)
            request = {"id": request_id, "scenario": value["scenario"], "startedMonotonic": time.monotonic(),
                "tlsVersion": tls_version, "requestSHA256": sha(body),
                "retainedRequest": {"path": request_path.relative_to(self.evidence_root).as_posix(), "sha256": sha(body),
                                    "bytes": request_path.stat().st_size},
                "sourceSHA256": sha(text.encode()), "questionSHA256": sha(value["question"].encode()),
                "status": "ACTIVE", "responseBytes": 0}
            value["requests"].append(request)
            value["activeRequests"] += 1
            self._retain(value)
            return value, request

    def model_attempt(self, token):
        with self.lock:
            require(token in self.cases, "Unknown model fixture")
            value = self.cases[token]
            value["modelAttemptCount"] += 1
            self._retain(value)
            require(value["modelAttemptCount"] <= MAX_MODEL_REQUESTS, "Model attempt bound exceeded")

    def refusal(self, token):
        # No credentials, request bodies or exception descriptions are logged.
        # Failed/misrouted attempts must not disappear from zero-network checks.
        with self.lock:
            if len(self.faults) < MAX_EVENTS:
                self.faults.append("MODEL_REQUEST_REFUSED")
            if token in self.cases:
                value = self.cases[token]
                if len(value["refusals"]) < MAX_MODEL_REQUESTS:
                    value["refusals"].append("MODEL_REQUEST_REFUSED")
                self._retain(value)

    def ended(self, token, request_id, status, response_bytes):
        with self.lock:
            value = self.cases[token]
            request = next(row for row in value["requests"] if row["id"] == request_id)
            request.update(status=status, responseBytes=response_bytes, endedMonotonic=time.monotonic())
            value["activeRequests"] -= 1
            self._retain(value)

    def stop(self):
        # Active requests are a failure, never relabelled as client cancellation.
        with self.lock:
            active = sum(value["activeRequests"] for value in self.cases.values())
        self.stopping.set()
        self.server.shutdown(); self.server.server_close(); self.thread.join(timeout=5)
        require(not self.thread.is_alive() and active == 0 and not self.faults,
                "Original model requests did not settle cleanly before fixture cleanup")


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *_):
        pass  # Never print credentials, provider bodies or source text.

    def json_response(self, status, document):
        body = json.dumps(document, ensure_ascii=False).encode()
        self.send_response(status); self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body))); self.send_header("Connection", "close")
        self.end_headers(); self.wfile.write(body); self.wfile.flush(); self.close_connection = True

    def body(self):
        require(self.headers.get("Transfer-Encoding") is None, "Chunked fixture requests are not admitted")
        size = int(self.headers.get("Content-Length", "-1"))
        require(0 <= size <= MAX_REQUEST_BYTES, "Fixture request size is outside its bound")
        self.connection.settimeout(10)
        body = self.rfile.read(size)
        require(len(body) == size, "Truncated provider request")
        return body

    def do_GET(self):
        try:
            match = re.fullmatch(r"/control/([0-9a-f-]{36})", self.path)
            require(match is not None, "Unknown fixture path")
            self.json_response(200, self.server.peer.snapshot(match[1]))
        except (ValueError, KeyError):
            self.json_response(400, {"error": "Fixture request refused"})

    def do_POST(self):
        token = None
        try:
            control = re.fullmatch(r"/control/([0-9a-f-]{36})", self.path)
            if control:
                self.json_response(200, self.server.peer.control(control[1], json.loads(self.body())))
                return
            match = re.fullmatch(r"/model/([0-9a-f-]{36})/v1/chat/completions", self.path)
            require(match is not None, "Unexpected original provider route")
            token = match[1]
            self.server.peer.model_attempt(token)
            value, request = self.server.peer.admit(token, self.body(), self.headers.get("Authorization"),
                                                   self.connection.version())
        except (ValueError, KeyError, TypeError):
            self.server.peer.refusal(token)
            self.json_response(400, {"error": "Fixture request refused"})
            return
        sent, status = 0, "SERVER_ERROR"
        def chunk(text=None, finish=None):
            nonlocal sent
            delta = {} if text is None else {"content": text}
            payload = {"id": "chatcmpl-" + token, "object": "chat.completion.chunk", "created": int(time.time()),
                "model": value["modelID"], "choices": [{"index": 0, "delta": delta, "finish_reason": finish}]}
            body = b"data: " + json.dumps(payload, ensure_ascii=False).encode() + b"\n\n"
            self.wfile.write(body); self.wfile.flush(); sent += len(body)
        try:
            self.send_response(200); self.send_header("Content-Type", "text/event-stream")
            self.send_header("Cache-Control", "no-store"); self.send_header("Connection", "close")
            self.end_headers()
            scenario = request["scenario"]
            chunk("X" * 24_577 if scenario == "oversize" else value["answer"])
            if scenario == "stall":
                deadline = time.monotonic() + MAX_STALL_SECONDS
                while time.monotonic() < deadline and not self.server.peer.stopping.is_set():
                    self.wfile.write(b": fixture heartbeat\n\n"); self.wfile.flush(); sent += 21
                    time.sleep(0.1)
                status = "SERVER_BOUND_REACHED"
            elif scenario == "eof":
                status = "INTENTIONAL_EOF_WITHOUT_FINISH"
            else:
                chunk(finish="length" if scenario == "length" else "stop")
                self.wfile.write(b"data: [DONE]\n\n"); self.wfile.flush(); sent += 14
                status = "FINISH_SENT"
        except (BrokenPipeError, ConnectionResetError, ssl.SSLError, socket.timeout):
            status = "CLIENT_DISCONNECTED"
        finally:
            self.close_connection = True
            self.server.peer.ended(token, request["id"], status, sent)
