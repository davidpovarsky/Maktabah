"""Build the exact approved Catalog14 internal projection; never supply host trust.

The signed input domain and original QA projection identifier stay byte-stable
because the independent publisher receipt attests the entire existing artifact.
The matrix-only payload() helper remains exclusively for reduced QA fixtures.
"""
import argparse
import hashlib
import json
from pathlib import Path

SOURCE = "abdac02c9fe25e9a4d7a77931337578b170f331204cc10cb2103769c01022169"
PROOF = "qa:asana:1221680959570255:receipt:19e93abc877ac457c540193b61b6febbbcf0fdd28719b206047a737bfef83636"
MATRIX_SHA = "86c85a3c20a0dc96f98a5ec5b9cc9098c5c53e346d20a7344d9016007101d9bb"
PROVIDER_ROWS = {
    "CR5-Q071": "5c9548b9a97bdd1673443e67f407ef64eea2519884de285dea545f6332d97bad",
    "CR5-Q072": "feae03118724ee64292289369cba2c7f5046c3d176acfcf0917afde087b81e3d",
    "CR5-Q073": "6160c1d4b1d038a2651a6d5c068098cb34d247b681742a08e01b75f19bcc6066",
    "CR5-Q074": "61c27e2011c8a7d0ddb6894556fd0e50b701ff85fe68840d8f31b88f1c6ba553",
    "CR5-Q075": "273c17961781745be0a56e22bc5a412cde820bb79565fe51a06b181e9ef6e466",
    "CR5-Q076": "a81eaaaf120656ecae3908edb0988733b034e08c09a03686d2f61b65e92107da",
    "CR5-Q077": "1710663c8f178fddc05416b7718584269bebf4b5ec4ad0935093a896523b64a2",
    "CR5-Q078": "925235c00f4ee4187594a9a31152b3cdcbca3189099f167e456f80b67608fd76",
    "CR5-Q079": "9f5e6f609ac9811557b17d4ca4fc18117c06bea79aec9365ae325a2d510dfb4c",
    "CR5-Q080": "89398bca909f3875127c5d25a9dc4bfd43c42b3b697dca84a2323ea5f20114e2",
    "CR5-Q081": "a07d5a714d6f5c7d0de44627987e2a3c54c3bc698d64c68b7061fe739037078d",
    "CR5-Q082": "8eea449c724d008893c2721ae967a16e5938c7c623eabddb252359ff666926d2",
    "CR5-Q083": "57de08bd86cdb8cb639e62614a99ede14951d18d40740ae6e8c2dcefb9caf569",
    "CR5-Q084": "52473d94e939aaa578b63d98b6ea5a4517dc010ba30217c567576c6459fa4788",
    "CR5-Q085": "f3a48a773dc6f990d88e086cd7b3f944a00d8ea63a8b21d27112ce6138cf5950",
    "CR5-Q086": "3ca1f4489bfbd3cdd797203b5520706c7b4a0a742f1d41ac0f0f9a7ca07508f0",
    "CR5-Q087": "e26ae6286abe01b3fb7ae9e2fb1af7cb9de94783b7a1bc1cfe4a3152bb68405f",
    "CR5-Q088": "a34326caea81535b86af7c49ef7e48cf55879dd84bc51066612596f80dc43946",
    "CR5-Q089": "e3fc7b7a6413675b39b6fe7a26766a521333f86a34404bf6cf30abd19ec6b7d2",
    "CR5-Q090": "d30bd9ba77fb066373b0a7859c6841fb9ca7797d83537cf434415f411594fdbc",
}
DOMAIN = b"maayanot.work-links.v1\0"
REVIEWED_ROWS = "57dc3d63a95e1cfe549e89bda01107d4c5729ba3ff3de6245c1129d523eb9c29"


def canonical(value):
    return json.dumps(value, separators=(",", ":"), sort_keys=True, ensure_ascii=False).encode()


def sha(data):
    return hashlib.sha256(data).hexdigest()


def unique(fields):
    if len(dict(fields)) != len(fields):
        raise ValueError("duplicate field")
    return dict(fields)


