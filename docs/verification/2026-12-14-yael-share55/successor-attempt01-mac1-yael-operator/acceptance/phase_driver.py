"""Carrier phase barriers around the unchanged, pinned run_checks.run function.

No commands, timeouts, compiler flags, fixture input or test oracle are replaced.
The original function creates/reaps each child. A remaining recorded PG refuses
the next phase; this wrapper never adopts or signals a group by its number.
"""
import datetime
import hashlib
import importlib.util
import json
from pathlib import Path
import sys
from process_custody import snapshot

ROOT = Path(__file__).resolve().parents[1]
records = {"status": "ENTERED", "phases": [], "recorded_groups": [], "launch_pending": False,
           "fixture_oracles_changed": False}
groups = set()
controller = None


class PhaseClosureRefusal(RuntimeError):
    pass


def now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()


def save():
    records["recorded_groups"] = sorted(groups)
    target = ROOT / "CARRIER-PHASES.json"
    pending = ROOT / "CARRIER-PHASES.tmp"
    pending.write_text(json.dumps(records, indent=2) + "\n")
    pending.replace(target)


def barrier(stage):
    rows, _ = snapshot()
    if controller is None or not any(row['pid'] == controller['pid'] and row['birth'] == controller['birth'] for row in rows):
        raise PhaseClosureRefusal('original_controller_not_current; no following phase')
    remaining = [row for row in rows if row["pgid"] in groups]
    event = {"stage": stage, "utc": now(), "remaining_recorded_groups": remaining}
    records.setdefault("barriers", []).append(event)
    save()
    if remaining:
        raise PhaseClosureRefusal("recorded_phase_group_not_closed; no group adoption or signal")


def main():
    global controller
    controller = json.loads((ROOT / 'ADMISSION.json').read_text())['controller_identity']
    path = ROOT / "acceptance/run_checks.py"
    pins = json.loads((ROOT / "acceptance/PINS.json").read_text())
    assert hashlib.sha256(path.read_bytes()).hexdigest() == pins["sha256"]["acceptance/run_checks.py"]
    spec = importlib.util.spec_from_file_location("original_share_component_driver", path)
    original = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(original)
    original_run = original.run
    original_subprocess = original.subprocess

    class RecordingSubprocess:
        def __getattr__(self, name):
            return getattr(original_subprocess, name)

        def Popen(self, *args, **kwargs):
            # Record the actual direct-child private group at launch, even if
            # it exits before the outer sampler observes its birth identity.
            if kwargs.get("start_new_session") is not True:
                raise PhaseClosureRefusal("original_phase_lost_private_group")
            records['launch_pending'] = True
            save()
            child = original_subprocess.Popen(*args, **kwargs)
            groups.add(child.pid)
            records.setdefault("launches", []).append({"pid": child.pid, "pgid": child.pid, "utc": now()})
            records['launch_pending'] = False
            try:
                save()
            except BaseException:
                # This unreaped direct child cannot have a reused PID. Never
                # signal other members by group number on an evidence error.
                if child.poll() is None:
                    child.kill()
                child.wait(timeout=2)
                raise
            return child

    original.subprocess = RecordingSubprocess()

    def guarded_run(command, timeout, log, command_records):
        barrier("before_" + log.stem)
        count = len(command_records)
        returned = original_run(command, timeout, log, command_records)
        if len(command_records) != count + 1:
            raise PhaseClosureRefusal("original_phase_record_missing")
        record = command_records[-1]
        if type(record.get("pid")) is not int or record["pid"] <= 1:
            raise PhaseClosureRefusal("original_phase_pid_missing")
        if record["pid"] not in groups:
            raise PhaseClosureRefusal("original_phase_launch_record_missing")
        groups.add(record["pid"])
        records["phases"].append(dict(record))
        save()
        barrier("after_" + log.stem)
        return returned

    original.run = guarded_run
    try:
        original.main()
        barrier("before_driver_exit")
        records["status"] = "ORIGINAL_DRIVER_COMPLETED"
    except PhaseClosureRefusal as error:
        records["status"] = "REFUSED_PHASE_CLOSURE"
        records["error"] = str(error)
        raise
    except BaseException as error:
        records["status"] = "ORIGINAL_DRIVER_FAILED"
        records["error"] = str(error)
        raise
    finally:
        records["completed_utc"] = now()
        save()


if __name__ == "__main__":
    main()
