#!/usr/bin/env python3
"""Check that our own screens take their icons from MaayanotIcon.

Reads the Swift files in the folders that hold only our code and reports every
line that names an Apple symbol itself. The list of icons is
Source/ChavrusaText/Naming/MaayanotIcon.swift. Files of the original Maktabah
(Source/Core, Source/Features, Source/UI) keep their symbols and are not read,
apart from the few files there that are ours.

Exit status: 0 no new literals, 1 a file names a symbol, or ALLOWED has a line
that is no longer needed.
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OURS = [
    "Source/ChavrusaText", "Source/LibraryBackend", "Source/Otzaria", "Source/Sefaria",
    "Source/SefariaEmbedded", "Source/ZayitSearch",
    "Source/Features/Reader/iOS/iOSBookInfoAnchoredCard.swift",
    "Source/Features/Reader/iOS/iOSReaderWorkspaceView.swift",
    "Source/Features/Search/iOS/SearchResultCard.swift",
]
# A folder ends with "/".
ALLOWED = {
    # Not screens of ours, or a place that must have a literal.
    "Source/ChavrusaText/Dependencies/": "other projects' code",
    "Source/ChavrusaText/SystemIntegration/Background/Intents/MaktabahBackgroundShortcuts.swift":
        "App Shortcuts accept only a literal, read when the app is built",
    "Source/ChavrusaText/StudyWorkspace/StudyWorkspaceStore.swift": "the person's own profile icon, saved by name",
    "Source/ChavrusaText/StudyWorkspace/UI/StudyProfileMenu.swift": "the person's own profile icon, saved by name",
    # Still to move: these were being edited elsewhere on 2026-12-23.
    "Source/ChavrusaText/Annotations/LocalEditor/": "to move",
    "Source/ChavrusaText/Annotations/UnifiedEditors/": "to move",
}
# `systemImage: "x"`, `systemName: open ? "x" : "y"`, `symbol: "x"`; the value may be on the next line.
LITERAL = re.compile(r'\b(?:systemImage|systemName|systemImageName|systemSymbolName|symbol):[^"\n,)]*\n?[^"\n,)]*"[a-z0-9.]+"')


def without_comments(text):
    return re.sub(r"^\s*//.*$", "", text, flags=re.M)


def main():
    problems, used = [], set()
    for place in OURS:
        path = ROOT / place
        for file in [path] if path.suffix else sorted(path.rglob("*.swift")):
            name = file.relative_to(ROOT).as_posix()
            if "/Tests/" in name:
                continue
            text = without_comments(file.read_text(encoding="utf-8"))
            found = [text.count("\n", 0, m.start()) + 1 for m in LITERAL.finditer(text)]
            if not found:
                continue
            allowed = next((a for a in ALLOWED if name == a or a.endswith("/") and name.startswith(a)), None)
            if allowed:
                used.add(allowed)
            else:
                problems += [f"{name}:{line}: use MaayanotIcon instead of a symbol name" for line in found]
    problems += [f"{a}: no symbol names left; remove it from ALLOWED" for a in ALLOWED if a not in used]
    print("\n".join(problems) or "Every icon in our own screens comes from MaayanotIcon.")
    return bool(problems)


if __name__ == "__main__":
    sys.exit(main())
