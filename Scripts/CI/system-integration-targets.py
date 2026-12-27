#!/usr/bin/env python3
"""Register explicit, reviewed native system targets without relaxing runtime or signing gates."""
import argparse, importlib.util, json, re, subprocess
from pathlib import Path
from xml.sax.saxutils import escape

def q(value):
    return json.dumps(str(value), ensure_ascii=False)

def put(p, section, identifier, name, lines):
    value = "\t\t" + identifier + " /* " + name + " */ = {\n"
    value += "\n".join("\t\t\t" + line for line in lines) + "\n\t\t};"
    pattern = r"(?ms)^\t\t" + re.escape(identifier) + r"(?: /\* [^\n]* \*/)? = \{(?:[^\n]*\};|.*?^\t\t\};)"
    match = re.search(pattern, p.text)
    if match:
        p.text = p.text[:match.start()] + value + p.text[match.end():]
    else:
        p.object(section, identifier, value)

def array(key, values):
    return [key + " = ("] + ["\t" + value + "," for value in values] + [");"]

def target_phase(p, name, role):
    # Only stable IDs are cached. Never retain PBX text or offsets: put/append
    # still read the current object after every preceding mutation.
    cache = p.__dict__.setdefault("_system_target_phases", {})
    if name not in cache:
        target_id, target = p.target(name)
        phases = {}
        for candidate in ("Sources", "Frameworks", "Resources"):
            match = re.search(r"([A-F0-9]{24}) /\* " + candidate + r" \*/", target)
            if match:
                phases[candidate] = match.group(1)
        cache[name] = (target_id, phases)
    target_id, phases = cache[name]
    if role not in phases:
        raise ValueError("Native target phase not found: " + name + "." + role)
    return target_id, phases[role]

def resolved_file_paths(p):
    """Map each PBXFileReference to its path from the project root, through its groups.

    The project holds references made by Xcode and other tools (group-relative paths)
    next to this generator's own (SOURCE_ROOT paths); membership is judged by the file,
    not by who created the reference."""
    objects = {}
    # Objects are written either over several lines or on one line by Xcode.
    multi = re.finditer(r"(?ms)^\t\t([A-F0-9]{24})(?: /\* [^\n]* \*/)? = \{\n(.*?)^\t\t\};", p.text)
    single = re.finditer(r"(?m)^\t\t([A-F0-9]{24})(?: /\* [^\n]* \*/)? = \{(isa = [^\n]*)\};$", p.text)
    for match in list(multi) + list(single):
        identifier, body = match.group(1), match.group(2)
        isa = re.search(r"\bisa = (\w+);", body)
        if not isa:
            continue
        def field(key):
            value = re.search(r"(?:^|[\s{])" + key + r' = ("(?:[^"\\]|\\.)*"|[^;]+);', body)
            if not value:
                return None
            return json.loads(value.group(1)) if value.group(1).startswith('"') else value.group(1)
        children = re.search(r"(?s)\bchildren = \((.*?)\);", body)
        objects[identifier] = (isa.group(1), field("path"), field("sourceTree"),
                               re.findall(r"([A-F0-9]{24})", children.group(1)) if children else [])
    parent = {}
    for identifier, (isa, _, _, children) in objects.items():
        if isa in ("PBXGroup", "PBXVariantGroup"):
            for child in children:
                parent[child] = identifier
    def full(identifier, depth=0):
        isa, path, tree, _ = objects[identifier]
        if depth > 64:
            raise ValueError("Group cycle at " + identifier)
        if tree == "SOURCE_ROOT":
            return path or ""
        if tree in ("<group>", None):
            base = full(parent[identifier], depth + 1) if identifier in parent else ""
            return (base + "/" + path).strip("/") if path else base
        return None  # BUILT_PRODUCTS_DIR, SDKROOT, <absolute>: not a source-tree file
    paths = {}
    for identifier, (isa, _, _, _) in objects.items():
        if isa == "PBXFileReference":
            resolved = full(identifier)
            if resolved is not None:
                paths[identifier] = Path(resolved).as_posix()
    return paths

