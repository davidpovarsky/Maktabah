#!/usr/bin/env python3
"""Check that every string in the assistant's window has a Hebrew translation.

Reads the Swift files in Source/ChavrusaText/HanlinHostAdapter, finds each
localized string, and looks for Hebrew in the string table that it names. A
string without an entry appears in English in the Hebrew interface, and nothing
else reports it. Strings from the SDK's own tables are not checked here.

Exit status: 0 all strings have Hebrew, 1 a string lacks it.
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FOLDER = ROOT / "Source/ChavrusaText/HanlinHostAdapter"
TABLES = {
    None: ROOT / "Source/Localizable.xcstrings",
    "ITorahSharedAccounts": FOLDER / "ITorahSharedAccounts.xcstrings",
    "SystemIntegration": ROOT / "Source/ChavrusaText/SystemIntegration/Common/SystemIntegration.xcstrings",
}
# The second form is OtzariaHanlinSharedAccountConnection.text, which has its own table.
# The third form is a literal that SwiftUI looks up in the main table by itself.
CALL = re.compile(
    r'(?P<localized>String\(\s*localized:\s*|LocalizedStringResource\(\s*)"'
    r'|(?P<shared>(?:SharedAccountConnection|Self)\.text\(\s*)"'
    r'|(?P<view>\b(?:Text|Label|Button|Toggle|Picker|Section|TextField|SecureField|LabeledContent|Menu|Link'
    r'|ContentUnavailableView|LocalizedStringKey|ProgressView|DisclosureGroup)\(\s*'
    r'|\.(?:navigationTitle|accessibilityLabel|accessibilityHint|accessibilityValue|help|alert|confirmationDialog)\(\s*)"')


def literal(text, start):
    """The key of the literal whose opening quote is before start, and its end."""
    key, i = "", start
    while text[i] != '"':
        if text[i] != "\\":
            key += text[i]
            i += 1
        elif text[i + 1] == "(":
            depth, i = 1, i + 2
            while depth:
                depth += {"(": 1, ")": -1}.get(text[i], 0)
                i += 1
            key += "%@"
        else:
            key += {"n": "\n", "t": "\t"}.get(text[i + 1], text[i + 1])
            i += 2
    return key, i + 1


def strings(text):
    for match in CALL.finditer(text):
        key, end = literal(text, match.end())
        rest = re.match(r'\s*,\s*(table|bundle):\s*(?:"(\w+)")?', text[end:])
        if rest and rest.group(1) == "bundle":
            continue
        table = rest.group(2) if rest else ("ITorahSharedAccounts" if match.group("shared") else None)
        if re.search(r"[^\W\d_]", key.replace("%@", "")):
            yield text.count("\n", 0, match.start()) + 1, table, key


def has_hebrew(entries, key):
    # Integers are looked up as %lld, everything else as %@.
    shape = re.sub(r"%(?:\d+\$)?(?:lld|@)", "%@", key)
    for name, entry in entries.items():
        if re.sub(r"%(?:\d+\$)?(?:lld|@)", "%@", name) != shape:
            continue
        hebrew = entry.get("localizations", {}).get("he", {})
        if hebrew.get("stringUnit", {}).get("value", "").strip() or "variations" in hebrew:
            return True
    return False


def missing():
    entries = {name: json.loads(path.read_text(encoding="utf-8"))["strings"] for name, path in TABLES.items()}
    for path in sorted(FOLDER.rglob("*.swift")):
        for line, table, key in strings(path.read_text(encoding="utf-8")):
            if table not in entries or not has_hebrew(entries[table], key):
                yield path.relative_to(ROOT), line, table, key


if __name__ == "__main__":
    found = list(missing())
    for path, line, table, key in found:
        print(f"{path}:{line}: no Hebrew in {table or 'Localizable'}: {key!r}")
    print(f"{len(found)} string(s) without Hebrew")
    sys.exit(1 if found else 0)
