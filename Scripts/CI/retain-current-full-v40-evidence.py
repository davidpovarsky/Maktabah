#!/usr/bin/env python3
"""Private raw evidence for the exact manual same-job full-v40 workflow.

The original transfer primitives are hash-pinned and unchanged. The full-v40
identity, draft body and dedicated evidence selection are explicit and separate from
MiniApps. Failed/partial native receipts are preserved byte for byte.
"""
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import stat

import current_full_v40_hosted as current

ROOT = Path(__file__).resolve().parents[2]


def inventory(root, transport):
    # Keep the original complete artifact inventory, then include the complete
    # dedicated HQ and hosted-metadata directories. DerivedData, SDK archives,
    # expanded distributions and general caches remain outside this selection.
    # The small per-job staging receipt and authenticated mirror observations
    # are referenced by the original HQ route proof and must survive too.
    result = transport.inventory(root)
    roots = (root / 'build/hq-stage2', root / 'build/original-editor-hosted-metadata')

    def add(path, allowed):
        relative = path.relative_to(root)
        current.require(not transport.credential_name(relative), 'Credential/source-control path in dedicated evidence')
        info = path.lstat()
        row = {'path': relative.as_posix(), 'mode': stat.S_IMODE(info.st_mode),
               'mtime_ns': info.st_mtime_ns, 'inode': info.st_ino}
        current.require(not row['mode'] & ~0o777, 'Privileged dedicated evidence mode')
        if stat.S_ISLNK(info.st_mode):
            target = os.readlink(path)
            current.require(not Path(target).is_absolute() and path.resolve(strict=True).is_relative_to(allowed),
                            'Dedicated evidence link leaves its exact evidence root')
            row.update(kind='symlink', target=target)
        elif stat.S_ISREG(info.st_mode):
            current.require(path.resolve() == path, 'Dedicated evidence has an aliased parent')
            row.update(kind='file', bytes=info.st_size, sha256=transport.digest(path))
        elif stat.S_ISDIR(info.st_mode):
            current.require(path.resolve() == path, 'Dedicated directory has an aliased parent')
            row.update(kind='directory')
        else:
            raise RuntimeError('Special dedicated evidence file is not admissible')
        name = relative.as_posix()
        current.require(name not in result or result[name] == row, 'Original/dedicated inventory records differ')
        result[name] = row
        if row['kind'] == 'directory':
            for child in sorted(path.iterdir()): add(child, allowed)

    for selected in roots:
        if selected.exists() or selected.is_symlink():
            current.require(selected.is_dir() and not selected.is_symlink() and selected.resolve() == selected,
                            'Dedicated evidence root is aliased')
            add(selected, selected)
    return result


def create_draft(api, context, tag, transport):
    endpoint = 'repos/' + current.REPOSITORY
    current.require(not any(row.get('tag_name') == tag for row in api.paged(endpoint + '/releases')),
                    'This source/run/attempt draft already exists; never replace it')
    current.require(api.request(endpoint + '/commits/' + context['source_sha']).get('sha') == context['source_sha'],
                    'The exact full-v40 workflow source is not published')
    release = api.request(endpoint + '/releases', 'POST', {
        'tag_name': tag, 'target_commitish': context['source_sha'], 'name': tag,
        'draft': True, 'prerelease': False, 'generate_release_notes': False,
        'body': 'Private original full-v40 same-job evidence. Original partial or failed outcomes remain unchanged; retention grants no native or Release acceptance.'})
    transport.release_guard(release, context, tag)
    current.require(sum(row.get('tag_name') == tag for row in api.paged(endpoint + '/releases')) == 1,
                    'Concurrent draft creation is ambiguous')
    return release['id']


def terminal_files(root):
    choices = {
        'prepare': root / current.OUT / 'PREPARE.json',
        'orchestration': root / current.OUT / 'RESULT.json',
        'build': root / 'build/hq-stage2/result.json',
        'ui': root / 'build/artifacts/reader-full-v40-ui-observation/result.json',
        'natural-gate': root / 'build/artifacts/reader-full-v40-ui-observation/v40-natural-inspector-final-gate.json',
    }
    installs = list((root / 'build/artifacts').glob('native-v40-integrated-*/RESULT.json'))
    current.require(len(installs) <= 1, 'Fresh one-job retention found multiple installer results')
    if installs: choices['install'] = installs[0]
    return {name: path for name, path in choices.items() if path.exists() or path.is_symlink()}


def require_drained(root):
    # No command result is rewritten or silently accepted. A subprocess that
    # returned nonzero can still have a stable, useful evidence closure.
    for path in sorted((root / current.OUT).glob('*-command.json')):
        current.record(path)
        value = json.loads(path.read_bytes())
        current.require(value.get('owned_cleanup', {}).get('status') == 'OWNED_GROUPS_DRAINED',
                        'A recorded original child group has not been drained')