def build_file_refs(p):
    """Map every PBXBuildFile to its fileRef, read in one pass over the project."""
    pairs = re.findall(r"(?m)^\t\t([A-F0-9]{24}) /\* [^\n]* \*/ = \{isa = PBXBuildFile; fileRef = ([A-F0-9]{24})", p.text)
    pairs += re.findall(r"(?ms)^\t\t([A-F0-9]{24})(?: /\* [^\n]* \*/)? = \{\n\t\t\tisa = PBXBuildFile;\n\t\t\tfileRef = ([A-F0-9]{24})", p.text)
    return dict(pairs)

def phase_file_refs(p, phase, builds=None):
    """fileRef of every build file listed in one build phase."""
    builds = build_file_refs(p) if builds is None else builds
    files = re.search(r"(?ms)^\t\t\tfiles = \((.*?)\);", p.block(phase).group())
    return [builds[b] for b in re.findall(r"([A-F0-9]{24})", files.group(1) if files else "") if b in builds]

def member(p, root, name, relative, role):
    target_id, phase = target_phase(p, name, role)
    path = Path(relative)
    if path.is_absolute() or ".." in path.parts:
        raise ValueError("Unsafe path: " + relative)
    if not (root / path).exists():
        check = subprocess.run(["git", "-C", str(root), "cat-file", "-e", "HEAD:" + relative],
                               stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        if check.returncode:
            raise ValueError("Missing original member: " + relative)
    types = {".swift":"sourcecode.swift", ".m":"sourcecode.c.objc", ".mm":"sourcecode.cpp.objcpp",
             ".xcstrings":"text.json.xcstrings", ".json":"text.json", ".ttf":"file", ".otf":"file", ".bundledata":"file",
             ".js":"sourcecode.javascript", ".xcassets":"folder.assetcatalog",
             ".plist":"text.plist.xml", ".xcprivacy":"text.xml"}
    if path.suffix.lower() not in types:
        raise ValueError("Unsupported member: " + relative)
    # A file the phase already builds, under any reference, is already a member:
    # adding this generator's own build file too would build it twice.
    # Parsed once per run; references created below are added to the map as they are made.
    if "_resolved_paths" not in p.__dict__:
        p._resolved_paths = resolved_file_paths(p)
    paths = p._resolved_paths
    same_file = sorted(i for i, resolved in paths.items() if resolved == path.as_posix())
    if "_build_refs" not in p.__dict__:
        p._build_refs = build_file_refs(p)
    if set(same_file) & set(phase_file_refs(p, phase, p._build_refs)):
        return
    ref = p.identifier("file:" + path.as_posix())
    build = p.identifier("build:" + target_id + ":" + path.as_posix())
    if same_file and ref not in same_file:
        # Reuse the project's existing reference instead of a second one for the same file.
        ref = same_file[0]
    else:
        put(p,"PBXFileReference",ref,path.name,["isa = PBXFileReference;",
            "lastKnownFileType = " + types[path.suffix.lower()] + ";",
            "path = " + q(path.as_posix()) + ";","sourceTree = SOURCE_ROOT;"])
        p.append(p.identifier("group"),"children",ref + " /* " + path.name + " */,")
        paths[ref] = path.as_posix()
    put(p,"PBXBuildFile",build,path.name + " in " + role,
        ["isa = PBXBuildFile;","fileRef = " + ref + " /* " + path.name + " */;"])
    p._build_refs[build] = ref
    p.append(phase,"files",build + " /* " + path.name + " in " + role + " */,")

def retire_resource(p, name, relative):
    """Retire one explicitly declared resource created by this generator."""
    path = Path(relative)
    if path.is_absolute() or ".." in path.parts or path.suffix != ".xcstrings":
        raise ValueError("Unsafe retired catalog: " + relative)
    target_id, phase = target_phase(p, name, "Resources")
    ref = p.identifier("file:" + path.as_posix())
    build = p.identifier("build:" + target_id + ":" + path.as_posix())
    declared = [bool(re.search(r"(?m)^\t\t" + ident + r" /\*", p.text))
                for ident in (ref, build)]
    if not any(declared):
        if re.search(r"\b(?:" + build + "|" + ref + r")\b", p.text):
            raise ValueError("Incomplete retired resource: " + relative)
        return
    if not all(declared):
        raise ValueError("Incomplete generated resource: " + relative)
    reference, built = p.block(ref).group(), p.block(build).group()
    if ("path = " + q(path.as_posix()) + ";" not in reference
            or "sourceTree = SOURCE_ROOT;" not in reference
            or not re.search(r"\bfileRef = " + ref + r"\b", built)):
        raise ValueError("Retired resource ownership changed: " + relative)

    def remove_entry(owner, identifier):
        block = p.block(owner)
        value, count = re.subn(r"(?m)^\t{4}" + identifier
            + r"(?: /\* [^\n]* \*/)?[,]\n", "", block.group())
        if count != 1:
            raise ValueError("Retired resource membership changed: " + relative)
        p.text = p.text[:block.start()] + value + p.text[block.end():]

    remove_entry(phase, build)
    remove_entry(p.identifier("group"), ref)
    for identifier in (build, ref):
        block = p.block(identifier)
        p.text = p.text[:block.start()] + p.text[block.end():]
    # Never remove an original reference or a resource shared by another owner.
    if re.search(r"\b(?:" + build + "|" + ref + r")\b", p.text):
        raise ValueError("Retired resource still has another owner: " + relative)

def package(p,name,product_name,package_id):
    target_id, phase = target_phase(p, name, "Frameworks")
    product = p.identifier("package-product:" + target_id + ":" + product_name)
    build = p.identifier("package-build:" + target_id + ":" + product_name)
    put(p,"XCSwiftPackageProductDependency",product,product_name,
        ["isa = XCSwiftPackageProductDependency;","package = " + package_id + ";",
         "productName = " + q(product_name) + ";"])
    put(p,"PBXBuildFile",build,product_name + " in Frameworks",
        ["isa = PBXBuildFile;","productRef = " + product + " /* " + product_name + " */;"])
    target = p.block(target_id)
    if not re.search(r"\bpackageProductDependencies = \(", target.group()):
        # Original synchronized native-test targets have no products until the
        # first explicitly admitted package. Preserve the rest of their graph.
        anchor = "\t\t\tproductName = "
        if target.group().count(anchor) != 1:
            raise ValueError("Package target has no unique product-name anchor: " + name)
        value = target.group().replace(anchor,
            "\t\t\tpackageProductDependencies = (\n\t\t\t);\n" + anchor, 1)
        p.text = p.text[:target.start()] + value + p.text[target.end():]
    p.append(target_id,"packageProductDependencies",product + " /* " + product_name + " */,")
    p.append(phase,"files",build + " /* " + product_name + " in Frameworks */,")

def host_remote_package(p, project_id, definition):
    """Register an original revision-pinned package in the iOS host/test only."""
    repository = definition["repositoryURL"]
    revision = definition["revision"]
    if (not re.fullmatch(r"https://github\.com/[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+\.git", repository)
            or not re.fullmatch(r"[0-9a-f]{40}", revision)):
        raise ValueError("Host package requires an exact original GitHub revision")
    identifier = p.identifier("remote-package:" + repository)
    existing = re.findall(r'(?ms)^\t\t([A-F0-9]{24}) /\* [^\n]* \*/ = \{\n'
        r'\t\t\tisa = XCRemoteSwiftPackageReference;\n'
        r'\t\t\trepositoryURL = "' + re.escape(repository) + r'";', p.text)
    if any(candidate != identifier for candidate in existing):
        raise ValueError("Original host package already has another project owner: " + repository)
    name = repository.rsplit("/", 1)[1].removesuffix(".git")
    put(p, "XCRemoteSwiftPackageReference", identifier, 'XCRemoteSwiftPackageReference "' + name + '"',
        ["isa = XCRemoteSwiftPackageReference;", "repositoryURL = " + q(repository) + ";",
         "requirement = {", "\tkind = revision;", "\trevision = " + revision + ";", "};"])
    p.append(project_id, "packageReferences", identifier + ' /* ' + name + ' */,')
    for product in definition["products"]:
        name = product["name"]
        if not re.fullmatch(r"[A-Za-z][A-Za-z0-9_]*", name):
            raise ValueError("Invalid original host package product: " + name)
        targets = product["targets"]
        if not targets or not set(targets) <= {"Maktabah-iOS", "Maktabah-iOSNativeTests"}:
            raise ValueError("Host package cannot enter an extension or another platform")
        for target in targets:
            package(p, target, name, identifier)

def create(p,root,d,app_id,project_id,products):
    name,kind = d["name"],d["kind"]
    interop = d.get("swiftObjCInteropMode", "objcxx")
    if interop not in ("objc", "objcxx"):
        raise ValueError("Unsupported Swift Objective-C interop mode for " + name)
    if kind not in ("app-extension","extensionkit-extension"):
        raise ValueError("Unsupported extension kind")
    ident,product,configs = [p.identifier(k + ":" + name) for k in ("target","product","config-list")]
    phases = {role:p.identifier("phase:" + name + ":" + role) for role in ("Sources","Frameworks","Resources")}
    for role,phase in phases.items():
        put(p,"PBX" + role + "BuildPhase",phase,role,
            ["isa = PBX" + role + "BuildPhase;","buildActionMask = 2147483647;"] +
            array("files",[]) + ["runOnlyForDeploymentPostprocessing = 0;"])
    copy = p.identifier("phase:" + name + ":original-sefaria-resources")
    put(p,"PBXShellScriptBuildPhase",copy,"Copy Original Sefaria Resources",
        ["isa = PBXShellScriptBuildPhase;","buildActionMask = 2147483647;"] +
        array("files",[]) + array("inputPaths",[]) + array("outputPaths",[]) +
        ['name = "Copy Original Sefaria Resources";',"runOnlyForDeploymentPostprocessing = 0;",
         "shellPath = /bin/bash;","shellScript = " + q('bash "$' + '{SRCROOT}/Scripts/copy-sefaria-bundle-resources.sh"\n') + ";"])
    put(p,"PBXFileReference",product,name + ".appex",
        ["isa = PBXFileReference;","explicitFileType = wrapper." + kind + ";","includeInIndex = 0;",
         "path = " + q(name + ".appex") + ";","sourceTree = BUILT_PRODUCTS_DIR;"])
    config_ids = []
    for config in ("Debug","Release"):
        cfg = p.identifier("config:" + name + ":" + config)
        config_ids.append(cfg + " /* " + config + " */")
        settings = {
          "APPLICATION_EXTENSION_API_ONLY":"YES","CLANG_CXX_LANGUAGE_STANDARD":"gnu++20",
          "CLANG_CXX_LIBRARY":"libc++","CLANG_ENABLE_OBJC_ARC":"YES",
          "CODE_SIGN_ENTITLEMENTS":d["entitlements"],
          "CODE_SIGN_STYLE":"$(CHAVRUSATEXT_CODE_SIGN_STYLE)" if config=="Release" else "Automatic",
          "CODE_SIGN_IDENTITY":"$(CHAVRUSATEXT_CODE_SIGN_IDENTITY)" if config=="Release" else "Apple Development",
          "CHAVRUSATEXT_CODE_SIGN_STYLE":"Automatic","CHAVRUSATEXT_CODE_SIGN_IDENTITY":"Apple Development",
          "DEVELOPMENT_TEAM":"NA6HPWARQ2","DEAD_CODE_STRIPPING":"YES","ENABLE_USER_SCRIPT_SANDBOXING":"NO",
          "GENERATE_INFOPLIST_FILE":"YES","INFOPLIST_FILE":d["info"],"IPHONEOS_DEPLOYMENT_TARGET":"27.0",
          "LD_RUNPATH_SEARCH_PATHS":"$(inherited) @executable_path/Frameworks @executable_path/../../Frameworks",
          "MARKETING_VERSION":"1.0.0","OTZARIA_DEFAULT_DATA_PROFILE":"production",
          "OTHER_CFLAGS":"$(inherited) -DRCT_NEW_ARCH_ENABLED=1 -DMAKTABAH_EXTENSION=1",
          "OTHER_LDFLAGS":"$(inherited) -ObjC -lc++ -lsqlite3 -lz",
          "PRODUCT_BUNDLE_IDENTIFIER":d["bundleIdentifier"],"PRODUCT_NAME":"$(TARGET_NAME)",
          "PROVISIONING_PROFILE_SPECIFIER":"$(MAKTABAH_" + d["profileKey"] + "_PROFILE_SPECIFIER)",
          "SDKROOT":"iphoneos","SKIP_INSTALL":"YES","SUPPORTED_PLATFORMS":"iphoneos iphonesimulator",
          "SUPPORTS_MACCATALYST":"NO","SWIFT_ACTIVE_COMPILATION_CONDITIONS":"$(inherited) MAKTABAH_EXTENSION",
          "SWIFT_EMIT_LOC_STRINGS":"YES","SWIFT_OBJC_INTEROP_MODE":interop,
          "SWIFT_VERSION":"6.0","TARGETED_DEVICE_FAMILY":"1,2"}
        put(p,"XCBuildConfiguration",cfg,config,["isa = XCBuildConfiguration;","buildSettings = {"] +
            ["\t" + key + " = " + q(value) + ";" for key,value in sorted(settings.items())] +
            ["};","name = " + config + ";"])
    put(p,"XCConfigurationList",configs,"Build configuration list for " + name,
        ["isa = XCConfigurationList;"] + array("buildConfigurations",config_ids) +
        ["defaultConfigurationIsVisible = 0;","defaultConfigurationName = Release;"])
    put(p,"PBXNativeTarget",ident,name,
        ["isa = PBXNativeTarget;","buildConfigurationList = " + configs + ";"] +
        array("buildPhases",[phase + " /* " + role + " */" for role,phase in phases.items()] +
              [copy + " /* Copy Original Sefaria Resources */"]) +
        array("buildRules",[]) + array("dependencies",[]) + ["name = " + q(name) + ";"] +
        array("packageProductDependencies",[]) + ["productName = " + q(name) + ";",
        "productReference = " + product + ";","productType = " + q("com.apple.product-type." + kind) + ";"])
    # create() is the only operation that replaces a target/phase graph.
    p.__dict__.setdefault("_system_target_phases", {})[name] = (ident, phases)
    p.append(project_id,"targets",ident + " /* " + name + " */,")
    p.append(products,"children",product + " /* " + name + ".appex */,")
    proxy,dependency = [p.identifier(k + ":" + name) for k in ("proxy","dependency")]
    put(p,"PBXContainerItemProxy",proxy,"PBXContainerItemProxy",
        ["isa = PBXContainerItemProxy;","containerPortal = " + project_id + ";","proxyType = 1;",
         "remoteGlobalIDString = " + ident + ";","remoteInfo = " + q(name) + ";"])
    put(p,"PBXTargetDependency",dependency,name,
        ["isa = PBXTargetDependency;","target = " + ident + ";","targetProxy = " + proxy + ";"])
    p.append(app_id,"dependencies",dependency + " /* " + name + " */,")
    embed_name = "Embed ExtensionKit Extensions" if kind=="extensionkit-extension" else "Embed System App Extensions"
    embed = p.identifier("embed:" + kind)
    if not re.search(r"(?m)^\t\t" + embed + r"\b",p.text):
        put(p,"PBXCopyFilesBuildPhase",embed,embed_name,
            ["isa = PBXCopyFilesBuildPhase;","buildActionMask = 2147483647;",
             'dstPath = "$(EXTENSIONS_FOLDER_PATH)";' if kind=="extensionkit-extension" else 'dstPath = "";',
             "dstSubfolderSpec = " + ("16" if kind=="extensionkit-extension" else "13") + ";"] +
            array("files",[]) + ["name = " + q(embed_name) + ";","runOnlyForDeploymentPostprocessing = 0;"])
    build = p.identifier("embed-build:" + name)
    put(p,"PBXBuildFile",build,name + ".appex in " + embed_name,
        ["isa = PBXBuildFile;","fileRef = " + product + ";",
         "settings = {ATTRIBUTES = (RemoveHeadersOnCopy, ); };"])
    p.append(embed,"files",build + " /* " + name + ".appex */,")
    p.append(app_id,"buildPhases",embed + " /* " + embed_name + " */,")
    return ident


def targets_compiling(p, filename):
    refs = re.findall(r"(?m)^\t\t([A-F0-9]{24}) /\* " + re.escape(filename) + r" \*/ = \{", p.text)
    builds = []
    for ref in refs:
        builds += re.findall(r"(?m)^\t\t([A-F0-9]{24}) /\*[^\n]*\*/ = \{[^\n]*fileRef = " + ref + r"\b", p.text)
        builds += re.findall(r"(?ms)^\t\t([A-F0-9]{24}) /\* " + re.escape(filename) +
                             r" in Sources \*/ = \{\n\t\t\tisa = PBXBuildFile;\n\t\t\tfileRef = " + ref + r"\b", p.text)
    section = p.text.split("/* Begin PBXNativeTarget section */",1)[1].split("/* End PBXNativeTarget section */",1)[0]
    result = []
    for ident in re.findall(r"(?m)^\t\t([A-F0-9]{24}) /\*", section):
        target = p.block(ident).group()
        phase = re.search(r"([A-F0-9]{24}) /\* Sources \*/",target)
        if not phase:
            continue
        source_phase = p.block(phase.group(1)).group()
        if any(re.search(r"\b" + build + r"\b",source_phase) for build in builds):
            name = re.search(r'\bname = ("[^"]*"|[^;]+);',target).group(1).strip('"')
            result.append(name)
    if not result:
        raise ValueError("Original source membership not found: " + filename)
    return result


def main():
    ap=argparse.ArgumentParser()
    ap.add_argument("--root",type=Path,default=Path("."))
    ap.add_argument("--manifest",type=Path,default=Path("Source/ChavrusaText/SystemIntegration/Targets/targets.json"))
    args=ap.parse_args(); root=args.root.resolve()
    manifest=json.loads((root/args.manifest).read_text(encoding="utf-8"))
    if manifest.get("schemaVersion") != 1: raise ValueError("Unsupported target manifest schema")
    spec=importlib.util.spec_from_file_location("system_project",root/"Scripts/CI/system-integration-project.py")
    module=importlib.util.module_from_spec(spec);spec.loader.exec_module(module)
    p=module.Project(root/"Maktabah.xcodeproj/project.pbxproj")
    app_id,_=p.target("Maktabah-iOS")
    project_id=re.search(r"\brootObject = ([A-F0-9]{24})",p.text).group(1)
    products=re.search(r"\bproductRefGroup = ([A-F0-9]{24})",p.text).group(1)
    background=p.identifier("package:Background")
    put(p,"XCLocalSwiftPackageReference",background,"MaayanotBackgroundCore",
        ["isa = XCLocalSwiftPackageReference;","relativePath = Source/ChavrusaText/SystemIntegration/Background;"])
    p.append(project_id,"packageReferences",background + " /* MaayanotBackgroundCore */,")
    packages={"MaayanotBackgroundCore":background,"OtzariaActionCore":"44E970B960139E9AA64F4E71",
              "TorahInspectorCore":"A10000000000000000000001","ZIPFoundation":"CEF000000000000000000001",
              "libzstd":"F30576E12FA46222005732C6",
              "HanlinChatCore":"7ACD0375437AEDE1033DEFB5",
              "HanlinScriptExtensions":"7ACD0375437AEDE1033DEFB5",
              "HanlinScriptUI":"7ACD0375437AEDE1033DEFB5",
              "HanlinHostContracts":"7ACD0375437AEDE1033DEFB5",
              "HanlinChatUI":"7ACD0375437AEDE1033DEFB5",
              "HanlinPlatformContracts":"7ACD0375437AEDE1033DEFB5",
              "HanlinPresentationKit":"7ACD0375437AEDE1033DEFB5"}
    package(p,"Maktabah-iOS","MaayanotBackgroundCore",background)
    for definition in manifest.get("hostRemotePackages", []):
        host_remote_package(p, project_id, definition)
    for name in manifest.get("appPackages", []): package(p,"Maktabah-iOS",name,packages[name])
    for relative in manifest["appSources"]: member(p,root,"Maktabah-iOS",relative,"Sources")
    retired_resources = manifest.get("retiredAppResources", [])
    if set(retired_resources) & set(manifest["appResources"]):
        raise ValueError("An app resource cannot be both active and retired")
    for relative in retired_resources: retire_resource(p,"Maktabah-iOS",relative)
    for relative in manifest["appResources"]: member(p,root,"Maktabah-iOS",relative,"Resources")
    for target_name, relatives in manifest.get("existingTargetSources", {}).items():
        for relative in relatives: member(p,root,target_name,relative,"Sources")
    original=(root/manifest["engineSources"]).read_text(encoding="utf-8").splitlines()
    for inherited in manifest.get("inheritMembership",[]):
        for target_name in targets_compiling(p,inherited["anchorFilename"]):
            if target_name in {definition["name"] for definition in manifest["targets"]}: continue
            for relative in inherited.get("sources",[]): member(p,root,target_name,relative,"Sources")
            for relative in inherited.get("resources",[]): member(p,root,target_name,relative,"Resources")
            for product in inherited.get("packages",[]): package(p,target_name,product,packages[product])
    for d in manifest["targets"]:
        ident=create(p,root,d,app_id,project_id,products)
        for name in d["packages"]: package(p,d["name"],name,packages[name])
        for relative in sorted(set(original+d["sources"])):
            if relative.strip() and not relative.startswith("#"): member(p,root,d["name"],relative,"Sources")
        for relative in sorted(set(d["resources"])): member(p,root,d["name"],relative,"Resources")
        build=p.identifier("engine-build:" + d["name"])
        put(p,"PBXBuildFile",build,"OtzariaSearchEngine.xcframework in Frameworks",
            ["isa = PBXBuildFile;","fileRef = A66D97DEDCA91106E55F05E3 /* OtzariaSearchEngine.xcframework */;"])
        p.append(p.identifier("phase:" + d["name"] + ":Frameworks"),"files",
                 build + " /* OtzariaSearchEngine.xcframework in Frameworks */,")
        scheme=root/"Maktabah.xcodeproj/xcshareddata/xcschemes"/(d["name"]+".xcscheme")
        scheme.parent.mkdir(parents=True,exist_ok=True)
        scheme.write_text('<?xml version="1.0" encoding="UTF-8"?>\n<Scheme LastUpgradeVersion="2700" version="1.7">\n'
          '  <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES">\n'
          '    <BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" '
          'buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">\n'
          '      <BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="'+ident+
          '" BuildableName="'+escape(d["name"])+'.appex" BlueprintName="'+escape(d["name"])+
          '" ReferencedContainer="container:Maktabah.xcodeproj"/>\n'
          '    </BuildActionEntry></BuildActionEntries>\n  </BuildAction>\n'
          '  <AnalyzeAction buildConfiguration="Debug"/>\n'
          '  <ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>\n</Scheme>\n',
          encoding="utf-8",newline="\n")
    p.save()
    print(json.dumps({"targets":[d["name"] for d in manifest["targets"]],
                      "engineSourceCount":len(original),"nativeBuild":"NOT_RUN_BY_PROJECT_GENERATOR"}))

if __name__=="__main__": main()
