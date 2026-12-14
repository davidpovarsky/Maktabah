#!/usr/bin/env python3
"""Exercise the exact production-carrier join function without starting it."""
import ast
import json
from pathlib import Path
import sys

path = Path(sys.argv[1])
tree = ast.parse(path.read_text())
functions = [node for node in ast.walk(tree) if isinstance(node, ast.FunctionDef) and node.name == "joined_process"]
assert len(functions) == 1
module = ast.fix_missing_locations(ast.Module(body=functions, type_ignores=[]))
namespace = {"join": {"foreign_forecasts": [{"identities": [{"pid": 10, "birth": "anchor-old", "pgid": 10}]}]}}
exec(compile(module, str(path), "exec"), namespace)
joined = namespace["joined_process"]

def row(pid, parent, group, birth):
    return {"pid": pid, "ppid": parent, "pgid": group, "birth": birth}

anchor = row(10, 1, 10, "anchor-old")
service = row(11, 10, 10, "service")
compiler = row(12, 11, 12, "compiler")
foreign = row(13, 1, 10, "foreign")
reused = row(10, 1, 10, "anchor-new")
cases = [
    {"name": "child_in_new_process_group_joins_only_through_live_ancestry", "actual": joined(compiler, [anchor, service, compiler]), "expected": True},
    {"name": "foreign_sibling_in_same_group_is_not_joined", "actual": joined(foreign, [anchor, foreign]), "expected": False},
    {"name": "reused_anchor_pid_with_different_birth_cannot_join_descendants", "actual": joined(compiler, [reused, service, compiler]), "expected": False},
]
for case in cases:
    case["passed"] = case["actual"] == case["expected"]
print(json.dumps({"cases": cases, "passed": sum(case["passed"] for case in cases), "failed": sum(not case["passed"] for case in cases)}))
sys.exit(0 if all(case["passed"] for case in cases) else 1)
