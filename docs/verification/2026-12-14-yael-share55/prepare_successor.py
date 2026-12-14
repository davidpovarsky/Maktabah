from pathlib import Path
import ast
import difflib
import hashlib
import json

ROOT = Path(__file__).resolve().parent
ORIGINAL = ROOT / 'original/docs/verification/2026-12-13-ariel-reader-share'
SUCCESSOR = ROOT / 'successor-attempt01-mac1'
SUBSTITUTIONS = {
    'agent-990c0444b34b44ecadac47683823483d': 'agent-cfb3fbf4cb3d4e55a600079c057abe9e',
    'agent-e05932c2d32d4525bb21bfab0958aed7': 'agent-5825c837e44b4244a90dcd86eebe1b4a',
    'conv-1e6cdadff974452ebeaf152dab0f0728': 'conv-d6a5d86b81754bb3adec6ba9b7762ceb',
    'otz-reut-view-d4f84aac-20261213-attempt01': 'otz-yael-share-v4-d6a5d86b-20261214-attempt01-mac1',
    'b9c3396a-d75c-4700-870e-9cb7387c97ae': '109bcd84-6a7a-475f-9c53-0cf427912d04',
}

def sha(raw):
    return hashlib.sha256(raw).hexdigest()

def main():
    original_expected = json.loads((ORIGINAL / 'acceptance/CLOSURE-EXPECTED.json').read_text())
    pins_raw = (ORIGINAL / 'acceptance/PINS.json').read_bytes()
    assert sha(pins_raw) == '931de0ff77fdbe2311b83ed8f61108a87d0dc1ead5acca02a1b037dec2d715a4'
    pins = json.loads(pins_raw)
    assert len(pins['sha256']) == 35 and pins['expected_cases'] == 55 and pins['baseline_unsafe_controls'] == 3
    assert len(original_expected['input_sha256']) == 41
    SUCCESSOR.mkdir(exist_ok=False)
    changed = []
    diffs = []
    inputs = {}
    for name, expected_hash in original_expected['input_sha256'].items():
        raw = (ORIGINAL / name).read_bytes()
        assert sha(raw) == expected_hash, name
        new = raw
        if name in {'acceptance/entry.py', 'acceptance/mac_guard.py', 'acceptance/independent_closure.py'}:
            value = raw.decode()
            counts = {}
            for before, after in SUBSTITUTIONS.items():
                counts[before] = value.count(before)
                value = value.replace(before, after)
            new = value.encode()
            inverse = value
            for before, after in reversed(list(SUBSTITUTIONS.items())):
                inverse = inverse.replace(after, before)
            assert inverse.encode() == raw
            ast.parse(value)
            changed.append({'path': name, 'original_sha256': sha(raw), 'successor_sha256': sha(new), 'substitution_counts': counts, 'inverse_exact': True})
            diffs.extend(difflib.unified_diff(raw.decode().splitlines(True), value.splitlines(True), fromfile='original/'+name, tofile='successor/'+name))
        target = SUCCESSOR / name
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(new)
        inputs[name] = sha(new)
    assert len(changed) == 3
    for name, expected_hash in pins['sha256'].items():
        assert sha((SUCCESSOR / name).read_bytes()) == expected_hash, name
    expected = json.loads(json.dumps(original_expected))
    expected['root'] = '/Users/m1/builds/' + SUBSTITUTIONS['otz-reut-view-d4f84aac-20261213-attempt01']
    expected['owner_agent_id'] = SUBSTITUTIONS['agent-990c0444b34b44ecadac47683823483d']
    expected['operator_agent_id'] = SUBSTITUTIONS['agent-e05932c2d32d4525bb21bfab0958aed7']
    expected['input_sha256'] = inputs
    (SUCCESSOR / 'acceptance/CLOSURE-EXPECTED.json').write_text(json.dumps(expected,indent=2)+'\n')
    manifest = {
        'state': 'PREPARED_NOT_ADMITTED_NOT_EXECUTED',
        'source_commit': '8891f4e8b8175a0909503c20c4c874865eb6eb09',
        'product_source_commit': 'a059e7e9069097938a7b3a4c4b51ee51b50524e9',
        'description': 'New V4 execution, never a historical pass; identity/host/private path changes only.',
        'substitutions': SUBSTITUTIONS,
        'changed_source_files': changed,
        'original_inputs': 41,
        'successor_inputs': len(inputs),
        'original_input_bytes': sum((ORIGINAL/n).stat().st_size for n in inputs),
        'successor_input_bytes': sum((SUCCESSOR/n).stat().st_size for n in inputs),
        'original_35_pins_exact': True,
        'pins_sha256': sha(pins_raw),
        'fixture_cases': 55,
        'baseline_unsafe_controls': 3,
        'closure_expected_sha256': sha((SUCCESSOR/'acceptance/CLOSURE-EXPECTED.json').read_bytes()),
        'limits': {'rss_bytes': 512*2**20,'new_bytes':128*2**20,'whole_seconds':120,'terminal_reserve_seconds':15,'parse_seconds':10,'compile_seconds':45,'run_seconds':10},
        'resource_metric': 'unchanged original memory_pressure percentage * hw.memsize with pressure==1; complete source-backed joined forecasts required',
        'allocation': None,
        'root_review_required_before_dispatch': True,
    }
    (SUCCESSOR/'REBIND_MANIFEST.json').write_text(json.dumps(manifest,indent=2)+'\n')
    (SUCCESSOR/'IDENTITY_HOST_PATH_ONLY.diff').write_text(''.join(diffs))
    print(json.dumps(manifest,indent=2))

if __name__ == '__main__':
    main()
