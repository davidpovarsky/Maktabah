"""Project the original SDK and its prepared native artifacts into one SwiftPM root."""
import hashlib
import os
from pathlib import Path
import runpy
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]
BASE = '803f167b0b8070348a4f0e7b1b8f20c91a3c7fc8'
BRIDGE = 'c1e953e679d2ddfccf1612c713bb90f27c55651a'
ORIGIN = 'https://github.com/davidpovarsky/hanlin-ai.git'
SOURCES = Path('Packages/HanlinExternalBridge/Sources/HanlinExternalBridge')
BLOBS = {
    'HanlinBridgeHTTPTransport.swift': 'a7643eba631b224f55988e20662e2ceca8885e1e',
    'HanlinBridgeWire.swift': '8a22a0069ca7d7afc7efd8cb7d688dbe747686cd',
    'HanlinExternalBridgeClient.swift': '480a80d3db078751f1f3d2ca362f74960c851237',
    'HanlinExternalHostBridge.swift': 'bcc3fba837249ca4152a68d4529c91a90e0f937c',
}


def git(repo, *args, data=None):
    return subprocess.check_output(['git', *args], cwd=repo, input=data,
                                   env={**os.environ, 'GIT_TERMINAL_PROMPT': '0'})


def overlay(sdk):
    changes = git(sdk, 'diff', '--no-renames', '--name-only', BASE, BRIDGE, '--', SOURCES)
    if set(changes.decode().splitlines()) != {str(SOURCES / name) for name in BLOBS}:
        raise RuntimeError('Review the Hanlin bridge delta before changing the SDK pin')
    result = {}
    for name, digest in BLOBS.items():
        source = git(sdk, 'show', f'{BRIDGE}:{SOURCES}/{name}')
        if git(sdk, 'hash-object', '--stdin', data=source).decode().strip() != digest:
            raise RuntimeError('Unexpected Hanlin bridge source ' + name)
        result[name] = source
    return result


def project(sdk, output, replacements):
    # Follow the package's original paths to prepared, ignored XCFrameworks too.
    folder = output
    source = sdk
    for part in (*SOURCES.parts, None):
        folder.mkdir()
        for entry in source.iterdir():
            if entry.name in {'.git', '.build', '.swiftpm', part}:
                continue
            path = folder / entry.name
            if part is None and entry.name in replacements:
                path.write_bytes(replacements[entry.name])
            else:
                path.symlink_to(entry, target_is_directory=entry.is_dir())
        if part is not None:
            folder, source = folder / part, source / part
    for name, content in replacements.items():
        if (folder / name).is_symlink() or (folder / name).read_bytes() != content:
            raise RuntimeError('Missing Hanlin bridge replacement ' + name)


RECEIPT = '.hanlin-sdk/native-artifacts-installed.json'
WIDGET = ('Packages/HanlinExpoRuntime/Sources/ExpoWidgets/Resources/'
          'ExpoWidgets.bundle/original-runtime-receipt.json')
# The complete published fifteen frameworks and five support groups at BASE.
# Pin both the installer record and the Widget file in the verified support ZIP.
GENERATED = {
    RECEIPT: '0a7e160b80fdc72e93d066b0b67570b26fc848c1971ca743053ae9669fd41a5b',
    WIDGET: '7d5519c036d4bf4e354cb7419f7f15fcece3610bd10acd1fa414201aa99c8b60',
}


def verify_preparation(sdk):
    changes = set(git(sdk, 'status', '--porcelain=v1', '-z', '--untracked-files=all').split(b'\0')) - {b''}
    if not changes and not (sdk / RECEIPT).exists():
        return
    # The native installer itself updates a tracked Widget receipt. No other
    # staged, unstaged or untracked edits are part of the SDK preparation.
    if not changes.issubset({(' M ' + WIDGET).encode(), ('?? ' + RECEIPT).encode()}):
        raise RuntimeError('Unreviewed Hanlin SDK changes')
    for name, expected in GENERATED.items():
        path = sdk / name
        if (path.resolve() != path or not path.is_file() or path.stat().st_mode & 0o111
                or hashlib.sha256(path.read_bytes()).hexdigest() != expected):
            raise RuntimeError('Invalid Hanlin installer output: ' + name)
    helper = 'Scripts/SDK/native_artifacts.py'
    if (sdk / helper).resolve() != sdk / helper or (sdk / helper).read_bytes() != git(sdk, 'show', 'HEAD:' + helper):
        raise RuntimeError('Changed Hanlin native validator')
    native = runpy.run_path(str(sdk / helper))
    managed = native['managed_source_outputs'](sdk)
    if managed.get(WIDGET) != GENERATED[WIDGET]:
        raise RuntimeError('Missing verified Hanlin Widget ownership')
    catalog = native['load_catalog'](sdk / 'docs/native-artifacts.json')
    native['verify_installed_source'](catalog, sdk, None, True)


def prepare():
    sdk = ROOT / 'Vendor/HanlinSDK'
    if (not (sdk / '.git').exists() or sdk.is_symlink()
            or git(ROOT, 'rev-parse', 'HEAD:Vendor/HanlinSDK').decode().strip() != BASE
            or git(ROOT, 'rev-parse', ':Vendor/HanlinSDK').decode().strip() != BASE
            or git(sdk, 'rev-parse', 'HEAD').decode().strip() != BASE):
        raise RuntimeError('Initialize the pinned Vendor/HanlinSDK first')
    verify_preparation(sdk)
    if subprocess.run(['git', 'cat-file', '-e', BRIDGE + '^{commit}'], cwd=sdk,
                      stderr=subprocess.DEVNULL).returncode:
        # A partial clone keeps its origin filter and lazily materializes the four blobs.
        # A normal clone must also work without a configured promisor remote.
        git(sdk, 'fetch', '--no-tags', '--no-write-fetch-head', '--depth=1', ORIGIN, BRIDGE)
    replacements = overlay(sdk)
    parent = ROOT / 'DerivedData/MaayanotBridge'
    parent.mkdir(parents=True, exist_ok=True)
    if parent.resolve() != parent:
        raise RuntimeError('Aliased MaayanotBridge directory')
    destination = parent / 'HanlinSDK'
    with tempfile.TemporaryDirectory(dir=parent) as scratch:
        generated = Path(scratch) / 'HanlinSDK'
        project(sdk, generated, replacements)
        if destination.exists():
            if destination.is_symlink() or not (destination / 'Package.swift').is_symlink():
                raise RuntimeError('Preserve unexpected MaayanotBridge contents')
            destination.rename(Path(scratch) / 'previous')
        generated.rename(destination)


if __name__ == '__main__':
    prepare()
