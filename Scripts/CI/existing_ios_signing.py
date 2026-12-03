#!/usr/bin/env python3
"""Select an installed App Store profile for the existing Distribution identity.

Read-only provisioning preflight. This never creates a certificate or profile,
imports a key, or grants signed-app acceptance. The original archive/IPA checks
still validate the actual compiled and signed product.
"""
from __future__ import annotations

import argparse
import contextlib
import fnmatch
import hashlib
import importlib.util
import io
import json
import plistlib
import re
import subprocess
from pathlib import Path

from system_signing_policy import SigningError, require, validate_profile


NO_COMPATIBLE_PROFILE = 3


def command(argv: list[str], *, data: bytes | None = None) -> bytes:
    result = subprocess.run(argv, input=data, capture_output=True, timeout=30)
    require(result.returncode == 0, "Signing inspection failed: " + " ".join(argv[:3]))
    return result.stdout


def identity_fingerprint(text: str, team: str) -> str:
    identities = re.findall(r'^\s*\d+\) ([A-Fa-f0-9]{40}) "(Apple Distribution:[^"\r\n]+)"',
                            text, re.MULTILINE)
    matches = {fingerprint.upper() for fingerprint, name in identities
               if name.endswith(" (" + team + ")")}
    require(len(matches) == 1, "Expected one valid existing Apple Distribution identity for the team")
    return matches.pop()


def normalize_serial(value: str) -> str:
    require(bool(re.fullmatch(r"[A-Fa-f0-9]+", value)), "Malformed certificate serial")
    return value.upper().lstrip("0") or "0"


def inspect_identity(keychain: Path, team: str, expected_serial: str) -> dict:
    fingerprint = identity_fingerprint(command([
        "security", "find-identity", "-v", "-p", "codesigning", str(keychain)
    ]).decode(), team)
    public_pem = command(["security", "find-certificate", "-a", "-c",
                          "Apple Distribution", "-p", str(keychain)])
    matches = {}
    for pem in re.findall(rb"-----BEGIN CERTIFICATE-----.*?-----END CERTIFICATE-----",
                          public_pem, re.DOTALL):
        der = command(["openssl", "x509", "-inform", "PEM", "-outform", "DER"], data=pem)
        if hashlib.sha1(der).hexdigest().upper() == fingerprint:
            matches[fingerprint] = der
    require(len(matches) == 1, "Valid signing identity has no matching public certificate in its keychain")
    der = matches[fingerprint]
    command(["openssl", "x509", "-inform", "DER", "-noout", "-checkend", "0"], data=der)
    metadata = command(["openssl", "x509", "-inform", "DER", "-noout", "-serial",
                        "-enddate", "-subject", "-nameopt", "RFC2253"], data=der).decode()
    fields = dict(line.split("=", 1) for line in metadata.splitlines() if "=" in line)
    require(normalize_serial(fields.get("serial", "")) == normalize_serial(expected_serial),
            "Existing identity does not match the original workflow's Distribution serial")
    subject = fields.get("subject", "").strip()
    require(bool(re.search(r"(?:^|,)OU=" + re.escape(team) + r"(?:,|$)", subject)),
            "Distribution certificate subject team mismatch")
    return {"sha1": fingerprint, "serial": normalize_serial(fields["serial"]),
            "subject": subject, "notAfter": fields["notAfter"], "keychain": str(keychain)}


def decode_profile(path: Path) -> tuple[dict, str]:
    require(path.is_file() and not path.is_symlink(), "Profile must be an existing regular file")
    raw = path.read_bytes()
    require(0 < len(raw) <= 1024 * 1024, "Provisioning profile exceeds its bounded inspection size")
    # Verify the CMS signature without importing profile certificates into a keychain.
    payload = command(["openssl", "cms", "-verify", "-noverify", "-inform", "DER"], data=raw)
    require(path.read_bytes() == raw, "Provisioning profile changed during inspection")
    profile = plistlib.loads(payload)
    require(isinstance(profile, dict), "Malformed provisioning profile")
    return profile, hashlib.sha256(raw).hexdigest()


