"""Create a small QA-only signed archive from approved Catalog14 ZIPs, with disposable keys."""
import base64
import json
from pathlib import Path
import shutil
import sys
import zipfile

from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey
from cryptography.hazmat.primitives.serialization import Encoding, PublicFormat

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "Tools/CleanRoom"))
from work_links import DOMAIN, SOURCE, canonical, payload, sha


def encode(data):
    return base64.b64encode(data).decode()


def public(key):
    return encode(key.public_key().public_bytes(Encoding.Raw, PublicFormat.Raw))


def prepare(root, matrix, out):
    raw = (root / "catalog.json").read_bytes()
    if sha(raw) != "54289733f04044e121a74add5a7ef03bdf4b7dbd8d864e880cf85b60409799c1":
        raise ValueError("Catalog14 required")
    catalog = json.loads(raw)
    cases = [x for x in map(json.loads, matrix.read_text().splitlines()) if "CR5-Q071" <= x["id"] <= "CR5-Q090"]
    pairs = [[x["intended_source"], x["graph"]["target"]] for x in cases]
    works = {endpoint["work_id"] for pair in pairs for endpoint in pair}
    out.mkdir()
    (out / "Library").mkdir()
    books, reviews = {}, {}
    for name, book in catalog["books"].items():
        if book["workId"] not in works:
            continue
        books[name] = book
        path = out / "Library" / name
        shutil.copyfile(root / "Library" / name, path)
        if sha(path.read_bytes()) != book["sha256"]:
            raise ValueError(name)
        with zipfile.ZipFile(path) as archive:
            index = json.loads(archive.read(path.stem + "_index.json"))
        version = index["versions"][0]
        reviews[book["editionId"]] = dict(provenance=index["provenance"], categories=index["categories"],
                                           language=version["language"], versionTitle=version["versionTitle"])
    catalog.update(books=books, reviewSHA256=sha(canonical(reviews)))
    data = canonical(catalog)
    (out / "catalog.json").write_bytes(data)
    claims = canonical(dict(schema="internal-edition-archive-v1", rules="exact-work-edition-ref-v1",
                            scope="INTERNAL_ONLY", catalogSHA256=sha(data), reviewSHA256=catalog["reviewSHA256"]))
    book_key, link_key = Ed25519PrivateKey.generate(), Ed25519PrivateKey.generate()
    links = payload(matrix, sha(data))
    malicious = json.loads(links)
    malicious["rows"][0]["targetRef"] = "Rashi on Genesis 1:1"
    invalid = canonical(malicious)
    fixture = dict(bookPublicKey=public(book_key), bookPayload=encode(claims),
                   bookSignature=encode(book_key.sign(b"Maktabah internal edition archive admission v1\0" + claims)),
                   catalogSHA256=sha(data), reviewSHA256=catalog["reviewSHA256"],
                   publicKey=public(link_key), sourceSHA256=SOURCE,
                   cases=[[e["edition_id"] for e in p] + [e["ref"] for e in p] for p in pairs])
    for label, content, domain in [("valid", links, DOMAIN), ("changed", invalid, DOMAIN), ("wrongDomain", links, b"")]:
        fixture[label] = dict(payload=encode(content), pin=sha(content), signature=encode(link_key.sign(domain + content)))
    (out / "fixture.json").write_bytes(canonical(fixture))
    print("QA fixture", len(books), "real editions", len(pairs), "cases")


if __name__ == "__main__":
    prepare(*map(Path, sys.argv[1:]))
