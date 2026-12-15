"""Verify the reviewed schema 3 Zayit component. Does not authorize an app release."""
import argparse
import hashlib
import json
from pathlib import Path
import runpy
import subprocess

PORT = "Vendor/ZayitSearchPort"
TREE = "35cce4c0115931aac0f8935c996a71284fbd04e8"
RUST_TREE = "a41ec40b529c29bda8354350a9cf33c32672b71e"
REVIEW = "Scripts/CI/reviewed-zayit-schema3.inputs.json"
REVIEW_SHA = "249aa8c23ec0057f977cc733930066e35a9cf73c2627875305bf09d13e0c77e9"
VERIFIER = "Scripts/CI/local_engine_artifacts.py"
VERIFIER_SHA = "ca2d231538b2084181491c9f18480961c34a05761d2129b7cad40ff347a1600b"
FRAMEWORK = "MaktabahZayitSearch.xcframework"
LIBRARY = "libmaktabah_zayit_search.a"
HEADER = "maktabah_zayit_search.h"


def artifact():
    # Original build-ios-xcframework.sh, Rust 1.100.1, Xcode 27.2 (27B52).
    # dev_archive_crypt:builds/Maktabah/ariel02-core-fb345a15/
    row = {
        "framework": FRAMEWORK, "destination": PORT + "/build",
        "library": LIBRARY, "header": HEADER,
        "archive": {"name": FRAMEWORK + ".tar", "bytes": 124559360,
                    "sha256": "1bf3385deac15dde079b904d1be67042cfb96c0442e8450e6d2facdb95b6aa5f"},
        "framework_files": {"Info.plist": {"bytes": 1312,
                            "sha256": "860c6a4821885617716c5fdbf068da496dbc1c46bd005b41d5c9864ac58d63e2"}},
    }
    files = row["framework_files"]
    for platform, size, digest in (
        ("ios-arm64", 41732984, "3eda039266bf9ec867b33e2aa8f42ca52e5687c31ba3726af7c0abe336a60db1"),
        ("ios-arm64_x86_64-simulator", 82794920, "774c7a04e5001d16452234d7207a5443329f2fc8a67a19063362f826312fcef2"),
    ):
        files[platform + "/" + LIBRARY] = {"bytes": size, "sha256": digest}
        files[platform + "/Headers/" + HEADER] = {
            "bytes": 423, "sha256": "e2708de44e7f6cb43d656b1fe7824a6febf6729a19e6a0789311930b528acbba"}
        files[platform + "/Headers/module.modulemap"] = {
            "bytes": 76, "sha256": "9252228d2eb2c9da13c844c6be454ace057648d096af763d72913c7ce77d06ac"}
    return row


def verify(root, archive):
    """Check reviewed Git and physical sources, retained tar, installed files and Mach-O slices."""
    root = Path(root).resolve(strict=True)
    archive = Path(archive).absolute()
    verifier = root / VERIFIER
    if verifier.is_symlink() or hashlib.sha256(verifier.read_bytes()).hexdigest() != VERIFIER_SHA:
        raise RuntimeError("Unexpected local engine verifier")
    gate = runpy.run_path(str(verifier))
    require = gate["require"]
    gate["committed"](root, VERIFIER)
    raw = gate["committed"](root, REVIEW)
    require(hashlib.sha256(raw).hexdigest() == REVIEW_SHA, "Unexpected Zayit schema 3 review")
    review = json.loads(raw)
    require(gate["text"](root, "rev-parse", "HEAD:" + PORT) == TREE == review["producer_scope"]["accepted_tree"]
            and gate["text"](root, "rev-parse", "HEAD:" + PORT + "/Rust") == RUST_TREE,
            "Unexpected Zayit source tree")
    subprocess.run(["git", "-C", str(root), "merge-base", "--is-ancestor", review["component"], "HEAD"],
                   check=True)
    for name, entry in gate["tree_entries"](root, "HEAD", PORT).items():
        path = gate["regular"](root / name, root)
        require(entry["mode"] == "100644" and not path.stat().st_mode & 0o111
                and gate["text"](root, "hash-object", "--no-filters", "--", name) == entry["blob"],
                "Changed physical Zayit input: " + name)
    row = artifact()
    require(archive.name == row["archive"]["name"], "Unexpected Zayit archive name")
    gate["inspect_archive"](archive, row)
    installed = gate["inspect_framework"](root, row)
    return {"mode": "VERIFIED_ZAYIT_SCHEMA3_COMPONENT", "source_tree": RUST_TREE,
            "review_sha256": REVIEW_SHA, "retained_archive": str(archive),
            "retained_archive_sha256": row["archive"]["sha256"], "architectures": installed["architectures"],
            "built_files_sha256": {f"{PORT}/build/{FRAMEWORK}/{k}": v["sha256"]
                                   for k, v in installed["framework_files"].items()},
            "native_acceptance": False, "app_acceptance": False, "release_acceptance": False}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--root", type=Path, default=Path(__file__).resolve().parents[2])
    args = parser.parse_args()
    print(json.dumps(verify(args.root, args.archive), indent=2, sort_keys=True))
