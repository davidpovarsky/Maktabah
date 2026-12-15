"""Verify the exact additive Communication Kit source tree.

The original native15 and Sefaria verifiers still run against the real
checkout. Only their outer Vendor tree and inventory are viewed through the
verified inverse of the Kit addition. No SDK or runtime credit is inherited.
"""
from pathlib import Path


MODULE_PATH = "Scripts/CI/reviewed_communication_vendor.py"
FIELD = "communication_vendor_transition"
KIT_PATH = "Vendor/iTorahCommunicationKit"
KIT_NAME = b"iTorahCommunicationKit"
KIT_TREE = "3b0e5b5e18c2e55f44bb312871a2a0f76f669e74"
DONOR = "e0a4188c254c89b4839bd3e69c5d59340b20bacb"
PREVIOUS = "00bed1d786a3adb088d6e89b4d6b3cd2a7919f58"
PREVIOUS_VENDOR = "056a4842d42d15acf4ee5c8ac2501c246ac6b92e"
INTAKE = "2328a087a1d385996ef8b41674bece8aab44d477"
VENDOR = "b7a710c8f01a2b0bcfbaf02def67fc4d07d972c8"


def transition_record():
    return {
        "scope": "EXACT_ADDITIVE_COMMUNICATION_KIT_SOURCE_ONLY",
        "path": KIT_PATH,
        "donor": DONOR,
        "kit_tree": KIT_TREE,
        "component": INTAKE,
        "previous_source": PREVIOUS,
        "before_vendor_tree": PREVIOUS_VENDOR,
        "after_vendor_tree": VENDOR,
        "native_acceptance": False,
    }


def without_kit(raw, require):
    kept = bytearray()
    count = 0
    offset = 0
    while offset < len(raw):
        end = raw.find(b"\0", offset)
        require(end >= 0 and end + 21 <= len(raw), "Malformed current Vendor tree object")
        header = raw[offset:end].split(b" ", 1)
        require(len(header) == 2, "Malformed current Vendor tree entry")
        if header[1] == KIT_NAME:
            require(header[0] == b"40000" and raw[end + 1:end + 21].hex() == KIT_TREE,
                    "Communication Kit mode or source tree changed")
            count += 1
        else:
            kept.extend(raw[offset:end + 21])
        offset = end + 21
    require(count == 1, "Missing or duplicate Communication Kit tree")
    return bytes(kept)


class Admission:
    def __init__(self, root, source, head, gate):
        self.root = Path(root).resolve(strict=True)
        require, git, text = gate["require"], gate["git"], gate["text"]
        require(text(self.root, "rev-parse", "HEAD") == head
                and text(self.root, "rev-parse", INTAKE + "^") == PREVIOUS
                and gate["source_is_ancestor"](self.root, INTAKE, source)
                and gate["source_is_ancestor"](self.root, source, head)
                and text(self.root, "rev-parse", PREVIOUS + ":Vendor") == PREVIOUS_VENDOR,
                "Communication Kit intake is outside the exact reviewed lineage")
        raw = gate["committed_bytes"](self.root, MODULE_PATH)
        require(raw == Path(__file__).read_bytes()
                and raw == git(self.root, "show", source + ":" + MODULE_PATH),
                "Communication Vendor verifier changed or is absent from the source binding")
        kit = gate["vendor_entries"](self.root, INTAKE, KIT_PATH)
        require(len(kit) == 32 and all(row["mode"] == "100644" and row["kind"] == "blob"
                                      for row in kit.values())
                and set(git(self.root, "diff", "--name-only", "-z", "--no-renames",
                            PREVIOUS, INTAKE).decode().split("\0")[:-1]) == set(kit),
                "Communication Kit intake contains an unrelated change")
        predecessor = gate["vendor_entries"](self.root, PREVIOUS)
        require(kit.keys().isdisjoint(predecessor)
                and without_kit(git(self.root, "cat-file", "tree", VENDOR), require)
                    == git(self.root, "cat-file", "tree", PREVIOUS_VENDOR),
                "The complete Vendor inverse differs from the reviewed predecessor")
        for revision in (INTAKE, source, head):
            require(text(self.root, "rev-parse", revision + ":Vendor") == VENDOR
                    and text(self.root, "rev-parse", revision + ":" + KIT_PATH) == KIT_TREE
                    and gate["vendor_entries"](self.root, revision) == predecessor | kit,
                    "Vendor changed beyond the exact Communication Kit addition")
        self.head = head
        self.kit = kit
        self.actual_gate = gate
        self.physical = self.physical_hashes()

        revisions = {"HEAD", source, head}
        tree_requests = {("rev-parse", revision + ":Vendor") for revision in revisions}

        def predecessor_text(path, *args):
            if args in tree_requests and Path(path).resolve() == self.root:
                return PREVIOUS_VENDOR
            return text(path, *args)

        def predecessor_entries(repo, revision, path="Vendor"):
            if path == "Vendor" and revision in revisions and Path(repo).resolve() == self.root:
                return {name: dict(row) for name, row in predecessor.items()}
            return gate["vendor_entries"](repo, revision, path)

        self.gate = dict(gate, text=predecessor_text, vendor_entries=predecessor_entries)

    def physical_hashes(self):
        gate = self.actual_gate
        gate["require"](not gate["git"](self.root, "ls-files", "--others", "-z", "--", KIT_PATH),
                        "Unreviewed files are present inside the Communication Kit package")
        physical = gate["_verify_regular_git_files"](self.root, self.kit)
        gate["require"](gate["text"](self.root, "rev-parse", "HEAD") == self.head,
                        "Checkout changed during Communication Kit admission")
        return physical

    def verify_unchanged(self):
        self.actual_gate["require"](self.physical_hashes() == self.physical,
                                    "Communication Kit changed during the original Vendor checks")

    def report(self, previous):
        self.verify_unchanged()
        self.gate["require"](previous.get("vendor_tree") == PREVIOUS_VENDOR
                             and previous.get("native_qualified") is False,
                             "The original Vendor verifier did not prove the predecessor")
        return dict(previous, vendor_tree=VENDOR, communication_vendor_transition=transition_record(),
                    physical_source_sha256=previous["physical_source_sha256"] | self.physical)

    def recheck(self, observation):
        previous = predecessor_observation(observation, self.gate)
        self.gate["require"](observation.get(FIELD) == transition_record()
                             and observed_kit_hashes(observation) == self.physical,
                             "The previously admitted Communication Kit changed")
        return previous


def observed_kit_hashes(observation):
    return {path: digest for path, digest in observation["physical_source_sha256"].items()
            if path.startswith(KIT_PATH + "/")}


def predecessor_observation(observation, gate):
    gate["require"](observation.get(FIELD) == transition_record()
                    and observation.get("vendor_tree") == VENDOR
                    and observation.get("native_qualified") is False,
                    "Unpinned Communication Kit consumer observation")
    prior = {name: value for name, value in observation.items() if name != FIELD}
    prior["vendor_tree"] = PREVIOUS_VENDOR
    prior["physical_source_sha256"] = {
        path: digest for path, digest in observation["physical_source_sha256"].items()
        if not path.startswith(KIT_PATH + "/")
    }
    return prior
