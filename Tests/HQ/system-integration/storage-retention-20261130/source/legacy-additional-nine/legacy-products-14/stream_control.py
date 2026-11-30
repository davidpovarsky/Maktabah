"""Bounded original-tool process ownership; no remote credential handling."""
import datetime
import hashlib
import json
import os
import pathlib
import signal
import subprocess
import threading
import time

IN_FLIGHT_FLOOR = 512 * 1024 * 1024
OPERATION_SECONDS = 900


def now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()


def save_json(path, value, replace=False):
    path = pathlib.Path(path)
    payload = (json.dumps(value, sort_keys=True, indent=2, ensure_ascii=True) + '\n').encode()
    destination = path.with_suffix(path.suffix + '.tmp') if replace else path
    with destination.open('xb') as out:
        out.write(payload)
        out.flush()
        os.fsync(out.fileno())
    if replace:
        os.replace(destination, path)
    directory = os.open(path.parent, os.O_RDONLY)
    try:
        os.fsync(directory)
    finally:
        os.close(directory)
    return hashlib.sha256(payload).hexdigest()


def free_bytes():
    result = subprocess.run(['/bin/df', '-k', '/System/Volumes/Data'], capture_output=True,
        text=True, check=True, timeout=10)
    return int(result.stdout.splitlines()[-1].split()[3]) * 1024


def tool_environment():
    env = os.environ.copy()
    # Constrain this owned child only. Native macOS metadata must be enabled.
    for key in ('COPYFILE_DISABLE', 'COPY_EXTENDED_ATTRIBUTES_DISABLE', 'TAR_OPTIONS',
                'TAR_READER_OPTIONS', 'TAR_WRITER_OPTIONS'):
        env.pop(key, None)
    env['LC_ALL'] = 'C'
    return env


