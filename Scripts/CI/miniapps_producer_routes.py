"""Select an explicitly committed MiniApps producer input without rewriting history."""

import os
from pathlib import Path, PurePosixPath
import subprocess


def resolve_inputs(root, historical_path):
    """Keep the historical default; require exact Git bytes for a selected route."""
    selected = os.environ.get("OTZARIA_MINIAPPS_PRODUCER_INPUTS")
    if selected is None:
        return Path(historical_path)
    relative = PurePosixPath(selected)
    if (not selected or relative.is_absolute() or str(relative) != selected
            or len(relative.parts) != 3 or relative.parts[:2] != ("Scripts", "CI")
            or not relative.name.endswith(".json")
            or any(character in selected for character in ("\\", "\n", "\r", "\t", "\0"))):
        raise RuntimeError("MiniApps producer input must be one committed Scripts/CI JSON file")
    root = Path(root).resolve(strict=True)
    path = root / selected
    if (not path.is_file() or path.is_symlink()
            or path.resolve(strict=True) != root / selected):
        raise RuntimeError("MiniApps producer input must be a canonical regular file")
    committed = subprocess.run(
        ["git", "show", "HEAD:" + selected], cwd=root, check=False,
        stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=30)
    if committed.returncode or committed.stdout != path.read_bytes():
        raise RuntimeError("MiniApps producer input is not the exact committed file")
    return path
