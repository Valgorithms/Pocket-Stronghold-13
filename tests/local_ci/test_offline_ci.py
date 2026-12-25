"""Offline checks for scripts/offline_ci.py and tools/ci/offline_suites.json."""
import importlib.util
import json
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location('offline_ci', ROOT / 'scripts/offline_ci.py')
offline_ci = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(offline_ci)


class OfflineSuiteTests(unittest.TestCase):
    def test_every_pull_request_job_is_covered_or_hosted_only(self):
        data = offline_ci.load(ROOT)
        workflows = offline_ci.pr_workflows(ROOT)
        errors = offline_ci.coverage_errors(data, workflows)
        self.assertEqual(errors, [], '\n'.join(errors))

    def test_path_selection_matches_ps13_layout(self):
        data = offline_ci.load(ROOT)
        workflows = offline_ci.pr_workflows(ROOT)

        def ids(paths):
            return {s['id'] for s in offline_ci.select(data, paths, workflows)}

        self.assertEqual(ids(['site/index.html']), {'pages'})
        self.assertEqual(ids(['docs/notes.md']), set())
        self.assertIn('pages', ids(['wiki/src/intro.md']))
        self.assertNotIn('dm-compile', ids(['wiki/src/intro.md']))
        self.assertIn('linters', ids(['dwarfs/code/modules/fortress/stockpiles.dm']))
        self.assertIn('dm-compile', ids(['dwarfs/code/modules/fortress/stockpiles.dm']))
        self.assertNotIn('tgui', ids(['dwarfs/code/modules/fortress/stockpiles.dm']))
        self.assertIn('tgui', ids(['tgui/packages/tgui/index.tsx']))
        self.assertIn('storeys', ids(['_maps/map_files/Fortress/fortress.dmm']))
        self.assertIn('local-ci', ids(['tools/ci/offline_suites.json']))
        self.assertIn('local-ci', ids(['.github/workflows/ci_suite.yml']))
        self.assertIn('tgui', ids(['.github/workflows/ci_suite.yml']))
        self.assertIn('dm-compile', ids(['core']))

    def test_workflow_parser_handles_inline_and_block_triggers(self):
        inline = "on: [push, pull_request]\njobs:\n  build:\n    runs-on: ubuntu-latest\n"
        self.assertEqual(offline_ci.pr_trigger(inline), (True, None))
        self.assertEqual(offline_ci.job_names(inline), ['build'])

        block = (
            "on:\n"
            "  pull_request:\n"
            "    paths:\n"
            "      - 'site/**'\n"
            "      - 'wiki/**'\n"
            "jobs:\n"
            "  a:\n"
            "    runs-on: ubuntu-latest\n"
            "  b:\n"
            "    runs-on: ubuntu-latest\n"
        )
        self.assertEqual(offline_ci.pr_trigger(block), (True, ['site/**', 'wiki/**']))
        self.assertEqual(offline_ci.job_names(block), ['a', 'b'])

        block_same_indent = (
            "on:\n"
            "  pull_request:\n"
            "    paths:\n"
            "    - 'site/**'\n"
            "    - 'wiki/**'\n"
            "jobs:\n"
            "  build:\n"
            "    runs-on: ubuntu-latest\n"
        )
        self.assertEqual(offline_ci.pr_trigger(block_same_indent), (True, ['site/**', 'wiki/**']))

        call_only = "on:\n  workflow_call:\njobs:\n  check:\n    runs-on: ubuntu-latest\n"
        self.assertEqual(offline_ci.pr_trigger(call_only), (False, None))

    def test_path_negation_rules(self):
        patterns = ['**', '!docs/**', '!*.md']
        self.assertFalse(offline_ci.path_matches('docs/local-ci-attestation.md', patterns))
        self.assertFalse(offline_ci.path_matches('README.md', patterns))
        self.assertTrue(offline_ci.path_matches('dwarfs/code/test.dm', patterns))
        self.assertTrue(offline_ci.path_matches('tools/ci/check_grep.sh', patterns))

    def test_base_placeholder_and_command_env_expansion(self):
        with tempfile.TemporaryDirectory() as tmp, mock.patch.object(offline_ci, 'sparse_checkout', return_value=False):
            script = 'import os; print(os.environ["MY_BASE"], os.environ["MY_TMP"])'
            suite = dict(
                id='env-test',
                full_tree=False,
                needs=['python'],
                commands=[dict(run=['{python}', '-c', script, '{base}'], env={'MY_BASE': '{base}', 'MY_TMP': '{tmp}'})],
            )
            skipped = offline_ci.run_suite(suite, Path(tmp), timeout=60, base=None)
            self.assertEqual(skipped['status'], 'partial')
            passed = offline_ci.run_suite(suite, Path(tmp), timeout=60, base='a' * 40)
            self.assertEqual(passed['status'], 'passed')
            output = Path(passed['commands'][0]['log']).read_text(encoding='utf-8')
            self.assertIn('a' * 40, output)
            self.assertIn('env-test', output)

    def test_format_summary_emits_report_marker_and_json(self):
        result = dict(
            kind='offline-ci',
            status='passed',
            head='a' * 40,
            tree='b' * 40,
            platform='Windows 11',
            counts={'passed': 1, 'partial': 0, 'skipped': 0, 'failed': 0},
            suites=[{'id': 'pages', 'status': 'passed', 'os': 'windows'}],
        )
        summary = offline_ci.format_summary(result)
        self.assertIn(offline_ci.REPORT_MARKER, summary)
        raw_json = summary.split('```json\n', 1)[1].split('\n```', 1)[0]
        payload = json.loads(raw_json)
        self.assertEqual(payload['schema'], 1)
        self.assertEqual(payload['head'], 'a' * 40)
        self.assertEqual(payload['tree'], 'b' * 40)
        self.assertEqual(payload['suites'][0]['id'], 'pages')

    def test_keyboard_interrupt_terminates_descendant_processes(self):
        import time
        with tempfile.TemporaryDirectory() as tmp:
            marker = Path(tmp) / 'child-wrote.txt'
            log = Path(tmp) / 'log.txt'
            child_code = f'import pathlib, time; time.sleep(1.5); pathlib.Path({str(marker)!r}).write_text("late")'
            parent_code = f'import subprocess, sys, time; subprocess.Popen([sys.executable, "-c", {child_code!r}]); time.sleep(5)'
            real_popen = offline_ci.subprocess.Popen

            class InterruptingPopen:
                def __init__(self, *args, **kwargs):
                    self._proc = real_popen(*args, **kwargs)
                    self.pid = self._proc.pid
                    self._interrupted = False

                def wait(self, timeout=None):
                    if not self._interrupted and timeout is not None:
                        self._interrupted = True
                        time.sleep(0.1)
                        raise KeyboardInterrupt()
                    return self._proc.wait(timeout=timeout)

                def poll(self):
                    return self._proc.poll()

                def kill(self):
                    return self._proc.kill()

            first = True

            def popen_factory(*args, **kwargs):
                nonlocal first
                if first:
                    first = False
                    return InterruptingPopen(*args, **kwargs)
                return real_popen(*args, **kwargs)

            with log.open('w', encoding='utf-8') as handle, mock.patch.object(offline_ci.subprocess, 'Popen', popen_factory):
                with self.assertRaises(KeyboardInterrupt):
                    offline_ci._run_with_tree_timeout([sys.executable, '-c', parent_code], tmp, handle, os.environ.copy(), 5)
                offline_ci.subprocess.run([sys.executable, '-c', 'pass'], capture_output=True, check=True)
            time.sleep(1.8)
            self.assertFalse(marker.exists(), 'descendant process kept running after KeyboardInterrupt')


if __name__ == '__main__':
    unittest.main()
