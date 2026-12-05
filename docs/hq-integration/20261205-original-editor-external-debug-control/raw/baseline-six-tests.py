"""Explicit Debug-controller transport faults; synthetic metadata, no SDK or native acceptance."""
import copy
import unittest

import test_original_editor_archived_application_admission as archived
import test_original_editor_local_admission as fixture


class DebugControllerAdmissionControls(unittest.TestCase):
    setUp = archived.ArchivedComponentControls.setUp
    seal_observation = archived.ArchivedComponentControls.seal_observation
    write = fixture.LocalSDKMetadataControls.write
    validate = archived.ArchivedComponentControls.validate
    release = archived.ArchivedComponentControls.release
    validate_release = archived.ArchivedComponentControls.validate_release

    def test_legacy_local_debug_remains_accepted_without_external_control(self):
        fixture.LocalSDKMetadataControls.setUp(self)
        proof = self.validate()
        self.assertEqual(proof['producer_kind'], 'local-mac')
        self.assertFalse(proof['native_stageb_qualified'])

    def test_external_controller_sha_without_observation_is_rejected(self):
        self.qualification['control_sha'] = 'b' * 40
        with self.assertRaises(RuntimeError):
            self.validate()

    def test_external_observation_without_explicit_binding_is_rejected(self):
        self.qualification['execution_control'] = {'schema': 'UNREVIEWED_EXTERNAL_CONTROLLER'}
        with self.assertRaises(RuntimeError):
            self.validate()

    def test_debug_config_cannot_silently_ignore_an_external_control_sha(self):
        self.config['control_sha'] = 'b' * 40
        with self.assertRaises(RuntimeError):
            self.validate()

    def test_debug_config_cannot_silently_ignore_transport_observation(self):
        self.config['debug_execution_control'] = {'schema': 'UNREVIEWED_EXTERNAL_CONTROLLER'}
        with self.assertRaises(RuntimeError):
            self.validate()

    def test_release_cannot_silently_ignore_foreign_debug_control(self):
        self.release()
        self.config['debug_execution_control'] = {'schema': 'UNREVIEWED_EXTERNAL_CONTROLLER'}
        with self.assertRaises(RuntimeError):
            self.validate_release()


if __name__ == '__main__':
    unittest.main()