def stop(children):
    def alive(group):
        try:
            os.killpg(group, 0)
            return True
        except ProcessLookupError:
            return False
    groups = [child.pid for child in children]
    # These are the distinct sessions/groups created by this controller. A
    # leader exiting does not release descendants that still own pipe ends.
    for child in children:
        try:
            os.killpg(child.pid, signal.SIGTERM)
        except ProcessLookupError:
            pass
    deadline = time.monotonic() + 10
    while any(alive(group) for group in groups) and time.monotonic() < deadline:
        for child in children:
            child.poll()
        time.sleep(0.1)
    for child in children:
        try:
            os.killpg(child.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
    unjoined = []
    for child in children:
        try:
            child.wait(timeout=5)
        except subprocess.TimeoutExpired:
            unjoined.append(child.pid)
    deadline = time.monotonic() + 5
    while any(alive(group) for group in groups) and time.monotonic() < deadline:
        time.sleep(0.1)
    return {'ownedGroups': groups, 'remainingGroups': [group for group in groups if alive(group)],
        'unjoinedChildPIDs': unjoined}


def run(output, name, argv, seconds=OPERATION_SECONDS, floor=IN_FLIGHT_FLOOR, allow_failure=False):
    output = pathlib.Path(output)
    record = {'schemaVersion': 1, 'startedAt': now(), 'argv': argv, 'seconds': seconds,
        'freeBeforeBytes': free_bytes(), 'state': 'RUNNING'}
    record_path = output / (name + '.json')
    save_json(record_path, record)
    child = None
    try:
        if record['freeBeforeBytes'] < floor:
            raise RuntimeError('available space is below the required floor before launch')
        with (output / (name + '.stdout')).open('xb') as stdout, (output / (name + '.stderr')).open('xb') as stderr:
            child = subprocess.Popen(argv, stdout=stdout, stderr=stderr, start_new_session=True,
                env=tool_environment())
            record['pid'] = child.pid
            save_json(record_path, record, replace=True)
            until = time.monotonic() + seconds
            while child.poll() is None:
                if time.monotonic() >= until:
                    raise TimeoutError('owned operation exceeded its recorded allowance')
                if free_bytes() < floor:
                    raise RuntimeError('available space crossed the monitored 512MiB floor')
                time.sleep(1)
            record['exitCode'] = child.returncode
            if child.returncode and not allow_failure:
                raise RuntimeError('original tool failed; see retained command logs')
            record['state'] = 'PASS' if child.returncode == 0 else 'OBSERVED_FAILURE'
        return record
    except BaseException as error:
        record['state'] = 'FAILED'
        record['error'] = {'type': type(error).__name__, 'message': str(error)}
        if child is not None:
            record['cleanup'] = stop([child])
        raise
    finally:
        record['finishedAt'] = now()
        record['freeAfterBytes'] = free_bytes()
        save_json(record_path, record, replace=True)


def stream(output, name, producer_argv, consumer_argv=None, seconds=OPERATION_SECONDS):
    """Native producer -> counted/hashed bounded pipe -> native consumer.

    Read-back has no consumer and stores no archive. Every child is in its own
    owned process group. Failure kills/joins only those groups before returning.
    """
    output = pathlib.Path(output)
    record_path = output / (name + '.json')
    record = {'schemaVersion': 1, 'startedAt': now(), 'producer': producer_argv,
        'consumer': consumer_argv, 'seconds': seconds, 'state': 'RUNNING',
        'freeBeforeBytes': free_bytes()}
    save_json(record_path, record)
    children = []
    handles = []
    thread = None
    pump_result = {}
    finished = threading.Event()
    try:
        if record['freeBeforeBytes'] < IN_FLIGHT_FLOOR:
            raise RuntimeError('available space is below the required floor before launch')
        producer_error = (output / (name + '.producer.stderr')).open('xb')
        handles.append(producer_error)
        producer = subprocess.Popen(producer_argv, stdout=subprocess.PIPE, stderr=producer_error,
            start_new_session=True, env=tool_environment())
        children.append(producer)
        consumer = None
        if consumer_argv is not None:
            consumer_output = (output / (name + '.consumer.stdout')).open('xb')
            consumer_error = (output / (name + '.consumer.stderr')).open('xb')
            handles.extend([consumer_output, consumer_error])
            consumer = subprocess.Popen(consumer_argv, stdin=subprocess.PIPE, stdout=consumer_output,
                stderr=consumer_error, start_new_session=True, env=tool_environment())
            children.append(consumer)

        def pump():
            h = hashlib.sha256()
            count = 0
            try:
                with producer.stdout:
                    while True:
                        block = producer.stdout.read(64 * 1024)
                        if not block:
                            break
                        h.update(block)
                        count += len(block)
                        if consumer is not None:
                            consumer.stdin.write(block)
                if consumer is not None:
                    consumer.stdin.close()
                pump_result.update({'eof': True, 'bytes': count, 'sha256': h.hexdigest()})
            except BaseException as error:
                pump_result['error'] = {'type': type(error).__name__, 'message': str(error)}
            finally:
                finished.set()

        thread = threading.Thread(target=pump, name='owned-archive-stream', daemon=True)
        thread.start()
        record['ownedPIDs'] = [child.pid for child in children]
        save_json(record_path, record, replace=True)
        until = time.monotonic() + seconds
        while not finished.is_set() or any(child.poll() is None for child in children):
            if time.monotonic() >= until:
                raise TimeoutError('owned archive stream exceeded its recorded allowance')
            if free_bytes() < IN_FLIGHT_FLOOR:
                raise RuntimeError('available space crossed the monitored 512MiB floor')
            if pump_result.get('error'):
                raise RuntimeError('owned archive pipe failed')
            if any(child.poll() not in (None, 0) for child in children):
                raise RuntimeError('original archive producer or consumer failed')
            time.sleep(0.5)
        thread.join(timeout=10)
        if thread.is_alive() or not pump_result.get('eof') or pump_result.get('error'):
            raise RuntimeError('archive pipe did not settle with a verified EOF')
        record['exitCodes'] = [child.wait(timeout=5) for child in children]
        if record['exitCodes'] != [0] * len(children):
            raise RuntimeError('original archive producer or consumer failed')
        if pump_result['bytes'] <= 0:
            raise RuntimeError('empty archive stream is not a successful backup')
        record.update({'state': 'PASS', **pump_result})
        return {'bytes': pump_result['bytes'], 'sha256': pump_result['sha256']}
    except BaseException as error:
        record['state'] = 'FAILED'
        record['error'] = {'type': type(error).__name__, 'message': str(error)}
        record['cleanup'] = stop(children)
        if thread is not None:
            thread.join(timeout=10)
            record['pumpJoinedAfterCancellation'] = not thread.is_alive()
        raise
    finally:
        if thread is None or not thread.is_alive():
            for child in children:
                for pipe in (child.stdin, child.stdout):
                    if pipe is not None and not pipe.closed:
                        try:
                            pipe.close()
                        except BrokenPipeError:
                            pass
        else:
            record['unsettledPump'] = True  # Failure only; never qualifies retirement.
        record['exitCodes'] = [child.poll() for child in children]
        for handle in handles:
            handle.close()
        record['finishedAt'] = now()
        record['freeAfterBytes'] = free_bytes()
        record['pump'] = pump_result
        save_json(record_path, record, replace=True)