def reviewed_rows(matrix):
    accepted = [f"CR5-Q{i:03d}" for i in range(71, 91)]
    rows = {}
    raw = matrix.read_bytes()
    if sha(raw) != MATRIX_SHA:
        raise ValueError("matrix pin")
    for line in raw.splitlines():
        case = json.loads(line, object_pairs_hook=unique)
        key = case["id"]
        if key not in accepted:
            continue
        graph = case["graph"]
        source, target = case["intended_source"], graph["target"]
        if (key in rows or case["case"] != "graph" or
                graph["raw_citation_pair"] != [source["ref"], target["ref"]]):
            raise ValueError(key)
        rows[key] = dict(sourceWork=source["work_id"], sourceRef=source["ref"],
                         targetWork=target["work_id"], targetRef=target["ref"],
                         providerLine=graph["provider_csv_line"], providerRowSHA256=PROVIDER_ROWS[key],
                         kind="commentary", direction="forward")
    result = [rows[key] for key in accepted]
    if sha(canonical(result)) != REVIEWED_ROWS:
        raise ValueError("unreviewed provider tuple")
    return result


RECEIPT_SHA = "443fef450f5e8e9dcf9add1350c8faadf29c4e61241f2740ee918839da07c96f"
CATALOG14 = "54289733f04044e121a74add5a7ef03bdf4b7dbd8d864e880cf85b60409799c1"


def approved_payload(receipt, catalog_sha):
    """Derive rows solely from the exact independently verified source receipt."""
    data = receipt.read_bytes()
    if sha(data) != RECEIPT_SHA:
        raise ValueError("publisher provenance pin")
    proof = json.loads(data, object_pairs_hook=unique)
    if not (proof["scope"] == "INTERNAL_ONLY" and proof["catalogSHA256"] == catalog_sha == CATALOG14
            and proof["publisherManifestSHA256"] == SOURCE
            and proof["approvalAsana"] == "https://app.asana.com/0/0/1221587340482478/1221680959570255"
            and proof["casesWithSingleApprovedSourceMatch"] == len(proof["cases"]) == 20):
        raise ValueError("publisher scope")
    shards = {s["name"]: s["generation"] for s in proof["verifiedPublisherShards"]}
    rows = []
    for row in sorted(proof["cases"], key=lambda case: case["case"]):
        witness, = row.pop("approvedPublisherOccurrences")
        if (witness["providerRowSHA256"] != row["providerRowSHA256"]
                or shards[witness["member"]] != witness["publisherGeneration"]
                or witness["physicalLine"] <= 0 or row.pop("case") != f"CR5-Q{71 + len(rows):03d}"):
            raise ValueError("provider row mismatch")
        rows.append(row)
    result = canonical(dict(schema="maayanot.work-links.v1", scope=proof["scope"],
                            catalogSHA256=catalog_sha, sourceSHA256=SOURCE, proof=PROOF, rows=rows))
    if sha(canonical(rows)) != REVIEWED_ROWS or sha(result) != proof["candidateArtifactSHA256"]:
        raise ValueError("projection differs from approved artifact")
    return result


def payload(matrix, catalog_sha):
    """QA fixture only. Never used by the approved producer CLI."""
    if len(catalog_sha) != 64 or any(c not in "0123456789abcdef" for c in catalog_sha):
        raise ValueError("catalog pin")
    return canonical(dict(schema="maayanot.work-links.v1", scope="INTERNAL_ONLY",
                          catalogSHA256=catalog_sha, sourceSHA256=SOURCE, proof=PROOF,
                          rows=reviewed_rows(matrix)))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("receipt", type=Path, help="approved-publisher-provenance.json")
    parser.add_argument("catalog", type=Path)
    parser.add_argument("catalog_sha256")
    parser.add_argument("out", type=Path, help="empty staging directory")
    args = parser.parse_args()
    if sha(args.catalog.read_bytes()) != args.catalog_sha256:
        parser.error("catalog SHA mismatch")
    data = approved_payload(args.receipt, args.catalog_sha256)
    with (args.out / "work-links.json").open("xb") as file:
        file.write(data)
    print(json.dumps(dict(payloadSHA256=sha(data), sourceSHA256=SOURCE, receiptSHA256=RECEIPT_SHA,
                          catalogSHA256=args.catalog_sha256, scope="INTERNAL_ONLY",
                          messageSHA256=sha(DOMAIN + data), bytes=len(data)), sort_keys=True))
