"""Finite carrier process evidence. Group numbers alone never grant custody."""
import os
import subprocess
import datetime


def parse_processes(output, required_pid):
    result = []
    seen = set()
    for line in output.splitlines():
        if not line.strip():
            continue
        fields = line.strip().split(None, 9)
        if len(fields) != 10:
            raise RuntimeError("malformed_process_snapshot")
        pid, ppid, pgid, rss = map(int, fields[:4])
        if min(pid, ppid, pgid, rss) < 0 or pid in seen:
            raise RuntimeError("malformed_process_identity")
        seen.add(pid)
        result.append({"pid": pid, "ppid": ppid, "pgid": pgid,
                       "rss": rss * 1024, "birth": " ".join(fields[4:9]), "comm": fields[9]})
    if required_pid not in seen:
        raise RuntimeError("process_snapshot_omitted_observer")
    return result


def snapshot():
    probe = subprocess.Popen(["/bin/ps", "-axo", "pid=,ppid=,pgid=,rss=,lstart=,comm="],
                             text=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    try:
        output, error = probe.communicate(timeout=2)
    except BaseException:
        try:
            probe.kill()
        except ProcessLookupError:
            pass
        probe.communicate(timeout=1)
        raise
    if probe.returncode != 0:
        raise RuntimeError("process_snapshot_failed:" + str(probe.returncode) + ":" + error[:300])
    rows = parse_processes(output, os.getpid())
    observed_probe = next((r for r in rows if r["pid"] == probe.pid), None)
    return [r for r in rows if r["pid"] != probe.pid], observed_probe


class ProcessCustody:
    def __init__(self, controller):
        self.controller = dict(controller)
        self.seen = {(controller["pid"], controller["birth"]): dict(controller)}
        self.groups = set()
        self.group_births = {}

    def observe(self, rows):
        """Authenticate live ancestry/births, then groups with a live anchor."""
        own = self.controller
        if not any(r["pid"] == own["pid"] and r["birth"] == own["birth"] for r in rows):
            raise RuntimeError("original_controller_identity_missing")
        selected = {r["pid"] for r in rows if (r["pid"], r["birth"]) in self.seen}
        selected.add(own["pid"])
        changed = True
        while changed:
            anchored = {r["pgid"] for r in rows if r["pid"] in selected
                        and r["pgid"] != own["pgid"] and r["pgid"] > 1
                        and (r["pgid"] in self.groups or r["pgid"] in selected)}
            anchored = {group for group in anchored if not any(
                r["pid"] == group and group in self.group_births
                and r["birth"] != self.group_births[group] for r in rows)}
            added = {r["pid"] for r in rows if r["ppid"] in selected or r["pgid"] in anchored}
            changed = bool(added - selected)
            selected.update(added)
        authenticated = [r for r in rows if r["pid"] in selected]
        for row in authenticated:
            self.seen.setdefault((row["pid"], row["birth"]), dict(row))
            group = row["pgid"]
            if row["pid"] != own["pid"] and group > 1 and group != own["pgid"]:
                if group in selected or group in self.groups:
                    self.groups.add(group)
                    if row["pid"] == group:
                        self.group_births.setdefault(group, row["birth"])
        ambiguous = [r for r in rows if r["pgid"] in self.groups and r["pid"] not in selected]
        return authenticated, ambiguous


def closure_observation(rows, controller_pid, known, groups):
    identities = {(r["pid"], r["birth"]) for r in known}
    remaining = [r for r in rows if r["pid"] == controller_pid
                 or (r["pid"], r["birth"]) in identities or r["pgid"] in groups]
    return {"controller_pid_absent": all(r["pid"] != controller_pid for r in rows),
            "all_known_pid_birth_absent": all((r["pid"], r["birth"]) not in identities for r in rows),
            "all_recorded_process_groups_absent": all(r["pgid"] not in groups for r in rows),
            "remaining": remaining}


def require_phase_custody(value):
    """A partial/stale phase journal can never prove complete process scope."""
    terminals = {'ORIGINAL_DRIVER_COMPLETED', 'ORIGINAL_DRIVER_FAILED', 'REFUSED_PHASE_CLOSURE'}
    if not isinstance(value, dict) or value.get('status') not in terminals:
        raise RuntimeError('phase_custody_has_no_terminal_record')
    try:
        completed = datetime.datetime.fromisoformat(value['completed_utc'])
    except (KeyError, TypeError, ValueError) as error:
        raise RuntimeError('phase_custody_terminal_stamp_missing') from error
    if completed.tzinfo is None or completed > datetime.datetime.now(datetime.timezone.utc):
        raise RuntimeError('phase_custody_terminal_stamp_invalid')
    if value.get('launch_pending') is not False:
        raise RuntimeError('phase_launch_custody_incomplete')
    recorded = value.get('recorded_groups')
    launches = value.get('launches', [])
    phases = value.get('phases')
    if not isinstance(recorded, list) or not isinstance(launches, list) or not isinstance(phases, list):
        raise RuntimeError('phase_custody_lists_missing')
    if any(type(g) is not int or g <= 1 for g in recorded):
        raise RuntimeError('phase_custody_group_invalid')
    launch_groups = []
    for launch in launches:
        if not isinstance(launch, dict) or type(launch.get('pid')) is not int \
                or launch['pid'] <= 1 or launch.get('pgid') != launch['pid']:
            raise RuntimeError('phase_custody_launch_invalid')
        launch_groups.append(launch['pgid'])
    if set(launch_groups) != set(recorded):
        raise RuntimeError('phase_custody_launch_group_missing')
    if any(not isinstance(p, dict) or p.get('pid') not in launch_groups for p in phases):
        raise RuntimeError('phase_custody_completed_phase_not_launched')
    if value['status'] == 'ORIGINAL_DRIVER_COMPLETED' and (len(phases) != 3 or len(launches) != 3):
        raise RuntimeError('phase_custody_successful_driver_not_three_original_phases')
    return set(recorded)
