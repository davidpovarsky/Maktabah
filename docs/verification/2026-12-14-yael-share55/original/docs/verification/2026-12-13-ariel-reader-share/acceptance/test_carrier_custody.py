"""Local Python carrier regressions with synthetic process tables, not Mac tests."""
import datetime
import json
from pathlib import Path
import tempfile
import unittest
from process_custody import ProcessCustody, closure_observation, parse_processes, require_phase_custody
import independent_closure as closure
import phase_driver as phase


def row(pid, ppid, pgid, birth='original'):
    return {'pid': pid, 'ppid': ppid, 'pgid': pgid, 'birth': birth, 'rss': 1024, 'comm': 'fixture-process'}


class CustodyTests(unittest.TestCase):
    def setUp(self):
        self.controller = row(100, 50, 50)
        self.custody = ProcessCustody(self.controller)

    def observe(self, *others):
        return self.custody.observe([self.controller, *others])

    def test_transitive_descendants_and_private_groups(self):
        owned, ambiguous = self.observe(row(101, 100, 101), row(102, 101, 102), row(103, 102, 102))
        self.assertEqual({r['pid'] for r in owned}, {100, 101, 102, 103})
        self.assertEqual(self.custody.groups, {101, 102})
        self.assertEqual(ambiguous, [])

    def test_live_remembered_birth_anchors_reparented_group(self):
        self.observe(row(101, 100, 101), row(102, 101, 101))
        owned, ambiguous = self.observe(row(102, 1, 101), row(103, 1, 101))
        self.assertEqual({r['pid'] for r in owned}, {100, 102, 103})
        self.assertEqual(ambiguous, [])

    def test_unobserved_orphan_is_not_adopted_from_recorded_group(self):
        self.observe(row(101, 100, 101))
        orphan = row(102, 1, 101)
        owned, ambiguous = self.observe(orphan)
        self.assertEqual({r['pid'] for r in owned}, {100})
        self.assertEqual(ambiguous, [orphan])
        self.assertNotIn((102, 'original'), self.custody.seen)

    def test_reused_group_leader_is_not_adopted(self):
        self.observe(row(101, 100, 101))
        reused = row(101, 1, 101, 'new-birth')
        owned, ambiguous = self.observe(reused)
        self.assertEqual({r['pid'] for r in owned}, {100})
        self.assertEqual(ambiguous, [reused])

    def test_shared_controller_group_does_not_grant_foreign_custody(self):
        owned, ambiguous = self.observe(row(101, 100, 50), row(800, 1, 50))
        self.assertEqual({r['pid'] for r in owned}, {100, 101})
        self.assertEqual(self.custody.groups, set())
        self.assertEqual(ambiguous, [])

    def test_reused_pid_outside_old_group_does_not_grant_custody(self):
        self.observe(row(101, 100, 101))
        owned, _ = self.observe(row(101, 1, 800, 'new-birth'))
        self.assertEqual({r['pid'] for r in owned}, {100})

    def test_missing_controller_identity_refuses_observation(self):
        with self.assertRaises(RuntimeError):
            self.custody.observe([row(100, 50, 50, 'new-birth')])

    def test_malformed_duplicate_or_incomplete_snapshot_is_not_silent(self):
        valid = '100 50 50 1 Sun Dec 13 06:00:00 2026 fixture-process\n'
        self.assertEqual(parse_processes(valid, 100)[0]['pid'], 100)
        for text, expected_pid in [(valid + 'broken\n', 100), (valid + valid, 100), (valid, 101)]:
            with self.assertRaises(RuntimeError):
                parse_processes(text, expected_pid)


