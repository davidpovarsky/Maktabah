#!/usr/bin/env bash
#
# Scripts/copy-sefaria-bundle-resources.sh
# Copies original Sefaria-Mobile JSON sources and pre-built Metro JS bundle
# into the target iOS application bundle.
#
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

DEST_DIR="${1:-${TARGET_BUILD_DIR:-}/${UNLOCALIZED_RESOURCES_FOLDER_PATH:-}}"

if [[ -z "$DEST_DIR" || "$DEST_DIR" == / ]]; then
  echo "Usage: $0 <path-to-built-app-or-resources-dir>"
  echo "Or run within an Xcode Run Script build phase."
  exit 1
fi

# Archive settings also reach the extension targets sharing this phase.
catalog_profile="${OTZARIA_CATALOG14_PROFILE:-}"
catalog_policy="${OTZARIA_CATALOG14_PUBLIC_POLICY:-}"
if [[ -n "$catalog_profile" || -n "$catalog_policy" ]]; then
  if [[ "$catalog_profile" != internal-only || "$catalog_policy" != /* ||
        "$#" != 0 || "${ACTION:-}" != install || "${CONFIGURATION:-}" != Release ||
        "${PLATFORM_NAME:-}" != iphoneos || "${OTZARIA_DEFAULT_DATA_PROFILE:-}" != production ||
        "${CODE_SIGNING_ALLOWED:-}" != YES || "${MAKTABAH_VECTOR_ENABLED:-}" != YES ||
        -z "${TARGET_BUILD_DIR:-}" || -z "${UNLOCALIZED_RESOURCES_FOLDER_PATH:-}" ||
        -L "$DEST_DIR" || -e "$DEST_DIR/_CodeSignature" || -L "$DEST_DIR/_CodeSignature" ]]; then
    echo "ERROR: Invalid internal Catalog14 Archive settings or destination." >&2
    exit 1
  fi
fi

echo "==> Preparing Sefaria bundle resources in: ${DEST_DIR}"

SOURCES_SRC="${REPO_ROOT}/Vendor/SefariaMobile/Upstream/ios/sources"
SOURCES_DEST="${DEST_DIR}/sources"

if [ -d "${SOURCES_SRC}" ]; then
  echo "==> Copying Sefaria JSON sources to ${SOURCES_DEST}..."
  mkdir -p "${SOURCES_DEST}"
  cp "${SOURCES_SRC}/"*.json "${SOURCES_DEST}/"
  echo "==> Copied $(ls -1 "${SOURCES_DEST}"/*.json | wc -l | tr -d ' ') JSON sources."
else
  echo "ERROR: Sefaria upstream sources not found at: ${SOURCES_SRC}"
  echo "Ensure 'git submodule update --init --recursive' has been run."
  exit 1
fi

# Sefaria main.jsbundle copy and verification
JSBUNDLE_SRC="${REPO_ROOT}/build/jsbundle/main.jsbundle"
REQUIRE_BUNDLE="${FAIL_ON_MISSING_BUNDLE:-1}"

if [ -f "${JSBUNDLE_SRC}" ] && [ -s "${JSBUNDLE_SRC}" ]; then
  BUNDLE_SIZE=$(wc -c < "${JSBUNDLE_SRC}" | tr -d ' ')
  if [ "${BUNDLE_SIZE}" -lt 1000 ]; then
    echo "ERROR: main.jsbundle at ${JSBUNDLE_SRC} is suspiciously small (${BUNDLE_SIZE} bytes)."
    exit 1
  fi
  echo "==> Copying pre-built main.jsbundle (${BUNDLE_SIZE} bytes) to ${DEST_DIR}/..."
  cp "${JSBUNDLE_SRC}" "${DEST_DIR}/main.jsbundle"
  if [ -d "${REPO_ROOT}/build/jsbundle/assets" ]; then
    echo "==> Copying Metro assets to ${DEST_DIR}/..."
    cp -R "${REPO_ROOT}/build/jsbundle/assets" "${DEST_DIR}/"
  fi
else
  if [ "${REQUIRE_BUNDLE}" = "1" ] || [ "${CONFIGURATION:-Debug}" = "Release" ]; then
    echo "ERROR: main.jsbundle is required for Sefaria-Embedded but missing or empty at: ${JSBUNDLE_SRC}"
    echo "      Run 'npx react-native bundle' from Vendor/SefariaMobile/Upstream to build the production bundle."
    exit 1
  else
    echo "NOTE: main.jsbundle not found at ${JSBUNDLE_SRC}."
    echo "      Running in dev mode without bundled JS."
  fi
fi

# Never carry a policy across Archive profiles or copy it into an extension.
if [[ -n "$catalog_profile" || ( "${CONFIGURATION:-}" == Release && "${PLATFORM_NAME:-}" == iphoneos ) ]]; then
  python3 - "$DEST_DIR" "$catalog_profile" "$catalog_policy" <<'PYTHON'
import hashlib
import os
from pathlib import Path
import sys

app = Path(sys.argv[1])
name = "PrivateEditionAdmissions.json"
env = os.environ


def require(ok, message):
    if not ok:
        raise SystemExit("ERROR: Catalog14 " + message)


def policies():
    return [item for item in app.rglob("*") if item.name.casefold() == name.casefold()]


require(not policies(), "stale or duplicate policy")
if not sys.argv[2]:
    sys.exit(0)
if env.get("TARGET_NAME") != "Maktabah-iOS" and env.get("PRODUCT_TYPE") in (
        "com.apple.product-type.app-extension", "com.apple.product-type.extensionkit-extension"):
    sys.exit(0)

require(env.get("TARGET_NAME") == "Maktabah-iOS"
        and env.get("PRODUCT_TYPE") == "com.apple.product-type.application"
        and env.get("PRODUCT_BUNDLE_IDENTIFIER") == "com.davidpovarsky.chavrusatext"
        and app.name == env.get("WRAPPER_NAME") == env.get("UNLOCALIZED_RESOURCES_FOLDER_PATH") == "Maktabah.app"
        and app.is_absolute() and app.is_dir(), "unexpected app target")
sdk = Path(env.get("MAKTABAH_VECTOR_SDK_ROOT", "")) / "iphoneos"
require(sdk.is_absolute() and (sdk / "Modules/MaktabahVector.swiftmodule").is_file()
        and (sdk / "Libraries/libMaktabahVector.a").is_file(), "missing Vector device slice")

source = Path(sys.argv[3])
require(source.name == name and source.is_file() and not source.is_symlink(), "invalid public policy input")
raw = source.read_bytes()
require(hashlib.sha256(raw).hexdigest() == "3ad629ff931f4ea0b7acf5cbeb4a194833891ea25890896754f0bf4f06b65af8",
        "public policy SHA-256 mismatch")
target = app / name
with target.open("xb") as output:
    output.write(raw)
require(policies() == [target] and target.read_bytes() == raw, "policy verification failed")
PYTHON
fi

echo "==> Sefaria bundle resources staged successfully."
