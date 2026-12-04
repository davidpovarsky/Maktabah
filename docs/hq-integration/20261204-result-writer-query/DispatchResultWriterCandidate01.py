#!/usr/bin/env python3
"""One gated invocation of the unchanged controller from a neutral cwd."""
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import platform
import subprocess
import sys

ROOT = Path('/Users/m1/builds/Maktabah-29b4205e-result-writer-query-29cba681')
NEUTRAL = ROOT.parent
PHASE = 'candidate01'
SOURCE = '4c48eae5e1d82f51884ed76fe867797aa83d5b9e9af716ffd6045b807351b93d'
BASE = '29b4205e105bec6a63832b4b59ed607902ff89b9'
PINS = {
    'ResultWriterNativePhase.py': '25a41f046c9c617cd1ef3eec5fdae30d75f7bbc84fe8581b09cf7958cc2ca918',
    'source/Tests/HQ/bookmarks/ResultWriterQuerySnapshotControls.py': 'af52b3b5b5f30e399901b84d33724f0e7938b470917231fe3916b7f8729ce89b',
    'source/Source/Features/Bookmarks/macOS/ResultWriter.swift': SOURCE,
}

assert len(sys.argv) == 2, 'pass the actual root gate receipt SHA'
gate = sys.argv[1]
assert len(gate) == 64 and all(c in '0123456789abcdef' for c in gate)
assert os.getuid() == 501
assert platform.node() == 'b9c3396a-d75c-4700-870e-9cb7387c97ae'
assert ROOT.is_dir() and not ROOT.is_symlink()
assert NEUTRAL == Path('/Users/m1/builds') and NEUTRAL.resolve() == NEUTRAL
for name, expected in PINS.items():
    assert hashlib.sha256((ROOT / name).read_bytes()).hexdigest() == expected, name
assert not (ROOT / PHASE).exists()
for suffix in ['-DISPATCH.json', '-LAUNCH.json', '-FIT.json', '-controller.stdout', '-controller.stderr']:
    assert not (ROOT / (PHASE + suffix)).exists(), suffix

argv = [sys.executable, str(ROOT / 'ResultWriterNativePhase.py'), PHASE, SOURCE, BASE]
record = {
    'at': datetime.now(timezone.utc).isoformat(), 'gate': gate,
    'argv': argv, 'pins': PINS, 'invoker_pid': os.getpid(),
    'invoker_cwd': os.getcwd(), 'controller_cwd': str(NEUTRAL),
    'runner_cwd_contract': str(ROOT),
    'previous_phase': 'baseline01 retained NOT_STARTED75; baseline02 qualified47/12 plus10setup; no overwrite',
    'purpose': 'neutral observer cwd; controller and all exact-scope checks unchanged',
}
with (ROOT / (PHASE + '-DISPATCH.json')).open('x') as f:
    f.write(json.dumps(record, indent=2) + '\n')
with (ROOT / (PHASE + '-controller.stdout')).open('x') as out, (ROOT / (PHASE + '-controller.stderr')).open('x') as err:
    result = subprocess.run(argv, cwd=NEUTRAL, stdout=out, stderr=err, timeout=270)
print(json.dumps({
    'returncode': result.returncode,
    'stdout': (ROOT / (PHASE + '-controller.stdout')).read_text(),
    'stderr': (ROOT / (PHASE + '-controller.stderr')).read_text(),
}))
raise SystemExit(result.returncode)
