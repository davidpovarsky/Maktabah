"""Reverse only enumerated downstream hooks; never alter source or evidence."""
import hashlib
import json
from pathlib import Path
import sys

root = Path(sys.argv[1]).resolve(strict=True)
rows = []


def project(name, changes, expected):
    raw = (root / 'Scripts/CI' / name).read_bytes()
    value = raw.decode()
    for after, before, count in changes:
        assert value.count(after) == count, (name, after, value.count(after), count)
        value = value.replace(after, before)
    observed = hashlib.sha256(value.encode()).hexdigest()
    assert observed == expected, (name, observed, expected)
    rows.append({'path': 'Scripts/CI/' + name, 'candidate_sha256': hashlib.sha256(raw).hexdigest(),
                 'restored_sha256': observed, 'exact_reversed_hooks': sum(c[2] for c in changes)})
    return value


project('hq-original-editor-distribution.py', [(
'''        preparation = runpy.run_path(str(owned_path(root, "Scripts/CI/prepare_hanlin_source_composition.py")))
        historical = preparation["prepare"](root, admitted["shared_runtime"], report["hanlin_sdk_source"])
        if historical is not None:
            write(evidence / "hanlin-historical-object-preparation.json", historical)
''', '', 1)], 'a2c15d2ef356d95a408dcbee2334a1e6ddd0e851429d48e32878ee9dad74dc4a')
signature = (root / 'Scripts/CI/original_editor_device_signature.py').read_text()
start = signature.index('def bind_reviewed_device_configuration(')
end = signature.index('def context(', start)
project('original_editor_device_signature.py', [
    (signature[start:end], '', 1),
    ('    bind_reviewed_device_configuration(root, json.loads(committed), admitted, sdk)\n',
     '    bind_reviewed_configuration(json.loads(committed), admitted)\n', 1)
], '20b271e820ee0d0c7652b776756cc814201929636d3bcbd644703b7f5ed9b831')
project('original_editor_hosted_admission.py', [
    ('\nimport original_editor_current_hosted_ownership as current_ownership\n', '', 1),
    ('    current_ownership.selected(config)\n', '', 1),
    ("current_ownership.required_steps(config, config['variant'], variant['required_steps'])", "variant['required_steps']", 1),
    ("current_ownership.required_steps(config, 'debug-simulator', VARIANTS['debug-simulator']['required_steps'])",
     "VARIANTS['debug-simulator']['required_steps']", 1),
    ("    current_ownership.validate_source(config, before, qualification['shared_runtime_ownership'])\n", '', 2),
    ("    current = current_ownership.validate_source(config, before, qualification['shared_runtime_ownership'])\n", '', 1),
    ("            **({current_ownership.FIELD: current} if current is not None else {}),\n", '', 1)
], '68dff77647f67bb6ca01c338c69fa810f799dca76cb58e6df56796dd0b2aae7b')
composition_runtime = project('original_editor_shared_runtime.py', [
    ('import original_editor_current_hosted_ownership as current_ownership\n', '', 1),
    ("    owner = qualification.get('shared_runtime_ownership', {})\n"
     "    current = current_ownership.selected(config, owner)\n"
     "    implementations = current_ownership.IMPLEMENTATION_MODULES if current else PRODUCTS\n", '', 1),
    ("            'Unreviewed exact shared implementation contract')\n",
     "            'Unreviewed exact shared implementation contract')\n"
     "    owner = qualification.get('shared_runtime_ownership', {})\n", 1),
    ("shared.get('host_products') == implementations", "shared.get('host_products') == PRODUCTS", 1),
    ("owner.get('shared_host_products') == implementations", "owner.get('shared_host_products') == PRODUCTS", 1),
    ("    for module in [*implementations, *(['Logging'] if current else [])]:\n", "    for module in PRODUCTS:\n", 1),
    ("    current_proof = current_ownership.distribution_proof(config, owner, admitted, distribution) if current else None\n", '', 1),
    ("            **({'implementation_modules': list(implementations), current_ownership.FIELD: current_proof}\n"
     "               if current else {}),\n", '', 1),
    ("    current_contract = current_ownership.app_contract(admitted)\n", '', 1),
    ("    if current_contract is not None:\n        current_ownership.validate_app_paths(app, images)\n", '', 1),
    ("        if current_contract is not None:\n            current_ownership.validate_reuse(current_contract, previous, app)\n", '', 1),
    ("    implementations = current_ownership.IMPLEMENTATION_MODULES if current_contract is not None else PRODUCTS\n"
     "    namespaces = ['_$s' + str(len(m)) + m for m in implementations]\n",
     "    namespaces = ['_$s' + str(len(m)) + m for m in PRODUCTS]\n", 1),
    ("    current_proof = (current_ownership.verify_app_modules(admitted, app, symbols, current_contract)\n"
     "                     if current_contract is not None else None)\n", '', 1),
    ("              **({current_ownership.FIELD: current_proof} if current_contract is not None else {}),\n", '', 1)
], '34403e169ff0dcff9b08cf28a85ad0013e99ce8d89e617f64aed4d20a8ea309c')
for after, before in [
    ('from original_editor_hanlin_source_composition import read_source_review, verify_source_composition',
     'from original_editor_hanlin_equivalence import read_review, verify_hanlin_sources'),
    ("read_source_review(root, equivalence, shared['hanlin_revision'])", "read_review(root, equivalence, shared['hanlin_revision'])"),
    ("verify_source_composition(root, shared, report['hanlin_sdk_source'])", "verify_hanlin_sources(root, shared, report['hanlin_sdk_source'])")
]:
    assert composition_runtime.count(after) == 1
    composition_runtime = composition_runtime.replace(after, before)
assert hashlib.sha256(composition_runtime.encode()).hexdigest() == '2055d7087b8b46aa9203d3e1539948fb3e9e22099bba1c3da09841401b65b903'
rows[-1]['original_97f_sha256_after_three_upstream_hooks'] = hashlib.sha256(composition_runtime.encode()).hexdigest()
print(json.dumps({'schema': 'otzaria.host-adaptation-exact-inverses/1', 'status': 'PASS',
                  'source_only': True, 'acceptance_granted': False, 'rows': rows}, indent=2, sort_keys=True))
