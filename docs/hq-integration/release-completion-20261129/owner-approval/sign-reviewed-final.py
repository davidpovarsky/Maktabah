"""Derivative of the existing owner DPAPI helper for one exact final reviewed manifest.
No canonical verifier, public key, baseline or signing implementation is replaced.
The final review delta and all original source/manifest guards precede key access.
"""
from datetime import datetime, timedelta, timezone
from hashlib import sha256
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import sys
import win32crypt
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey
from cryptography.hazmat.primitives.serialization import load_der_private_key, load_pem_private_key

root = Path(sys.argv[1]).resolve()
manifest_path = Path(sys.argv[2]).resolve()
expected_manifest_sha = sys.argv[3]
external_key = sys.argv[4]
output_path = Path(sys.argv[5])
expected_candidate = sys.argv[6]
review_path = Path(sys.argv[7]).resolve()
expected_review_sha = sys.argv[8]
raw_review = review_path.read_bytes()
if sha256(raw_review).hexdigest() != expected_review_sha:
    raise SystemExit("Final review delta differs from its independently pinned bytes")
review = json.loads(raw_review)
if (review.get("schema") != "otzaria.owner-reviewed-final-delta/1"
        or set(review) != {"schema", "source_sha", "manifest_sha256", "registry_sha256",
                           "total_patches", "reuse_count", "signed_count", "changed"}
        or not isinstance(review.get("changed"), list)
        or not all(type(review.get(key)) is int and review[key] >= 0
                   for key in ("total_patches", "reuse_count", "signed_count"))
        or review["total_patches"] != review["reuse_count"] + review["signed_count"]):
    raise SystemExit("Malformed exact final owner review delta")
source_status = subprocess.check_output(["git", "status", "--porcelain", "--untracked-files=no"], cwd=root)
source_head = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=root, text=True).strip()
if source_head != expected_candidate or source_status:
    raise SystemExit("Signing checkout must match the supplied immutable reviewed candidate and be clean")

tool = root / "tools" / "sign_owner_approvals.py"
if sha256(tool.read_bytes().replace(b"\r\n", b"\n")).hexdigest() != "07e94cbb190d28d1a0f086f77d47bd8d921cea69bc87a130bd36829cfc0d0006":
    raise SystemExit("Original canonical owner signer implementation changed")
if sha256((root / "tools" / "verify_upstream_boundary.py").read_bytes().replace(b"\r\n", b"\n")).hexdigest() != "9733798a242382f59da99cb999a169e2c69c59010b336742e9a8fa151e837676":
    raise SystemExit("Unexpected canonical signing implementation")
spec = importlib.util.spec_from_file_location("maktabah_owner_signer", tool)
signer = importlib.util.module_from_spec(spec)
spec.loader.exec_module(signer)

raw_manifest = manifest_path.read_bytes()
if sha256(raw_manifest).hexdigest() != expected_manifest_sha:
    raise SystemExit("The manifest does not match the reviewed bytes")
manifest = json.loads(raw_manifest)
if (manifest.get("schema_version") != "1.3.0"
        or manifest.get("patch_format") != "git-full-index-v1"
        or manifest.get("pinned_upstream_sha") != "a0ed0df908a6cb38bc459d4baaeb400f447b2fc4"):
    raise SystemExit("Final approval requires the exact original upstream and complete Git diff contract")
if (review["manifest_sha256"] != expected_manifest_sha
        or review["source_sha"] != manifest["head_commit"]
        or review["total_patches"] != manifest["total_patches"]):
    raise SystemExit("Final review does not bind this exact complete manifest")
repo_id = "davidpovarsky/Maktabah"
base = "157729471b649a023a81f923be33fb7bfa6e41c9"
if manifest["base_commit"] != base:
    raise SystemExit("Unexpected owner-approved policy baseline")
if subprocess.run(["git", "merge-base", "--is-ancestor", manifest["head_commit"], source_head],
                  cwd=root).returncode:
    raise SystemExit("The exact reviewed app source must be an ancestor of the signing checkout")
signer.validate_manifest_preconditions(manifest, manifest_path.parent, str(root))
for row in manifest["patches"]:
    actual = subprocess.check_output(["git", "rev-parse", f"{source_head}:{row['path']}"], cwd=root, text=True).strip()
    if actual != row["head_blob_sha"]:
        raise SystemExit("Protected blob differs from the reviewed manifest")

relative_registry = "docs/architecture/UPSTREAM_EXCEPTION_REGISTER.json"
raw_registry = subprocess.check_output(["git", "show", f"{source_head}:{relative_registry}"], cwd=root)
if sha256(raw_registry.replace(b"\r\n", b"\n")).hexdigest() != review["registry_sha256"]:
    raise SystemExit("Original approved register changed since final review")
registry = json.loads(raw_registry)
now = datetime.now(timezone.utc)
signed_at = now.strftime("%Y-%m-%dT%H:%M:%SZ")
expiry = (now + timedelta(days=365)).strftime("%Y-%m-%dT%H:%M:%SZ")
payloads = signer.get_canonical_payloads(manifest, base, repo_id, expiry)
paths = {p["path"] for p in payloads}
previous_approvals = {
    entry["path"]: entry for entry in registry["exceptions"]
    if entry.get("path") in paths and entry.get("status") == "APPROVED"
}
historical = [entry for entry in registry["exceptions"]
              if entry.get("path") in paths and entry.get("status") != "APPROVED"]
