#!/usr/bin/env python3
"""Actual portable catalog/identity source; no native UI or provider doubles."""
import hashlib
import json
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[5]
sources = [root / path for path in (
    "Source/LibraryBackend/LibraryBackendModels.swift",
    "Source/LibraryBackend/LibraryCatalogCategoryIdentity.swift",
    "Source/ChavrusaText/SystemIntegration/Spotlight/SpotlightLibraryIdentity.swift",
    "Source/ChavrusaText/SystemIntegration/Spotlight/Routing/SpotlightCatalogDestination.swift",
    "Source/ChavrusaText/SystemIntegration/Spotlight/Routing/SpotlightNativeObservationWaiter.swift",
    "Tests/HQ/system-integration/spotlight/routing/SpotlightRoutingIdentityAcceptance.swift",
)]
hashes = {str(path.relative_to(root)): hashlib.sha256(path.read_bytes()).hexdigest() for path in sources}
with tempfile.TemporaryDirectory(prefix="maktabah-spotlight-routing-") as directory:
    output = Path(directory) / "routing-identity"
    subprocess.run(["xcrun", "swiftc", "-swift-version", "6", "-parse-as-library",
                    *map(str, sources), "-o", str(output)], check=True, timeout=60)
    subprocess.run([str(output)], check=True, timeout=60)
assert all(hashlib.sha256((root / path).read_bytes()).hexdigest() == value for path, value in hashes.items())
print(json.dumps({"status": "PASS_COMPONENT_ONLY", "sourceSHA256": hashes,
                  "limits": "No original native owner/provider, hosted activity or UI acceptance"}, indent=2))
