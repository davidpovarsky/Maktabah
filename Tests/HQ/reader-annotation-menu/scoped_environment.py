#!/usr/bin/env python3
"""Exact original connection admission inside an explicit owned namespace.

The platform group lookup is excluded, because unentitled macOS command-line
tools can resolve that live group and the original lease opens its lock there.
No signed AppGroup or platform container capability is claimed by this fixture.
"""
from pathlib import Path
import hashlib
import json

def declaration(text, start):
    if text.count(start) != 1:
        raise RuntimeError("Original declaration must be unambiguous")
    at = text.index(start)
    opening = text.index("{", at)
    depth = 0
    for index in range(opening, len(text)):
        if text[index] == "{":
            depth += 1
        elif text[index] == "}":
            depth -= 1
            if depth == 0:
                return text[at:index + 1]
    raise RuntimeError("Original declaration is incomplete")

def make_environment(source, output, manifest):
    raw = Path(source).read_bytes()
    text = raw.decode()
    policy = declaration(text, "    static var isExtension: Bool")
    connection = declaration(text, "    static func connectionLifetime(for databaseURL: URL)")
    generated = """import Foundation

// Explicit standalone fixture namespace only. The two original admission
// declarations below remain byte-exact; complete Storage and FileLease files
// are compiled unchanged. Never resolve or touch the live application group.
enum MaayanotUserDataEnvironment {
    static let storage: MaayanotUserDataStorage? = {
        precondition(CommandLine.arguments.count == 2, "owned fixture root required")
        let fixture = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true).standardizedFileURL
        precondition(fixture.path.hasPrefix("/Users/m1/builds/otz-reader-menu-source-maya-v5-7f1757a3-attempt06/original44/"),
                     "fixture must stay in its owned evidence namespace")
        precondition(fixture.lastPathComponent == "owned-fixtures",
                     "exact fixture leaf required")
        precondition(fixture.resolvingSymlinksInPath() == fixture,
                     "fixture namespace must not redirect")
        return MaayanotUserDataStorage(root: fixture.appendingPathComponent("SharedUserData", isDirectory: true))
    }()

""" + policy + "\n\n" + connection + "\n}\n"
    Path(output).write_text(generated)
    binding = {
        "scope": "OWNED_GROUP_LOCATION_BOUNDARY_WITH_EXACT_ORIGINAL_CONNECTION_ADMISSION",
        "source_sha256": hashlib.sha256(raw).hexdigest(),
        "generated_sha256": hashlib.sha256(generated.encode()).hexdigest(),
        "exact_declarations": [policy, connection],
        "platform_group_lookup_executed": False,
        "signed_app_group_acceptance_claimed": False,
        "storage_and_file_lease": "unchanged complete original source files",
    }
    Path(manifest).write_text(json.dumps(binding, indent=2, sort_keys=True) + "\n")
    return binding
