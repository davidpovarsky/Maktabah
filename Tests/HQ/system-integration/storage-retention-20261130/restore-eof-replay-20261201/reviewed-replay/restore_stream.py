"""Narrow restore-only EOF drain; original stream_control.py remains unchanged."""
import hashlib
import pathlib
import subprocess
import threading
import time

from stream_control import (IN_FLIGHT_FLOOR, OPERATION_SECONDS, free_bytes, now,
                            save_json, stop, tool_environment)


def restore_stream(output, name, producer_argv, consumer_argv, expected_stream, seconds=OPERATION_SECONDS):
    """Restore only: preserve full producer EOF after the extractor closes input.

    A closed extractor pipe is not success. Both original children must exit zero,
    every producer byte must be counted/hashed, and the stream must equal the
    already uploaded/readback-verified object before this operation can pass.
    Native content and metadata qualification remains the caller's next gate.
    """
    if name != 'RESTORE' or consumer_argv is None:
        raise RuntimeError('restoration specialization requires an extractor')
    if (set(expected_stream) != {'bytes', 'sha256'} or
            not isinstance(expected_stream['bytes'], int) or expected_stream['bytes'] <= 0 or
            not isinstance(expected_stream['sha256'], str) or len(expected_stream['sha256']) != 64):
        raise RuntimeError('exact previously verified input stream required')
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
            input_eof = False
            extractor_closed = False
            bytes_after_observed_close = 0
            try:
                with producer.stdout:
                    while True:
                        block = producer.stdout.read(64 * 1024)
                        if not block:
                            input_eof = True
                            break
                        h.update(block)
                        count += len(block)
                        if extractor_closed:
                            bytes_after_observed_close += len(block)
                        else:
                            try:
                                consumer.stdin.write(block)
                            except BrokenPipeError:
                                # The archive format may end before the producer
                                # pipe. Keep draining; exit codes and full hash
                                # remain independent mandatory gates below.
                                extractor_closed = True
                                pump_result['extractorInputClosed'] = {
                                    'operation': 'write', 'observedAtInputBytes': count}
                try:
                    consumer.stdin.close()
                except BrokenPipeError:
                    extractor_closed = True
                    pump_result.setdefault('extractorInputClosed', {
                        'operation': 'close', 'observedAtInputBytes': count})
            except BaseException as error:
                pump_result['error'] = {'type': type(error).__name__, 'message': str(error)}
            finally:
                pump_result.update({'eof': input_eof, 'bytes': count, 'sha256': h.hexdigest(),
                    'bytesReadAfterObservedExtractorClose': bytes_after_observed_close})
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
        if {'bytes': pump_result['bytes'], 'sha256': pump_result['sha256']} != expected_stream:
            raise RuntimeError('complete restore input differs from verified archive bytes')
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
