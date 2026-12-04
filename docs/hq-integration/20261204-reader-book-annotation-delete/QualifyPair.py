#!/usr/bin/env python3
"""Read-only byte and assertion qualification of the retained native pair."""
import argparse
import ast
import hashlib
import json
from pathlib import Path
import tarfile

BOOK = 'Source/Features/Reader/iOS/Toolbar/iOSBookAnnotationsView.swift'
RUNNER = 'Tests/HQ/reader/ReaderBookAnnotationDeleteControls.py'
BASE = '6d5f7cd5bbe7bb406438a17af88c60caec6a9152'
RUNNER_SHA = 'e355553ce0aa55c79c467cfaafde9767d9eb4047051795873ee014008ed6b8cb'
INVENTORY_SHA = 'ac2909f9726f7e4753b49cbc64cf43d823bfe2ec0ed11e2bdfa7745aee226ae3'
COMPILER_SHA = '84b410d8143298f90ab0b721d488dab90e2fdbf23577ae6186162832a1155cb7'
CONTROLLER_SHA = 'cc1a22b1f4318b966861d2021dca6ae98455b5b74aaa796cfca5fca518e70de5'

def sha(raw):
    return hashlib.sha256(raw).hexdigest()

def blob(raw):
    return hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest()

def js(path):
    return json.loads(path.read_text())

def same(a, b):
    return json.dumps(a, sort_keys=True, ensure_ascii=False, separators=(',', ':')) == json.dumps(b, sort_keys=True, ensure_ascii=False, separators=(',', ':'))

