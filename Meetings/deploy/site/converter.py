#!/usr/bin/python3 -B
"""Bound the output of v2.5.7's external converters before publishing to room-files."""
import fcntl
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

LIMIT = 96 * 1024**2  # reserved by pnm.reserve


def charge(path):
    if path.is_symlink() or not path.is_file():
        raise ValueError("unexpected converter output")
    # Include block rounding, a directory entry and PNM's subsequent PNG metadata file.
    return path.stat().st_size + (16384 if path.suffix == ".png" else 8192)


def publish(stage, output, export, limit=LIMIT):
    # mutool draws batches concurrently in a fresh per-conversion UUID directory.
    fd = os.open(output, os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX)
        files = list(stage.iterdir())
        previous = 0 if export else sum(map(charge, output.iterdir()))
        if not files or previous + sum(map(charge, files)) > limit:
            raise ValueError("conversion exceeded reservation")
        for file in files:
            with file.open("rb") as source, (output/file.name).open("xb") as target:
                shutil.copyfileobj(source, target)
    finally:
        os.close(fd)


def main(name, args):
    binary = "/usr/bin/" + name
    if name == "mutool" and args[0] == "show":
        count = int(subprocess.check_output([binary, *args]))
        if not 0 < count <= LIMIT // 16384:
            raise ValueError("invalid page count")
        print(count)
        return
    option = {"soffice": "--outdir", "mutool": "-o", "img2pdf": "--output"}[name]
    index = args.index(option) + 1
    dest = Path(args[index])
    # /tmp is a bounded tmpfs. A failed conversion cannot fill the persistent disk.
    with tempfile.TemporaryDirectory(dir="/tmp") as folder:
        stage = Path(folder)
        if name == "soffice":
            # Numeric container users have no passwd home. LibreOffice also
            # shares a process across conversions unless each gets a profile.
            stage = stage / "output"
            stage.mkdir()
            args[index] = str(stage)
            args.insert(0, "-env:UserInstallation=" + (Path(folder)/"profile").as_uri())
            output = dest
        else:
            args[index] = str(stage/dest.name)
            output = dest.parent
        subprocess.run([binary, *args], check=True)
        publish(stage, output, name == "img2pdf")


if __name__ == "__main__":
    main(Path(sys.argv[0]).name, sys.argv[1:])