def retain(root, environment, context, run, jobs, event, transport, api):
    require_drained(root)
    tag = ('otzaria-full-v40-' + context['source_sha'][:12] + '-run' + str(context['run_id'])
           + '-a' + str(context['run_attempt']))
    directory = root / 'build/private-full-v40-retention' / tag
    current.require(not directory.exists() and not directory.is_symlink()
                    and directory.resolve(strict=False) == directory, 'Private retention workspace must be fresh')
    entries = inventory(root, transport)
    directory.mkdir(parents=True)
    source = directory / 'SOURCE_INPUTS.json'
    current.write_new(source, {'context': context, 'observed_run': run, 'observed_jobs': jobs, 'files': entries})
    publisher = parts = None
    try:
        release_id = create_draft(api, context, tag, transport)
        publisher = transport.Publisher(api, context, tag, release_id)
        current.write_new(directory / 'DRAFT.json', publisher.current())
        # Small original terminal receipts and the exact inventory become durable
        # before the potentially large raw closure. They confer no acceptance.
        source_asset = publisher.publish(source, tag + '-SOURCE_INPUTS.json')
        terminals = {}
        for name, path in terminal_files(root).items():
            relative = path.relative_to(root).as_posix()
            observed = current.record(path)
            current.require(relative in entries and entries[relative]['kind'] == 'file'
                            and all(entries[relative][key] == observed[key] for key in ('bytes', 'sha256')),
                            'Original terminal receipt differs from the actual raw inventory')
            terminals[name] = {'path': relative, 'original': observed,
                               'retained': publisher.publish(path, tag + '-' + name + '.json')}
        parts = transport.Parts(directory, tag, publisher)
        transport.archive(root, entries, parts)
        current.require(inventory(root, transport) == entries, 'Observed original evidence changed during private retention')
        final_run, final_jobs = current.observe(api, environment)
        current.require(current.identity(root, environment, event, final_run, final_jobs) == context,
                        'Actual full-v40 source/job identity changed during retention')
        publisher.current()
        closure = {'schema': 'otzaria.private-full-v40-evidence/1',
            'status': 'EXACT_OBSERVED_FILES_PRIVATELY_RETAINED', 'at_utc': datetime.now(timezone.utc).isoformat(),
            'producer_kind': 'github-actions', 'artifact_kind': 'private-release-asset', **context,
            'authenticated_run_before': run, 'authenticated_run_after': final_run,
            'authenticated_jobs_before': jobs, 'authenticated_jobs_after': final_jobs,
            'release_id': release_id, 'tag_name': tag, 'target_commitish': context['source_sha'],
            'draft': True, 'published_at': None, 'archive_format': 'tar.gz.split',
            'parts': parts.parts, 'compressed_bytes': parts.position, 'compressed_sha256': parts.hash.hexdigest(),
            'files': entries, 'regular_files': sum(row['kind'] == 'file' for row in entries.values()),
            'uncompressed_bytes': sum(row.get('bytes', 0) for row in entries.values()),
            'source_inventory': source_asset, 'original_terminal_receipts': terminals,
            'selection': ['Complete build/artifacts', 'Complete build/hq-stage2 including nested SDK/transport evidence',
                          'Complete build/original-editor-hosted-metadata including authenticated per-job mirror/staging receipts'],
            'original_outcomes_modified': False, 'native_acceptance_inferred': False,
            'full_release_acceptance_inferred': False, 'simulator_state_archived': False}
        index = directory / (tag + '-INDEX.json')
        current.write_new(index, closure)
        proof = publisher.publish(index, index.name)
        publisher.current()
        receipt = {'schema': 'otzaria.private-full-v40-retention/1',
            'status': 'PRIVATE_RETENTION_COMPLETE_NO_ACCEPTANCE_INFERRED', **context,
            'release_id': release_id, 'draft': True, 'index': proof, 'parts': parts.parts,
            'source_inventory': source_asset, 'original_terminal_receipts': terminals,
            'original_output_files_deleted': 0, 'original_outcomes_modified': False,
            'native_acceptance_inferred': False, 'full_release_acceptance_inferred': False}
        current.write_new(directory / 'RETENTION.json', receipt)
        return receipt
    except BaseException as error:
        failure = {'schema': 'otzaria.private-full-v40-retention-failure/1',
                   'status': 'PRIVATE_RETENTION_INCOMPLETE', 'error_type': type(error).__name__,
                   'context': context, 'completed_parts': [] if parts is None else parts.parts,
                   'original_output_files_deleted': 0, 'original_outcomes_modified': False,
                   'native_acceptance_inferred': False}
        current.write_new(directory / 'RETENTION_FAILED.json', failure)
        # Never rerun archive/upload as an automatic second attempt. Existing
        # authenticated parts and early terminal assets remain on the draft.
        raise


def main():
    context, run, jobs, event, transport, api = current.authenticated(ROOT, os.environ)
    receipt = retain(ROOT, os.environ, context, run, jobs, event, transport, api)
    print(json.dumps({'status': receipt['status'], 'release_id': receipt['release_id'],
                      'index_asset_id': receipt['index']['asset']['id'], 'parts': len(receipt['parts'])}))
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
