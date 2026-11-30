#!/usr/bin/env python3
"""Focused macOS acceptance of real catalog/index source, without app mocks."""
import argparse
import json
from pathlib import Path
import platform
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--swiftc', default='swiftc')
args = parser.parse_args()
if platform.system() != 'Darwin':
    parser.error('Run on the authorized Mac: these sources use the real CryptoKit and SQLite3 modules.')
root = Path(__file__).resolve().parents[4]
module = root / 'Source/ChavrusaText/SystemIntegration/Spotlight'
sources = [root / 'Source/LibraryBackend/LibraryBackendModels.swift',
           root / 'Source/LibraryBackend/LibraryPresentationPolicy+Display.swift',
           *[module / name for name in ('SpotlightLibraryIdentity.swift', 'SpotlightCatalogProjection.swift',
                                       'SpotlightProjectionStore.swift', 'SpotlightCatalogIndexer.swift')],
           Path(__file__).with_name('SpotlightProjectionAcceptance.swift')]
with tempfile.TemporaryDirectory(prefix='maktabah-spotlight-checks-') as temporary:
    output = Path(temporary) / 'spotlight-checks'
    subprocess.run([args.swiftc, '-swift-version', '6', '-parse-as-library',
                    *map(str, sources), '-o', str(output)], check=True, cwd=root)
    subprocess.run([str(output)], check=True, cwd=root)
