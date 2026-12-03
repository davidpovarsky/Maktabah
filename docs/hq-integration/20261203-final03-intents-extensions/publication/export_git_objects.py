#!/usr/bin/env python3
"""Export exact unsigned Git objects for the existing authenticated gh bridge.
Read-only: no worktree/index/ref writes, credentials, or network requests.
"""
import argparse, base64, datetime, hashlib, json, os, re, subprocess, sys
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument("--repository", required=True)
parser.add_argument("--base", required=True)
parser.add_argument("--head", required=True)
parser.add_argument("--exclude", action="append", default=[])
parser.add_argument("--max-bytes", type=int, default=32 * 1024 * 1024)
args = parser.parse_args()
repo = str(Path(args.repository).resolve())
for value in [args.base, args.head, *args.exclude]:
    if not re.fullmatch(r"[0-9a-f]{40}", value): raise SystemExit("Full SHA required")
env = dict(os.environ, GIT_NO_LAZY_FETCH="1", GIT_TERMINAL_PROMPT="0")
def git(*argv, data=None):
    return subprocess.check_output(["git", "-c", "gc.auto=0", "-c", "safe.directory=" + repo,
        "-C", repo, *argv], input=data, env=env, timeout=60)
git("merge-base", "--is-ancestor", args.base, args.head)
exclusions = ["^" + value for value in args.exclude]
oids = git("rev-list", "--objects", "--no-object-names", args.head, "^" + args.base, *exclusions).decode().splitlines()
oids = list(dict.fromkeys(oids))
if len(oids) > 2000: raise SystemExit("Object bound exceeded; use a separately reviewed range")
checked = git("cat-file", "--batch-check=%(objectname) %(objecttype) %(objectsize)",
    data=("\n".join(oids) + "\n").encode()).decode().splitlines() if oids else []
types, sizes = {}, {}
for line in checked:
    oid, kind, size = line.split()
    if kind not in ("blob", "tree", "commit"): raise SystemExit("Unsupported or missing object: " + line)
    types[oid], sizes[oid] = kind, int(size)
if sum(sizes.values()) > args.max_bytes: raise SystemExit("Memory/transfer bound exceeded")
raws = {oid: git("cat-file", types[oid], oid) for oid in oids}
for oid, raw in raws.items():
    if hashlib.sha1((types[oid] + " " + str(len(raw)) + "\0").encode() + raw).hexdigest() != oid:
        raise SystemExit("Raw object identity mismatch " + oid)
def entries(raw):
    out, at = [], 0
    while at < len(raw):
        space, end = raw.index(b" ", at), raw.index(b"\0", at)
        mode, name = raw[at:space].decode(), raw[space+1:end].decode("utf-8")
        child = raw[end+1:end+21].hex()
        if len(child) != 40 or "/" in name or name in ("", ".", ".."): raise SystemExit("Invalid tree entry")
        kind = "tree" if mode == "40000" else ("commit" if mode == "160000" else "blob")
        out.append(dict(path=name, mode="040000" if kind == "tree" else mode, type=kind, sha=child))
        at = end + 21
    return out
def commit(raw):
    header, message = raw.split(b"\n\n", 1)
    result = dict(message=message.decode("utf-8"), parents=[])
    for line in header.decode("utf-8").splitlines():
        key, value = line.split(" ", 1)
        if key == "tree": result["tree"] = value
        elif key == "parent": result["parents"].append(value)
        elif key in ("author", "committer"):
            match = re.fullmatch(r"(.*) <([^<>]*)> (\d+) ([+-])(\d{2})(\d{2})", value)
            if not match: raise SystemExit("Unsupported identity header")
            offset = (int(match[5])*60 + int(match[6])) * (1 if match[4] == "+" else -1)
            date = datetime.datetime.fromtimestamp(int(match[3]),
                datetime.timezone(datetime.timedelta(minutes=offset))).isoformat()
            result[key] = dict(name=match[1], email=match[2], date=date)
        else: raise SystemExit("Cannot reproduce commit header through unsigned API: " + key)
    return result
frames = [dict(kind="meta", base=args.base, head=args.head, excluded=args.exclude, headTree=git("rev-parse", args.head+"^{tree}").decode().strip(),
    objects=len(oids), rawBytes=sum(sizes.values()), counts={k:list(types.values()).count(k) for k in ("blob","tree","commit")})]
for oid in sorted(o for o in oids if types[o] == "blob"):
    frames.append(dict(kind="object", type="blob", sha=oid, bytes=len(raws[oid]),
        payload=dict(encoding="base64", content=base64.b64encode(raws[oid]).decode())))
tree_entries = {o:entries(raws[o]) for o in oids if types[o] == "tree"}
emitted = set()
def tree(oid):
    if oid in emitted: return
    for entry in tree_entries[oid]:
        if entry["type"] == "tree" and entry["sha"] in tree_entries: tree(entry["sha"])
    emitted.add(oid)
    frames.append(dict(kind="object", type="tree", sha=oid, bytes=len(raws[oid]), payload=dict(tree=tree_entries[oid])))
for oid in sorted(tree_entries): tree(oid)
for oid in git("rev-list", "--reverse", "--topo-order", args.head, "^"+args.base, *exclusions).decode().splitlines():
    frames.append(dict(kind="object", type="commit", sha=oid, bytes=len(raws[oid]), payload=commit(raws[oid])))
if len(frames)-1 != len(oids): raise SystemExit("Incomplete ordered graph")
digest = hashlib.sha256()
for frame in frames:
    line = (json.dumps(frame, ensure_ascii=True, separators=(",", ":")) + "\n").encode()
    digest.update(line); sys.stdout.buffer.write(line)
sys.stdout.buffer.write((json.dumps(dict(kind="end", objects=len(oids), sha256=digest.hexdigest()),
    separators=(",", ":")) + "\n").encode())
