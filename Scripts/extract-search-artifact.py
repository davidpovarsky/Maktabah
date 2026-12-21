#!/usr/bin/env python3
"""Install a packaged search index the way the app does, checking every part.

Each part must have its declared size and SHA-256, start at its declared offset
and expand to its declared length. With --release, parts come from a GitHub
release one at a time, so the download never needs room for the whole package.
"""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import tempfile


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        while chunk := handle.read(8 * 1024 * 1024):
            digest.update(chunk)
    return digest.hexdigest()


def download(repository: str, tag: str, name: str, directory: Path) -> Path:
    subprocess.run(
        ["gh", "release", "download", tag, "--repo", repository, "--pattern", name, "--dir", str(directory)],
        check=True,
    )
    return directory / name


def extract(part: dict, packaged: Path, output: Path) -> None:
    name = part["assetName"]
    if packaged.stat().st_size != part["packagedBytes"] or sha256(packaged) != part["sha256"]:
        raise RuntimeError(f"part does not match its manifest entry: {name}")
    destination = output / part["destinationPath"]
    if not destination.resolve().is_relative_to(output.resolve()):
        raise RuntimeError(f"unsafe destination: {part['destinationPath']}")
    destination.parent.mkdir(parents=True, exist_ok=True)
    with destination.open("ab") as handle:
        if handle.tell() != part["destinationOffset"]:
            raise RuntimeError(f"part does not continue its file: {name}")
        subprocess.run(["zstd", "-d", "-q", "-c", str(packaged)], stdout=handle, check=True)
    if destination.stat().st_size != part["destinationOffset"] + part["uncompressedBytes"]:
        raise RuntimeError(f"part expanded to an unexpected size: {name}")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--manifest", type=Path, help="local manifest; with --release it must equal the published one")
    parser.add_argument("--manifest-name", required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--parts", type=Path, help="directory holding the packaged parts")
    parser.add_argument("--release", help="release tag to download the parts from")
    parser.add_argument("--repository", default="davidpovarsky/Maktabah")
    parser.add_argument("--compare", type=Path, help="original index that extraction must reproduce")
    args = parser.parse_args()
    if bool(args.parts) == bool(args.release):
        parser.error("give either --parts or --release")
    if args.output.exists():
        parser.error(f"{args.output} already exists")

    args.output.mkdir(parents=True)
    with tempfile.TemporaryDirectory(dir=args.output.parent) as work:
        temporary = Path(work)
        if args.release:
            manifest_path = download(args.repository, args.release, args.manifest_name, temporary)
            if args.manifest and args.manifest.read_bytes() != manifest_path.read_bytes():
                raise RuntimeError("the published manifest differs from the local one")
        else:
            manifest_path = args.manifest or args.parts / args.manifest_name
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
        body = manifest.get("lexicalArtifact", manifest)
        for part in body["parts"]:
            if args.release:
                packaged = download(args.repository, args.release, part["assetName"], temporary)
                extract(part, packaged, args.output)
                packaged.unlink()
            else:
                extract(part, args.parts / part["assetName"], args.output)

    files = {path.relative_to(args.output): path for path in args.output.rglob("*") if path.is_file()}
    extracted = sum(path.stat().st_size for path in files.values())
    if extracted != body["extractedBytes"]:
        raise RuntimeError(f"extracted {extracted} bytes, the manifest declares {body['extractedBytes']}")
    if sum(part["packagedBytes"] for part in body["parts"]) != body["packagedBytes"]:
        raise RuntimeError("the part sizes do not add up to packagedBytes")
    if args.compare:
        for relative, path in files.items():
            if sha256(path) != sha256(args.compare / relative):
                raise RuntimeError(f"extracted file differs from the original index: {relative}")
    print(json.dumps({
        "artifactIdentity": manifest["artifactIdentity"],
        "parts": len(body["parts"]),
        "files": len(files),
        "extractedBytes": extracted,
        "packagedBytes": body["packagedBytes"],
        "source": args.release or str(args.parts),
        "matchesOriginalIndex": bool(args.compare),
    }, indent=2))


if __name__ == "__main__":
    main()