registry.setdefault("superseded_unsigned_proposals", []).extend(historical)
active = [entry for entry in registry["exceptions"] if entry.get("path") not in paths]
for payload in payloads:
    active.append({
        "path": payload["path"],
        "patch_id": payload["patch_id"],
        "approval_ref": payload["patch_id"],
        "status": "OWNER_APPROVAL_REQUIRED",
        "expected_head_blob_sha": payload["head_blob_sha"],
        "patch_digest_sha256": payload["patch_digest_sha256"],
        "upstream_sha": manifest["pinned_upstream_sha"],
    })
registry["exceptions"] = active
signer.validate_register_identities(registry, payloads)

# This is the only expanded authorization scope. Its complete path/blob/diff/ID
# set was reviewed against the final product source and pinned before DPAPI use.
expected_changes = {}
for change in review["changed"]:
    if (not isinstance(change, dict)
            or set(change) != {"path", "patch_id", "head_blob_sha", "patch_digest_sha256"}
            or not all(isinstance(value, str) and value for value in change.values())
            or change["path"] in expected_changes):
        raise SystemExit("Malformed or duplicated exact protected change")
    expected_changes[change["path"]] = change
actual_changes = {
    payload["path"]: {key: payload[key] for key in
                      ("path", "patch_id", "head_blob_sha", "patch_digest_sha256")}
    for payload in payloads
    if payload["path"] not in previous_approvals
    or previous_approvals[payload["path"]]["patch_digest_sha256"] != payload["patch_digest_sha256"]
    or previous_approvals[payload["path"]]["patch_id"] != payload["patch_id"]
}
if actual_changes != expected_changes or len(actual_changes) != review["signed_count"]:
    raise SystemExit("Protected changes differ from the exact reviewed final source")
if len(payloads) - len(actual_changes) != review["reuse_count"]:
    raise SystemExit("Unchanged attestation count differs from final review")

identity = Path(os.environ["LOCALAPPDATA"]) / "Maktabah" / "OwnerVerification"
pin = (identity / "owner-signing.public.hex").read_text(encoding="ascii").strip()
if pin != external_key or sha256(bytes.fromhex(pin)).hexdigest() != "b0f0fa39ad1b59595699cd7eaef340a17567c9ff8dbe1408c2372c2a5866818b":
    raise SystemExit("The pinned owner key and GitHub's key differ")
_, private_bytes = win32crypt.CryptUnprotectData((identity / "owner-signing.dpapi").read_bytes(), None, None, None, 1)
try:
    if len(private_bytes) == 32:
        private_key = Ed25519PrivateKey.from_private_bytes(private_bytes)
    elif private_bytes.startswith(b"-----BEGIN PRIVATE KEY-----"):
        private_key = load_pem_private_key(private_bytes, password=None)
    else:
        private_key = load_der_private_key(private_bytes, password=None)
except (TypeError, ValueError):
    raise SystemExit("The local DPAPI data could not be decoded as a private key") from None
finally:
    del private_bytes
if not isinstance(private_key, Ed25519PrivateKey) or private_key.public_key().public_bytes_raw().hex() != pin:
    raise SystemExit("The recovered key is not the registered Ed25519 identity")
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PublicKey
public_key = Ed25519PublicKey.from_public_bytes(bytes.fromhex(pin))
reuse_count = 0
signed_count = 0
for entry, payload in zip(active[-len(payloads):], payloads, strict=True):
    old = previous_approvals.get(entry["path"])
    if old and old.get("patch_digest_sha256") == entry["patch_digest_sha256"]:
        attestation = old["owner_attestation"]
        old_expiry = attestation["expires_at"]
        old_message = signer.bg.construct_canonical_attestation_payload(
            repo=repo_id, path=entry["path"], base_sha=base,
            head_blob_sha=entry["expected_head_blob_sha"], patch_sha256=entry["patch_digest_sha256"],
            approval_id=entry["patch_id"], expires_at=old_expiry)
        if (old["patch_id"] != entry["patch_id"] or attestation["base_sha"] != base
                or attestation["signer_public_key"] != pin or attestation["repo"] != repo_id
                or datetime.fromisoformat(old_expiry.replace("Z", "+00:00")) <= now):
            raise SystemExit("The previous approval cannot be reused")
        public_key.verify(bytes.fromhex(attestation["signature"]), old_message)
        reuse_count += 1
    else:
        signature = private_key.sign(payload["canonical_bytes"])
        public_key.verify(signature, payload["canonical_bytes"])
        attestation = {
            "repo": repo_id,
            "approval_id": payload["patch_id"],
            "base_sha": base,
            "expected_head_blob_sha": payload["head_blob_sha"],
            "patch_digest_sha256": payload["patch_digest_sha256"],
            "signer_public_key": pin,
            "signature": signature.hex(),
            "signed_at": signed_at,
            "expires_at": expiry,
        }
        signed_count += 1
    entry["status"] = "APPROVED"
    entry["owner_attestation"] = attestation
if (reuse_count, signed_count) != (review["reuse_count"], review["signed_count"]):
    raise SystemExit("Signed and reused attestations differ from the exact reviewed final delta")
del private_key
registry.update(
    approval_gate_status="GATE_CLOSED_OWNER_APPROVED",
    status="APPROVED_OWNER_SIGNED",
    last_signed=signed_at,
    baseline_commit=base,
    owner_verification_public_key=pin,
    owner_review={"source_sha": manifest["head_commit"], "manifest_sha256": expected_manifest_sha},
)
with output_path.open("x", encoding="utf-8", newline="\n") as stream:
    json.dump(registry, stream, indent=2, ensure_ascii=False)
    stream.write("\n")
print(f"Verified {reuse_count} unchanged attestations and signed {signed_count} updated patches locally")