def original_verifier():
    path = Path(__file__).with_name("verify-ios-signing-entitlements.py")
    spec = importlib.util.spec_from_file_location("original_main_signing_entitlements", path)
    require(spec is not None and spec.loader is not None, "Original main entitlement verifier is missing")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def validate_main_profile(profile: dict, declared: dict, identity: dict, team: str,
                          bundle: str, container: str, *, verifier=None) -> dict:
    groups = declared.get("com.apple.security.application-groups", [])
    require(isinstance(groups, list) and groups and all(isinstance(x, str) for x in groups),
            "Main target must declare its App Groups")
    record = validate_profile(profile, {"bundleIdentifier": bundle, "groups": groups},
                              team, identity["sha1"])
    original = verifier or original_verifier()
    captured = io.StringIO()
    try:
        with contextlib.redirect_stdout(captured):
            original.require_entitlements("App Store profile", profile["Entitlements"],
                                          team, bundle, container, allow_profile_wildcards=True)
            original.require_app_groups("App Store profile", profile["Entitlements"])
    except SystemExit as error:
        raise SigningError(captured.getvalue().strip() or "Original profile entitlement check failed") from error
    key = "com.apple.developer.associated-domains"
    if key in declared:
        domains = declared[key]
        require(isinstance(domains, list) and all(isinstance(x, str) and x for x in domains),
                "Main target " + key + " must be a string array")
        if domains:
            allowed = profile["Entitlements"].get(key, [])
            # Original profiles can authorize services with a scalar wildcard.
            if isinstance(allowed, str):
                allowed = [allowed]
            require(isinstance(allowed, list) and all(isinstance(x, str) and x for x in allowed),
                    "App Store profile has malformed " + key)
            require(all(any(fnmatch.fnmatchcase(domain, pattern) for pattern in allowed) for domain in domains),
                    "App Store profile does not authorize source-declared " + key)
    return record


def choose_profile(paths: list[Path], declared: dict, identity: dict, team: str,
                   bundle: str, container: str, *, decoder=decode_profile, verifier=None) -> tuple[dict | None, list[dict]]:
    require(len(paths) <= 512, "Installed profile inventory exceeds its bounded inspection count")
    accepted, rejected, seen = [], [], {}
    for path in sorted(set(paths), key=str):
        try:
            profile, raw_hash = decoder(path)
            record = validate_main_profile(profile, declared, identity, team, bundle, container,
                                           verifier=verifier)
        except (SigningError, ValueError, TypeError, KeyError, plistlib.InvalidFileException) as error:
            rejected.append({"path": str(path), "reason": str(error)})
            continue
        uuid = record["uuid"]
        require(uuid not in seen or seen[uuid] == raw_hash,
                "Installed profiles disagree for the same UUID")
        if uuid in seen:
            continue
        seen[uuid] = raw_hash
        accepted.append({**record, "sourcePath": str(path), "sourceSHA256": raw_hash})
    if not accepted:
        return None, rejected
    # Every candidate already passed the same identity, expiry and service checks.
    accepted.sort(key=lambda row: (row["expirationDate"], row["uuid"]), reverse=True)
    return accepted[0], rejected


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--keychain", required=True, type=Path)
    parser.add_argument("--team-id", required=True)
    parser.add_argument("--bundle-id", required=True)
    parser.add_argument("--container-id", required=True)
    parser.add_argument("--certificate-serial", required=True)
    parser.add_argument("--entitlements", required=True, type=Path)
    parser.add_argument("--profile", type=Path, help="Inspect an API-created profile before installing it")
    parser.add_argument("--out", required=True, type=Path)
    args = parser.parse_args()
    result = {"schemaVersion": 1, "status": "FAILED", "certificateCreated": False,
              "profileCreatedByThisHelper": False, "signedAppAcceptance": False}
    code = 1
    try:
        identity = inspect_identity(args.keychain, args.team_id, args.certificate_serial)
        result["identity"] = identity
        declared = plistlib.loads(args.entitlements.read_bytes())
        roots = [Path.home() / "Library/Developer/Xcode/UserData/Provisioning Profiles",
                 Path.home() / "Library/MobileDevice/Provisioning Profiles"]
        paths = [args.profile] if args.profile else [p for root in roots for p in root.glob("*.mobileprovision")]
        profile, refusals = choose_profile(paths, declared, identity, args.team_id,
                                           args.bundle_id, args.container_id)
        result["profileRefusals"] = refusals
        if profile is None:
            result["status"] = "NO_COMPATIBLE_PROFILE"
            code = NO_COMPATIBLE_PROFILE
        else:
            result.update(status="READY", profile=profile, reusedInstalledProfile=args.profile is None)
            code = 0
    except (OSError, ValueError, TypeError, KeyError, SigningError, subprocess.TimeoutExpired) as error:
        result["error"] = str(error)
    args.out.parent.mkdir(parents=True, exist_ok=True)
    with args.out.open("x", encoding="utf-8") as stream:
        json.dump(result, stream, indent=2, sort_keys=True)
        stream.write("\n")
    print(json.dumps({"status": result["status"], "report": str(args.out)}))
    return code


if __name__ == "__main__":
    raise SystemExit(main())
