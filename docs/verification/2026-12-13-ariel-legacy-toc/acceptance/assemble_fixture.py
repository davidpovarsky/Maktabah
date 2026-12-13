import pathlib, hashlib, json

base = pathlib.Path(__file__).resolve().parent.parent
selectors = [
    "    nonisolated(unsafe) static let tocTreeCache:",
    "    func buildTOCTree(from flatTOCs:",
    "    private func attachTOCNodesToParents(",
    "    private func calculateTOCEndIDs(",
    "    static func invalidateTOC(",
]

def declaration(source, marker):
    assert source.count(marker) == 1, marker
    start = source.index(marker)
    opening = source.index("{", start)
    depth = 0
    for position in range(opening, len(source)):
        if source[position] == "{": depth += 1
        elif source[position] == "}": depth -= 1
        if depth == 0:
            end = position + 1
            # The cache is an immediately evaluated original closure.
            if marker == selectors[0]:
                assert source[end:end+2] == "()"
                end += 2
            return source[start:end]
    raise ValueError("Unterminated original declaration: " + marker)

records = []
for variant in ["baseline", "candidate"]:
    path = base / variant / "Source/Core/Database/BookConnection.swift"
    source = path.read_text()
    members = [declaration(source, marker) for marker in selectors]
    # A declared Foundation receiver contains only these exact original members.
    # No database/adapter/SDK behavior is replaced by a stub implementation.
    compiled = "import Foundation\n\nfinal class BookConnection: Sendable {\n"
    compiled += "\n\n".join(members[:3])
    compiled += "\n\n    #if os(iOS)\n" + members[3] + "\n    #endif\n\n"
    compiled += members[4] + "\n}\n"
    target = base / "acceptance/generated" / variant / "BookConnection.swift"
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(compiled)
    records.append({
        "variant": variant,
        "original_sha256": hashlib.sha256(source.encode()).hexdigest(),
        "compiled_sha256": hashlib.sha256(compiled.encode()).hexdigest(),
        "compiled_bytes": len(compiled.encode()),
        "declarations": [{"selector": marker, "sha256": hashlib.sha256(member.encode()).hexdigest(), "bytes": len(member.encode())} for marker, member in zip(selectors, members)],
    })
for index in [0, 3, 4]:
    assert records[0]["declarations"][index] == records[1]["declarations"][index]
(base / "acceptance/ASSEMBLY.json").write_text(json.dumps({
    "qualification": "Five byte-exact original declarations in a minimal Foundation BookConnection receiver; full original TOC, TOCNode, LibraryBackendModels and Arabic digit conversion are separate unmodified inputs. Original SQLite/archive loader and full app/SDK/UI are not compiled or claimed. iOS-only endID declaration is retained but inactive on the planned macOS component.",
    "variants": records,
}, indent=2) + "\n")
print(json.dumps({"assembled": records, "runtime": "NOT_RUN"}, indent=2))