class ClosureTests(unittest.TestCase):
    def observation(self, rows):
        return closure_observation(rows, 100, [row(100, 50, 50), row(101, 100, 101)], {101})

    def test_controller_even_reused_pid_blocks_receipt(self):
        observed = self.observation([row(100, 1, 800, 'new-birth')])
        with self.assertRaises(closure.ClosureRefusal):
            closure.require_closed([observed, observed])

    def test_unobserved_member_of_recorded_group_blocks_receipt(self):
        observed = self.observation([row(999, 1, 101, 'unseen')])
        with self.assertRaises(closure.ClosureRefusal):
            closure.require_closed([observed, observed])

    def test_second_observation_must_also_be_closed(self):
        closed = self.observation([])
        present = self.observation([row(101, 1, 101)])
        for observations in [[closed], [closed, present], [present, closed]]:
            with self.assertRaises(closure.ClosureRefusal):
                closure.require_closed(observations)

    def test_two_closed_observations_allow_the_later_write_boundary(self):
        closure.require_closed([self.observation([]), self.observation([])])
        self.assertFalse(closure.receipt_written)

    def test_incomplete_or_future_operator_terminal_refuses(self):
        with self.assertRaises(closure.ClosureRefusal):
            closure.require_terminal({'status': 'ENTERED'})
        result = {'status': 'COMPONENT_FAILED', 'component_execution_status': 'COMPONENT_FAILED',
                  'completed_utc': '2026-01-01T00:00:00+00:00', 'completed_within_whole_budget': True,
                  'terminal_errors': [], 'controller_pid': 100, 'controller_birth': 'original',
                  'closure1': {}, 'closure2': {}, 'seen_identities': [], 'known_process_groups': [],
                  'source_input_sha256': {}, 'source_unchanged': True, 'phase_custody_complete': True}
        closure.require_terminal(result)
        result['completed_utc'] = (datetime.datetime.now(datetime.timezone.utc) + datetime.timedelta(days=1)).isoformat()
        with self.assertRaises(closure.ClosureRefusal):
            closure.require_terminal(result)

    def test_missing_or_stale_phase_journal_cannot_prove_custody(self):
        for value in [None, {}, {'status': 'ENTERED'}]:
            with self.assertRaises(RuntimeError):
                require_phase_custody(value)

    def test_pending_or_missing_launch_group_cannot_prove_custody(self):
        value = {'status': 'ORIGINAL_DRIVER_FAILED', 'completed_utc': '2026-01-01T00:00:00+00:00',
                 'launch_pending': True, 'recorded_groups': [101],
                 'launches': [{'pid': 101, 'pgid': 101}], 'phases': []}
        with self.assertRaises(RuntimeError):
            require_phase_custody(value)
        value['launch_pending'] = False
        value['recorded_groups'] = []
        with self.assertRaises(RuntimeError):
            require_phase_custody(value)

    def test_terminal_failed_phase_with_complete_scope_can_be_closed(self):
        value = {'status': 'ORIGINAL_DRIVER_FAILED', 'completed_utc': '2026-01-01T00:00:00+00:00',
                 'launch_pending': False, 'recorded_groups': [101],
                 'launches': [{'pid': 101, 'pgid': 101}], 'phases': [{'pid': 101}]}
        self.assertEqual(require_phase_custody(value), {101})


class PhaseTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.saved = phase.ROOT, phase.records, phase.groups, phase.controller, phase.snapshot
        phase.ROOT = Path(self.temp.name)
        phase.records = {'status': 'ENTERED', 'phases': []}
        phase.groups = {101}
        phase.controller = row(100, 50, 50)

    def tearDown(self):
        phase.ROOT, phase.records, phase.groups, phase.controller, phase.snapshot = self.saved
        self.temp.cleanup()

    def test_recorded_orphan_refuses_before_a_following_phase(self):
        phase.snapshot = lambda: ([row(100, 50, 50), row(999, 1, 101)], None)
        with self.assertRaises(phase.PhaseClosureRefusal):
            phase.barrier('before_compile')
        self.assertEqual(phase.records['barriers'][-1]['remaining_recorded_groups'][0]['pid'], 999)

    def test_lost_original_controller_refuses_without_advancing(self):
        phase.snapshot = lambda: ([], None)
        with self.assertRaises(phase.PhaseClosureRefusal):
            phase.barrier('before_compile')
        self.assertFalse((phase.ROOT / 'CARRIER-PHASES.json').exists())

    def test_closed_group_can_reach_original_next_phase_boundary(self):
        phase.snapshot = lambda: ([row(100, 50, 50)], None)
        phase.barrier('before_compile')
        self.assertEqual(json.loads((phase.ROOT / 'CARRIER-PHASES.json').read_text())['recorded_groups'], [101])


if __name__ == '__main__':
    unittest.main(verbosity=2)