def phase(root, name, expected_failed):
    directory = root / name
    result, manifest, cases = (js(directory / x) for x in ['RESULT.json', 'MANIFEST.json', 'CASES.json'])
    wrapper, after, launch = (js(root / (name + x)) for x in ['-WRAPPER.json', '-AFTER.json', '-LAUNCH.json'])
    expected_exit = 1 if expected_failed else 0
    assert result['behavior_qualified'] and not result['prepare_only']
    assert result['source_ref'] == manifest['source_ref'] == BASE
    assert result['compile_exit'] == 0 and result['run_exit'] == result['wrapper_exit'] == expected_exit
    assert result['source_unchanged_during_run'] and not result['setup_errors']
    assert wrapper['started'] and wrapper['inputsUnchanged']
    assert wrapper['childExit'] == wrapper['exit'] == expected_exit
    assert not wrapper['ownProcessGroup'] and not wrapper['cleanup'] and not wrapper['outerTimedOut']
    assert wrapper['orchestrationError'] is None
    assert not after['ownProcessGroup'] and not after['cleanup']
    assert launch['runnerSHA256'] == RUNNER_SHA and launch['launcherSHA256'] == CONTROLLER_SHA
    assert launch['compiler']['sha256'] == result['compiler_sha256'] == COMPILER_SHA
    assert sha((root / (name + '-FIT.json')).read_bytes()) == launch['fitSHA256']
    for stream in ['stdout', 'stderr']:
        assert sha((root / (name + '-wrapper.' + stream)).read_bytes()) == wrapper[stream + 'SHA256']
    assert [x['name'] for x in result['steps']] == ['compiler-version', 'compile', 'runtime']
    for step in result['steps']:
        assert not step['timed_out']
        for stream in ['stdout', 'stderr']:
            assert sha((directory / (step['name'] + '.' + stream)).read_bytes()) == step[stream + '_sha256']
    assert [x['exit'] for x in result['steps']] == [0, 0, expected_exit]
    assert not (directory / 'compile.stderr').read_bytes() and not (directory / 'runtime.stderr').read_bytes()
    inventory_path = directory / 'EXPECTED-INVENTORY.json'
    assert sha(inventory_path.read_bytes()) == INVENTORY_SHA
    inventory = js(inventory_path)
    assert inventory['product_count'] == len(inventory['product']) == 105
    assert inventory['qualification_count'] == len(inventory['qualification']) == 8
    assert len(set(inventory['product'])) == 105 and len(set(inventory['qualification'])) == 8
    assert manifest['expected_product_names'] == inventory['product']
    assert manifest['expected_qualification_names'] == inventory['qualification']
    for key, count in [('checks', 105), ('qualification', 8)]:
        rows = cases[key]
        names = inventory['product' if key == 'checks' else 'qualification']
        assert len(rows) == count and [x['name'] for x in rows] == names
        assert all(type(x['passed']) is bool and x['passed'] == same(x['actual'], x['expected']) for x in rows)
    failed = sum(not x['passed'] for x in cases['checks'])
    assert failed == expected_failed and cases['failed'] == failed and cases['passed'] == 105 - failed
    assert result['product_passed'] == 105 - failed and result['product_failed'] == failed
    assert result['qualification_passed'] == 8 and result['qualification_failed'] == 0
    assert all(x['passed'] for x in cases['qualification']) and not cases['setup_errors']
    tasks = cases['task_observation']
    assert tasks == result['task_observation'] and tasks['joined'] == tasks['launched'] and tasks['pending'] == 0
    assert tasks['joined'].count('context-menu') == 3
    assert tasks['joined'].count('editor') == (9 if name.startswith('baseline') else 0)
    assert sha((directory / 'CASES.json').read_bytes()) == result['case_sha256']
    sources = {}
    assert len(manifest['inputs']) == 13 and len({x['path'] for x in manifest['inputs']}) == 13
    for row in manifest['inputs']:
        raw = (directory / row['snapshot']).read_bytes()
        assert len(raw) == row['bytes'] and sha(raw) == row['sha256'] and blob(raw) == row['git_blob']
        sources[row['path']] = raw
    assert sha(sources[RUNNER]) == RUNNER_SHA
    extracted = {}
    assert len(manifest['extractions']) == 8
    for row in manifest['extractions']:
        raw = (directory / row['snapshot']).read_bytes()
        assert len(raw) == row['bytes'] and sha(raw) == row['sha256']
        text = raw.decode(); original = sources[row['source']].decode()
        assert text.startswith(row['marker']) and original.count(text) == 1 and original.count(row['marker']) == 1
        extracted[row['name']] = text
    declarations = manifest['callback_declarations']
    assert set(declarations) == {'book', 'sheet'}
    for row in declarations.values():
        assert sources[row['source']].decode().splitlines().count(row['text']) == 1
        assert sha(row['text'].encode()) == row['sha256']
    changed = {}
    for item, member in zip(manifest['transformations'], ['book_editor_callback', 'book_context_action']):
        original = extracted[member]
        value = original.replace(item['needle'], item['replacement'])
        assert original.count(item['needle']) == item['count']
        assert sha(original.encode()) == item['original_sha256']
        assert sha(value.encode()) == item['compiled_sha256']
        assert value.replace(item['replacement'], item['needle']) == original and item['inverse_exact']
        changed[member] = value
    constants = {}
    for node in ast.parse(sources[RUNNER]).body:
        if isinstance(node, ast.Assign) and len(node.targets) == 1 and isinstance(node.targets[0], ast.Name):
            if node.targets[0].id in ['BOUNDARIES', 'ORIGINAL', 'DRIVER']:
                constants[node.targets[0].id] = ast.literal_eval(node.value)
    assert set(constants) == {'BOUNDARIES', 'ORIGINAL', 'DRIVER'}
    e = extracted
    rebuilt = {
        'Boundaries.swift': constants['BOUNDARIES'].replace('// __ORIGINAL_READER_DELETE__', e['reader_delete']).replace('// __ORIGINAL_SHEET_ON_DELETE_DECLARATION__', declarations['sheet']['text']),
        'OriginalMembers.swift': constants['ORIGINAL'].replace('// __ORIGINAL_ERROR_ENUM__', e['original_error_enum'])
            .replace('__ORIGINAL_PARENT_CALLBACK__', e['parent_callback'][e['parent_callback'].index('{'):])
            .replace('// __ORIGINAL_BOOK_ON_DELETE_DECLARATION__', declarations['book']['text'])
            .replace('__ORIGINAL_EDITOR_CALLBACK__', changed['book_editor_callback'][changed['book_editor_callback'].index('{'):])
            .replace('// __ORIGINAL_CONTEXT_ACTION_BODY__', changed['book_context_action'][changed['book_context_action'].index('{') + 1:-1])
            .replace('// __ORIGINAL_BOOK_DELETE_HELPER__', e['book_delete_helper'])
            .replace('// __ORIGINAL_SHEET_DELETE__', e['sheet_delete'])
            .replace('// __ORIGINAL_ALERT_OK_BODY__', e['sheet_alert_ok'][e['sheet_alert_ok'].index('{') + 1:-1]),
        'Driver.swift': constants['DRIVER'].replace('__EXPECTED_NAMES__', json.dumps(inventory['product'])),
    }
    assert len(manifest['generated']) == 3
    for row in manifest['generated']:
        raw = (directory / row['path']).read_bytes()
        assert raw == rebuilt[row['path']].encode() and len(raw) == row['bytes'] and sha(raw) == row['sha256']
    prefix = str(Path(result['run_command'][1])) + '/'
    relative_inputs = [x.removeprefix(prefix) for x in manifest['compiler_inputs']]
    expected_inputs = ['inputs/Source/Features/Annotations/Models/Annotation.swift',
                       'inputs/Source/LibraryBackend/LibraryBackendModels.swift', *rebuilt]
    assert relative_inputs == expected_inputs
    command = result['compile_command']
    assert command == result['steps'][1]['argv']
    assert command[command.index('-module-cache-path') + 2:-2] == manifest['compiler_inputs']
    return {'name': name, 'result': result, 'manifest': manifest, 'cases': cases, 'launch': launch,
            'sources': sources, 'extracted': extracted, 'generated': rebuilt,
            'result_sha256': sha((directory / 'RESULT.json').read_bytes()),
            'manifest_sha256': sha((directory / 'MANIFEST.json').read_bytes())}

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--raw', type=Path, required=True)
    parser.add_argument('--archive', type=Path, required=True)
    parser.add_argument('--delta', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    raw = args.raw
    index = js(raw / 'RAW-FILE-INDEX.json')
    assert len(index['files']) == index['file_count']
    expected = {}
    for row in index['files']:
        data = (raw / row['path']).read_bytes()
        assert len(data) == row['bytes'] and sha(data) == row['sha256']
        assert row['path'] not in expected
        expected[row['path']] = data
    expected['RAW-FILE-INDEX.json'] = (raw / 'RAW-FILE-INDEX.json').read_bytes()
    packed = {}
    with tarfile.open(args.archive, 'r:gz') as tar:
        for member in tar.getmembers():
            assert member.isfile() and member.name not in packed
            packed[member.name] = tar.extractfile(member).read()
    assert packed == expected
    a, b = phase(raw, 'baseline02', 36), phase(raw, 'candidate01', 0)
    assert set(a['sources']) == set(b['sources'])
    changed = [x for x in a['sources'] if a['sources'][x] != b['sources'][x]]
    assert changed == [BOOK]
    for key in ['compiler', 'sdk', 'python', 'launcherSHA256', 'runnerSHA256']:
        assert a['launch'][key] == b['launch'][key]
    for key in ['compiler_version', 'compiler_sha256', 'platform', 'uname']:
        assert a['result'][key] == b['result'][key]
    assert [(x['name'], x['expected']) for x in a['cases']['checks']] == [(x['name'], x['expected']) for x in b['cases']['checks']]
    assert a['cases']['qualification'] == b['cases']['qualification']
    assert [x for x in a['extracted'] if a['extracted'][x] != b['extracted'][x]] == ['book_editor_callback']
    assert a['generated']['Driver.swift'] == b['generated']['Driver.swift']
    assert a['generated']['Boundaries.swift'] == b['generated']['Boundaries.swift']
    delta = js(args.delta)
    before, after = a['sources'][BOOK], b['sources'][BOOK]
    assert sha(before) == delta['before_sha256'] and sha(after) == delta['after_sha256']
    assert before.count(delta['before'].encode()) == after.count(delta['after'].encode()) == 1
    assert after.replace(delta['after'].encode(), delta['before'].encode(), 1) == before
    old = js(raw / 'baseline01/RESULT.json')
    assert old['compile_exit'] == 1 and old['run_exit'] is None and not old['behavior_qualified']
    assert old['product_passed'] == old['product_failed'] == old['qualification_passed'] == old['qualification_failed'] == 0
    assert not (raw / 'baseline01/CASES.json').exists()
    change_names = [x['name'] for x, y in zip(a['cases']['checks'], b['cases']['checks']) if not same(x['actual'], y['actual'])]
    report = {'schema': 'otz-reader-book-delete-qualified-pair/1', 'base': BASE,
              'qualified_pair': ['baseline02', 'candidate01'],
              'baseline': {'passed': 69, 'failed': 36, 'setup_passed': 8, 'result_sha256': a['result_sha256']},
              'candidate': {'passed': 105, 'failed': 0, 'setup_passed': 8, 'result_sha256': b['result_sha256']},
              'same_ordered_product_names_and_expected_values': 105, 'same_setup_checks': 8,
              'actual_changed_names': change_names, 'raw_file_count': len(index['files']), 'archive_member_count': len(packed),
              'archive_sha256': sha(args.archive.read_bytes()), 'raw_index_sha256': sha((raw / 'RAW-FILE-INDEX.json').read_bytes()),
              'source_snapshots_verified': 26, 'unchanged_inputs_between_qualified_phases': 12,
              'original_member_snapshots_verified': 16, 'callback_declarations_verified': 4,
              'generated_files_reconstructed': 6, 'task_observation_inverses_verified': 4,
              'two_whole_original_models_per_phase': True, 'five_compile_inputs_per_phase': True,
              'same_compiler_sdk_python_driver_and_receivers': True, 'sole_product_whole_file_inverse_exact': True,
              'actual_task_observation': {'baseline': a['cases']['task_observation'], 'candidate': b['cases']['task_observation']},
              'unqualified_baseline01': 'Retained compile-only Thread.isMainThread async-call diagnostic; no runtime or behavioral claim.',
              'scope': 'Original synchronous callback/Sheet/Reader members plus two complete models. Memory Store, reload/refresh/feedback/state/dismissal ports; real original Tasks retained and awaited. No mounted UI, actual DB/CloudKit, native editor custody, App, SDK or previous PR112 campaign.'}
    assert not args.output.exists()
    args.output.write_text(json.dumps(report, ensure_ascii=False, indent=2) + '\n')
    print(json.dumps({'output': str(args.output), 'sha256': sha(args.output.read_bytes()), 'raw_files': len(index['files']), 'actual_changed': len(change_names)}))

if __name__ == '__main__':
    main()
