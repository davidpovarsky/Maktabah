"""Admit the explicit owner-Mac input location without changing producer evidence."""
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import platform
import subprocess

SCRIPT = 'Scripts/CI/miniapps_private_input_routes.py'
STANDARD_INPUT = 'Scripts/CI/otzaria-miniapps-native-9565-9bcdecfc-hosted.inputs.json'
FINAL_INPUT = 'Scripts/CI/otzaria-miniapps-native-9565-9bcdecfc-final-completion.inputs.json'
STANDARD_SHA256 = 'f2cdb1b63b5a84eccfebee11e13ee544b30bfe5bdf903a8f449de461011fb328'
FINAL_RETAINER = 'Scripts/CI/retain-current-miniapps-final-evidence.py'
FINAL_RETAINER_SHA256 = '22429480ea6dd5e4ed094bc9572b2777819d5fce72a821e6521f3539254898c7'
FINAL_HOME = Path('/Users/m1')
FINAL_DESTINATION = FINAL_HOME / 'otzaria-miniapps-local-origin-9565'
SOURCE_INPUTS = (SCRIPT, STANDARD_INPUT, FINAL_INPUT,
                 'Scripts/CI/miniapps_producer_routes.py',
                 'Scripts/CI/run-current-miniapps-native.py',
                 'Scripts/CI/restore-miniapps-private-producer.py')


def require(value, reason):
    if not value:
        raise RuntimeError(reason)


def selected_input(environment):
    route = environment.get('MINIAPPS_RUNNER_ROUTE', 'standard')
    require(route in {'standard', 'final-completion'}, 'Unknown MiniApps input runner route')
    expected = FINAL_INPUT if route == 'final-completion' else STANDARD_INPUT
    require(environment.get('OTZARIA_MINIAPPS_PRODUCER_INPUTS') == expected,
            'MiniApps input selector must match the explicit workflow runner route')
    return expected


def committed(root, name):
    path = root / name
    require(path.is_file() and not path.is_symlink() and path.resolve() == path,
            'MiniApps input route source is missing or aliased: ' + name)
    raw = path.read_bytes()
    require(raw == subprocess.check_output(['git', '-C', str(root), 'show', 'HEAD:' + name], timeout=30),
            'MiniApps input route differs from exact committed source: ' + name)
    return raw


def prepare_final(root, environment):
    root = Path(root)
    require(root.resolve() == root, 'MiniApps input route checkout is aliased')
    require(selected_input(environment) == FINAL_INPUT, 'Explicit final-completion input is required')
    raws = {name: committed(root, name) for name in SOURCE_INPUTS}
    require(hashlib.sha256(raws[STANDARD_INPUT]).hexdigest() == STANDARD_SHA256,
            'Original hosted MiniApps input bytes changed')
    original_path = b'/Users/runner/otzaria-miniapps-local-origin-9565/producer-manifest.json'
    require(raws[STANDARD_INPUT].count(original_path) == 1
            and raws[FINAL_INPUT] == raws[STANDARD_INPUT].replace(
                original_path, str(FINAL_DESTINATION / 'producer-manifest.json').encode(), 1),
            'Final MiniApps input may change only the original manifest parent directory')
    raw = committed(root, FINAL_RETAINER)
    require(hashlib.sha256(raw).hexdigest() == FINAL_RETAINER_SHA256,
            'Original final MiniApps job identity adapter changed')
    spec = importlib.util.spec_from_file_location('miniapps_final_input_identity', root / FINAL_RETAINER)
    final = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(final)
    transport = final.load_transport(root)
    records = {name: {'bytes': len(value), 'sha256': hashlib.sha256(value).hexdigest()}
               for name, value in raws.items()}
    return final, transport, records


def local_identity():
    require(platform.system() == 'Darwin' and platform.machine() == 'arm64',
            'Final MiniApps inputs require the real m1 Apple account and its canonical owned home')
    import pwd
    uid, euid = os.getuid(), os.geteuid()
    account = pwd.getpwuid(uid)
    home = Path(account.pw_dir)
    observed = {'system': platform.system(), 'machine': platform.machine(),
                'uid': uid, 'euid': euid, 'user': account.pw_name,
                'account_home': account.pw_dir, 'path_home': str(Path.home()),
                'real_home': str(home.resolve(strict=True)),
                'home_owner_uid': home.stat().st_uid,
                'home_is_directory': home.is_dir(), 'home_is_symlink': home.is_symlink(),
                'home_writable': os.access(home, os.W_OK), 'home_searchable': os.access(home, os.X_OK)}
    require_owner(observed)
    require(FINAL_DESTINATION.resolve(strict=False) == FINAL_DESTINATION,
            'Final MiniApps input destination is aliased')
    if FINAL_DESTINATION.exists() or FINAL_DESTINATION.is_symlink():
        require(FINAL_DESTINATION.is_dir() and not FINAL_DESTINATION.is_symlink()
                and FINAL_DESTINATION.stat().st_uid == uid,
                'Existing final MiniApps input directory belongs to a different owner or alias')
    return observed


def require_owner(local):
    require(type(local) is dict and local.get('system') == 'Darwin' and local.get('machine') == 'arm64'
            and type(local.get('uid')) is int and local['uid'] == 501
            and type(local.get('euid')) is int and local['euid'] == 501
            and local.get('user') == 'm1' and local.get('account_home') == str(FINAL_HOME)
            and local.get('path_home') == str(FINAL_HOME) and local.get('real_home') == str(FINAL_HOME)
            and type(local.get('home_owner_uid')) is int and local['home_owner_uid'] == 501
            and local.get('home_is_directory') is True and local.get('home_is_symlink') is False
            and local.get('home_writable') is True and local.get('home_searchable') is True,
            'Final MiniApps inputs require the real m1 Apple account and its canonical owned home')


def bind_observation(root, environment, prepared, run, jobs, event, local):
    final, transport, records = prepared
    require_owner(local)
    context = final.identity(root, environment, run, jobs, event, transport)
    context['execution_inputs'].update(records)
    return {'schema': 'otzaria.private-miniapps-final-input-admission/1',
            'status': 'REAL_OWNER_JOB_INPUT_ROUTE_ADMITTED_NO_NATIVE_ACCEPTANCE',
            'configuration_path': FINAL_INPUT, 'destination': str(FINAL_DESTINATION),
            'local_identity': local, 'execution_context': context,
            'producer_evidence_rewritten': False, 'native_cases_executed': 0,
            'native_acceptance_inferred': False}


def admit(root, environment):
    if selected_input(environment) == STANDARD_INPUT:
        return None
    prepared = prepare_final(root, environment)
    local = local_identity()
    event_path = Path(environment['GITHUB_EVENT_PATH'])
    require(event_path.is_file() and not event_path.is_symlink()
            and event_path.resolve() == event_path, 'Missing or aliased original GitHub dispatch event')
    event = json.loads(event_path.read_bytes())
    final, transport, _ = prepared
    run, jobs = final.observe(transport.GitHub(), environment)
    return bind_observation(root, environment, prepared, run, jobs, event, local)
