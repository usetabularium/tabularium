#!/usr/bin/env python3
"""Self-test of real_tools_check.py's --fuller set-up with every tool stubbed: no ImageMagick, no
tesseract, no Ollama, no model. Synthetic invented people only, in throwaway folders.

The real check runs by hand before a release (contributing/releases.md); these tests hold the parts of its
set-up that a change elsewhere can break without any tool present.

  python3 tools/private-mode/test_real_tools_check.py
"""
import os
import sys
import tempfile
import unittest
from unittest import mock

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import identity                   # noqa: E402
import real_tools_check as C      # noqa: E402


class _Done:
    returncode = 0
    stdout = stderr = ''


def _has_identity_file(pdir):
    return any(n.endswith(identity.IDENTITY_NAME) for n in os.listdir(pdir))


class FullerSetUp(unittest.TestCase):
    def setUp(self):
        self.root = tempfile.mkdtemp(prefix='test-real-tools-')
        self.calls = []

        def run(cmd, env=None):
            self.calls.append(list(cmd))
            return _Done()
        self.patches = [mock.patch.object(C, '_run', run), mock.patch.object(C, '_page_png', lambda *a, **k: None)]
        for p in self.patches:
            p.start()

    def tearDown(self):
        for p in self.patches:
            p.stop()

    def test_control_person_has_no_identity_file(self):
        # the pipeline refuses a person without the marker whose identity file is still there
        pdir = C._fuller_person(os.path.join(self.root, 'off'), False)
        self.assertFalse(_has_identity_file(pdir))

    def test_private_person_has_identity_file(self):
        pdir = C._fuller_person(os.path.join(self.root, 'on'), True)
        self.assertTrue(_has_identity_file(pdir))

    def test_only_the_control_passes_the_date_of_birth(self):
        # a care folder's run reads it from the person's identity file and refuses --dob; the control's tray is
        # outside any care folder, where --dob is how a development tree passes it
        for private in (True, False):
            self.calls.clear()
            with self.assertRaises(C.Setup):      # the stub writes no run log
                C._fuller_run(os.path.join(self.root, str(private)), private)
            run = [c for c in self.calls if '--run-broken' in c][0]
            self.assertEqual('--dob' in run, not private)
            self.assertEqual(os.sep + 'patients' + os.sep in run[run.index('--inbox') + 1], private)

    def test_pipeline_runs_without_isolated_mode(self):
        # care runs redact_ids.py without -I; setup installs Pillow in the user site, which -I hides
        with self.assertRaises(C.Setup):          # the stub writes no run log
            C._fuller_run(os.path.join(self.root, 'on'), True)
        pipeline = [c for c in self.calls if '--run-broken' in c]
        self.assertEqual(len(pipeline), 1)
        self.assertEqual(pipeline[0][0], sys.executable)
        self.assertNotIn('-I', pipeline[0][:pipeline[0].index('--run-broken')])


class FullerVerdict(unittest.TestCase):
    """main_fuller's verdict with the runs and the pixel reads stubbed: every part of a detail is checked, and each
    control must give a real page."""
    GOOD_TEXT = 'Karta Zalecenia %s 500 mg' % C.FULLER_DRUG

    def verdict(self, dark=lambda png, geom: True, runs=None):
        good_doc = {'doc': 'd', 'notes': ['FULLER_MASKING'], 'pages': [], 'manifest': {'masking_model': 'm'}}
        runs = runs or {
            'on': (10, good_doc, self.GOOD_TEXT),
            'off': (10, {'doc': 'd'}, 'Pacjent %s %s' % C.FULLER_NAME),
            'no-inference': (10, {'doc': 'd', 'pages': []}, 'syn %s %s' % C.FULLER_OTHER)}
        client = mock.Mock(model='m')
        sys.modules.pop('fuller_masking', None)
        with mock.patch.dict(sys.modules, {'fuller_masking': mock.Mock(preflight=lambda: client, Unavailable=OSError)}), \
                mock.patch.object(C, '_fuller_run', lambda root, private, brk='none': runs[os.path.basename(root)]), \
                mock.patch.object(C, '_fuller_boxes', lambda: {'name': [(1, 1, 5, 5), (10, 1, 5, 5)],
                                                               'phone': [(1, 9, 5, 5)],
                                                               'other': [(1, 30, 5, 5), (10, 30, 5, 5)]}), \
                mock.patch.object(C, '_number_box', lambda: (20, 20, 5, 5)), \
                mock.patch.object(C, '_dark', dark), \
                mock.patch('builtins.print') as p:
            code = C.main_fuller()
        return code, [c.args[0] for c in p.call_args_list]

    def test_all_good_passes(self):
        code, lines = self.verdict()
        self.assertEqual(code, C.EXIT_OK, lines)

    def test_a_given_name_left_visible_fails(self):
        # the old check read only the surname
        code, lines = self.verdict(dark=lambda png, geom: geom != C._in_box((1, 1, 5, 5), 1))
        self.assertEqual(code, C.EXIT_CHECK_FAILED)
        self.assertIn('FAIL NAME_HIDDEN', lines)

    def test_a_phone_group_left_visible_fails(self):
        code, lines = self.verdict(dark=lambda png, geom: geom != C._in_box((1, 9, 5, 5), 1))
        self.assertIn('FAIL PHONE_HIDDEN', lines)

    def test_a_model_only_given_name_left_visible_fails(self):
        # the model-only person's surname hidden but the given name readable: inference did not do its whole job
        code, lines = self.verdict(dark=lambda png, geom: geom != C._in_box((1, 30, 5, 5), 1))
        self.assertIn('FAIL MODEL_USED', lines)

    def test_an_empty_reply_control_with_a_broken_run_or_half_a_name_is_not_a_catch(self):
        good_doc = {'doc': 'd', 'notes': ['FULLER_MASKING'], 'pages': [], 'manifest': {'masking_model': 'm'}}
        on, off = (10, good_doc, self.GOOD_TEXT), (10, {'doc': 'd'}, 'Pacjent %s %s' % C.FULLER_NAME)
        for empty in ((64, {'doc': 'd', 'pages': []}, 'syn %s %s' % C.FULLER_OTHER),
                      (10, {'doc': 'd', 'pages': [{'flags': ['MODEL_REPLY_UNREADABLE']}]}, 'syn %s %s' % C.FULLER_OTHER),
                      (10, {'doc': 'd', 'pages': []}, 'syn %s' % C.FULLER_OTHER[1])):
            with self.subTest(empty=empty[0]):
                code, lines = self.verdict(runs={'on': on, 'off': off, 'no-inference': empty})
                self.assertIn('MISSED no-inference', lines)

    def test_controls_must_give_a_real_page(self):
        good_doc = {'doc': 'd', 'notes': ['FULLER_MASKING'], 'pages': [], 'manifest': {'masking_model': 'm'}}
        on = (10, good_doc, self.GOOD_TEXT)
        # the off control's pipeline error, and an unreadable empty-reply page, are not catches
        code, lines = self.verdict(runs={
            'on': on, 'off': (64, {'doc': 'd'}, 'Pacjent %s %s' % C.FULLER_NAME),
            'no-inference': (10, {'doc': 'd', 'pages': [{'flags': ['MODEL_REPLY_UNREADABLE']}]}, '')})
        self.assertEqual(code, C.EXIT_CONTROL, lines)
        self.assertIn('MISSED no-private-mode', lines)
        self.assertIn('MISSED no-inference', lines)


if __name__ == '__main__':
    unittest.main()
