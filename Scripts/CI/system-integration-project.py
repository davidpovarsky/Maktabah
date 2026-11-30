#!/usr/bin/env python3
"""Add owned system-integration source/resource membership without rewriting the PBX project.

Run on the source owner. Deterministic IDs keep repeated staging idempotent.
Apple plutil/xcodebuild still validate the resulting project on the native host.
"""
import argparse
import hashlib
from pathlib import Path
import re

class Project:
    def __init__(self, path):
        self.path = path
        self.text = path.read_text(encoding="utf-8")

    @staticmethod
    def identifier(value):
        return hashlib.sha256(("maktabah.system." + value).encode()).hexdigest()[:24].upper()

    def block(self, identifier):
        pattern = rf"(?ms)^\t\t{re.escape(identifier)}(?: /\* [^\n]* \*/)? = \{{\n.*?^\t\t\}};"
        match = re.search(pattern, self.text)
        if not match:
            raise ValueError("PBX object not found: " + identifier)
        return match

    def append(self, identifier, key, entry):
        block = self.block(identifier)
        value = block.group()
        array = re.search(rf"(?ms)(^\t\t\t{re.escape(key)} = \(\n)(.*?)(^\t\t\t\);)", value)
        if not array:
            raise ValueError(f"PBX array {identifier}.{key} not found")
        entry_id = entry.split()[0]
        if re.search(r"\b" + re.escape(entry_id) + r"\b", array[2]):
            return
        index = array.start(3)
        value = value[:index] + "\t\t\t\t" + entry + "\n" + value[index:]
        self.text = self.text[:block.start()] + value + self.text[block.end():]

    def object(self, section, identifier, text):
        if re.search(r"(?m)^\t\t" + re.escape(identifier) + r" /\*", self.text):
            return
        marker = f"/* End {section} section */"
        if self.text.count(marker) != 1:
            raise ValueError("PBX section missing or ambiguous: " + section)
        self.text = self.text.replace(marker, text + "\n" + marker)

    def target(self, name):
        section = self.text.split("/* Begin PBXNativeTarget section */", 1)[1].split("/* End PBXNativeTarget section */", 1)[0]
        for identifier in re.findall(r"(?m)^\t\t([A-F0-9]{24}) /\*", section):
            value = self.block(identifier).group()
            if re.search(r'\bname = "?' + re.escape(name) + r'"?;', value):
                return identifier, value
        raise ValueError("Native target not found: " + name)

    def add_files(self, root, target_name, relative_paths):
        target_id, target = self.target(target_name)
        sources = re.search(r"([A-F0-9]{24}) /\* Sources \*/", target).group(1)
        resources = re.search(r"([A-F0-9]{24}) /\* Resources \*/", target).group(1)
        main_group = re.search(r"\bmainGroup = ([A-F0-9]{24})", self.text).group(1)
        group_id = self.identifier("group")
        self.object("PBXGroup", group_id, f"""\t\t{group_id} /* SystemIntegration */ = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
\t\t\t);
\t\t\tname = SystemIntegration;
\t\t\tsourceTree = "<group>";
\t\t}};""")
        self.append(main_group, "children", f"{group_id} /* SystemIntegration */,")
        for relative in sorted(set(relative_paths)):
            path = Path(relative)
            if path.is_absolute() or ".." in path.parts or not (root / path).is_file():
                raise ValueError("Missing or unsafe source: " + relative)
            suffix = path.suffix.lower()
            file_type = {".swift": "sourcecode.swift", ".xcstrings": "text.json.xcstrings"}.get(suffix)
            if not file_type:
                raise ValueError("Unsupported source/resource type: " + relative)
            normalized = path.as_posix()
            ref_id = self.identifier("file:" + normalized)
            build_id = self.identifier("build:" + target_id + ":" + normalized)
            role = "Sources" if suffix == ".swift" else "Resources"
            self.object("PBXFileReference", ref_id,
                f'\t\t{ref_id} /* {path.name} */ = {{isa = PBXFileReference; lastKnownFileType = {file_type}; path = "{normalized}"; sourceTree = SOURCE_ROOT; }};')
            self.object("PBXBuildFile", build_id,
                f"\t\t{build_id} /* {path.name} in {role} */ = {{isa = PBXBuildFile; fileRef = {ref_id} /* {path.name} */; }};")
            self.append(group_id, "children", f"{ref_id} /* {path.name} */,")
            self.append(sources if role == "Sources" else resources, "files",
                f"{build_id} /* {path.name} in {role} */,")

    def save(self):
        self.path.write_text(self.text, encoding="utf-8", newline="\n")

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--root", type=Path, default=Path("."))
    parser.add_argument("--target", required=True)
    parser.add_argument("paths", nargs="+")
    args = parser.parse_args()
    root = args.root.resolve()
    project = Project(root / "Maktabah.xcodeproj/project.pbxproj")
    project.add_files(root, args.target, args.paths)
    project.save()
    print(f"Registered {len(set(args.paths))} owned files in {args.target}")

if __name__ == "__main__":
    main()
