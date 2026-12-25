"""Offline checks for scripts/local_ci.py: every forged, stale, or partial pass must fail open."""
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location('local_ci', ROOT / 'scripts/local_ci.py')
local_ci = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(local_ci)

HEAD, TREE, OTHER = 'a' * 40, 'b' * 40, 'c' * 40
VAL, STRANGER = 7202504, 999
VERSION = '516.1694'


def make_receipt(**changes):
    value = dict(
        schema=1,
        kind='local-ci',
        status='passed',
        head=HEAD,
        tree=TREE,
        byond=VERSION,
        platform='Windows 11',
        attester='valzargaming',
        offline=dict(
            status='passed',
            counts=dict(passed=1, partial=0, skipped=1, failed=0),
            suites=[
                dict(id='pages', status='passed', os='windows'),
                dict(id='tgui', status='skipped', os='windows'),
            ],
        ),
    )
    value.update(changes)
    return value


def published(value, creator=VAL, commenter=None, commit=HEAD, digest=None, state='success', comment_id=42):
    text = local_ci.canonical(value)
    status = dict(
        context=local_ci.CONTEXT,
        state=state,
        creator=dict(id=creator),
        description='local-ci v1 sha256=' + (digest or local_ci.sha256_text(text)),
        target_url=f'https://github.com/{local_ci.REPO}/commit/{HEAD}#commitcomment-{comment_id}',
    )
    comment = dict(
        id=comment_id,
        user=dict(id=commenter or creator),
        commit_id=commit,
        body=f'{local_ci.MARKER}\nLocal CI pass\n\n```json\n{text}\n```\n',
    )
    return [status], {comment_id: comment}


class RepositoryTests(unittest.TestCase):
    def remote(self, url):
        done = subprocess.CompletedProcess([], 0, stdout=url + '\n', stderr='')
        with mock.patch.dict(os.environ, {'GITHUB_REPOSITORY': ''}), \
                mock.patch.object(local_ci.subprocess, 'run', return_value=done):
            return local_ci._repository()

    def test_hosted_runner_names_the_repository(self):
        with mock.patch.dict(os.environ, {'GITHUB_REPOSITORY': 'Valgorithms/Pocket-Stronghold-13'}):
            self.assertEqual(local_ci._repository(), 'Valgorithms/Pocket-Stronghold-13')

    def test_forks_attest_to_their_origin(self):
        self.assertEqual(self.remote('https://github.com/someone/Pocket-Stronghold-13.git'), 'someone/Pocket-Stronghold-13')
        self.assertEqual(self.remote('git@github.com:Valgorithms/Pocket-Stronghold-13.git'), 'Valgorithms/Pocket-Stronghold-13')

    def test_unknown_origin_falls_back_to_upstream(self):
        self.assertEqual(self.remote('/srv/mirror/ps13'), 'Valgorithms/Pocket-Stronghold-13')
        self.assertEqual(self.remote(''), 'Valgorithms/Pocket-Stronghold-13')


class ControlPathTests(unittest.TestCase):
    def test_control_paths_require_hosted_ci(self):
        self.assertEqual(local_ci.control_paths(['dwarfs/code/x.dm']), [])
        self.assertEqual(local_ci.control_paths(['.github/workflows/ci_suite.yml']), ['.github/workflows/ci_suite.yml'])
        self.assertEqual(local_ci.control_paths(['scripts/local_ci.py']), ['scripts/local_ci.py'])
        self.assertEqual(local_ci.control_paths(['scripts/offline_ci.py']), ['scripts/offline_ci.py'])
        self.assertEqual(local_ci.control_paths(['tools/ci/local_attesters.json']), ['tools/ci/local_attesters.json'])

    def test_attesters_file_matches_schema_and_contains_maintainer(self):
        ids = local_ci.load_attesters(ROOT / local_ci.ATTESTERS)
        self.assertIn(VAL, ids)

    def test_byond_version_reads_dependencies_sh(self):
        ver = local_ci.load_byond_version(ROOT)
        self.assertRegex(ver, r'^\d+\.\d+$')


class SuiteVerdictTests(unittest.TestCase):
    def test_skips_matching_os_or_any_and_refuses_other_os(self):
        statuses, comments = published(make_receipt())
        v_win = local_ci.suite_verdict(suite='pages', head=HEAD, tree=TREE, statuses=statuses,
                                       get_comment=comments.get, attesters={VAL}, os_name='windows')
        self.assertTrue(v_win['skip'])
        self.assertTrue(v_win['skip_windows'])
        self.assertFalse(v_win['skip_linux'])

        v_any = local_ci.suite_verdict(suite='pages', head=HEAD, tree=TREE, statuses=statuses,
                                       get_comment=comments.get, attesters={VAL}, os_name='any')
        self.assertTrue(v_any['skip'])

        v_linux = local_ci.suite_verdict(suite='pages', head=HEAD, tree=TREE, statuses=statuses,
                                         get_comment=comments.get, attesters={VAL}, os_name='linux')
        self.assertFalse(v_linux['skip'])

    def test_refuses_untrusted_tampered_partial_or_hosted_required(self):
        cases = [
            ('stranger', published(make_receipt(), creator=STRANGER)),
            ('wrong_commenter', published(make_receipt(), creator=VAL, commenter=STRANGER)),
            ('bad_digest', published(make_receipt(), digest='0' * 64)),
            ('wrong_commit', published(make_receipt(), commit=OTHER)),
            ('failed_state', published(make_receipt(), state='failure')),
            ('hosted_required', published(make_receipt(status='hosted_required'))),
            ('partial_suite', published(make_receipt(offline=dict(
                status='passed', suites=[dict(id='pages', status='partial', os='windows')])))),
            ('missing_suite', published(make_receipt(offline=dict(
                status='passed', suites=[dict(id='local-ci', status='passed', os='windows')])))),
        ]
        for label, (statuses, comments) in cases:
            with self.subTest(label=label):
                verdict = local_ci.suite_verdict(suite='pages', head=HEAD, tree=TREE, statuses=statuses,
                                                 get_comment=comments.get, attesters={VAL}, os_name='any')
                self.assertFalse(verdict['skip'])


class ReadyGateTests(unittest.TestCase):
    def offline_report(self, *, head=HEAD, tree=TREE, status='passed', kind='offline-ci', **extra):
        payload = dict(
            schema=1,
            kind=kind,
            status=status,
            head=head,
            tree=tree,
            platform='Windows 11',
            counts={'passed': 1, 'partial': 0, 'skipped': 0, 'failed': 0},
            suites=[{'id': 'pages', 'status': 'passed', 'os': 'windows'}],
        )
        payload.update(extra)
        return f'{local_ci.REPORT_MARKER}\nSummary text.\n\n```json\n{json.dumps(payload, indent=2)}\n```\n'

    def test_trusted_attestation_and_hosted_required_cover_head(self):
        for status_value in ('passed', 'hosted_required'):
            with self.subTest(status=status_value):
                statuses, comments = published(make_receipt(status=status_value))
                verdict = local_ci.readiness(head=HEAD, tree=TREE, statuses=statuses,
                                             get_comment=comments.get, attesters={VAL})
                self.assertTrue(verdict['covered'])
                self.assertEqual(verdict['source'], 'trusted-attestation')
                self.assertEqual(verdict['not_run'], ['tgui'])

    def test_pr_body_and_comment_reports_satisfy_readiness(self):
        body = self.offline_report()
        verdict = local_ci.readiness(head=HEAD, tree=TREE, statuses=[], get_comment=lambda _n: None,
                                     attesters={VAL}, pr_body=body, pr_comments=[])
        self.assertTrue(verdict['covered'])
        self.assertEqual(verdict['source'], 'pr-body')

        summary = local_ci.format_local_summary(make_receipt(status='hosted_required'))
        verdict = local_ci.readiness(head=HEAD, tree=TREE, statuses=[], get_comment=lambda _n: None,
                                     attesters={VAL}, pr_body='', pr_comments=[{'body': summary}])
        self.assertTrue(verdict['covered'])
        self.assertEqual(verdict['source'], 'pr-comment')
        self.assertEqual(verdict['not_run'], ['tgui'])

    def test_rejects_stale_failed_and_invalid_reports(self):
        cases = [
            ('wrong_head', self.offline_report(head=OTHER)),
            ('wrong_tree', self.offline_report(tree=OTHER)),
            ('failed_offline', self.offline_report(status='failed')),
            ('local_bad_offline', self.offline_report(kind='local-ci', offline={'status': 'failed', 'suites': []})),
            ('invalid_json', f'{local_ci.REPORT_MARKER}\n```json\n{{bad\n```\n'),
        ]
        for label, body in cases:
            with self.subTest(label=label):
                verdict = local_ci.readiness(head=HEAD, tree=TREE, statuses=[], get_comment=lambda _n: None,
                                             attesters={VAL}, pr_body=body)
                self.assertFalse(verdict['covered'])

    def test_ready_cli_require_and_fail_open_modes(self):
        with tempfile.TemporaryDirectory() as directory:
            base_args = ['ready', '--head', HEAD, '--checkout', directory,
                         '--attesters', str(ROOT / local_ci.ATTESTERS), '--pr', '123']

            def api_missing(_m, path, **_k):
                if '/pulls/' in path:
                    return {'body': 'no report here'}
                return []

            with mock.patch.object(local_ci, 'git', return_value=TREE), \
                    mock.patch.object(local_ci, 'api', side_effect=api_missing), \
                    mock.patch.dict('os.environ', {'GITHUB_STEP_SUMMARY': '', 'GITHUB_TOKEN': 'tok'}):
                self.assertEqual(local_ci.main(base_args), 0)
                self.assertEqual(local_ci.main(base_args + ['--require']), 1)

            body = self.offline_report()

            def api_with_body(_m, path, **_k):
                if '/pulls/' in path:
                    return {'body': body}
                return []

            with mock.patch.object(local_ci, 'git', return_value=TREE), \
                    mock.patch.object(local_ci, 'api', side_effect=api_with_body), \
                    mock.patch.dict('os.environ', {'GITHUB_STEP_SUMMARY': '', 'GITHUB_TOKEN': 'tok'}):
                self.assertEqual(local_ci.main(base_args + ['--require']), 0)

            with mock.patch.object(local_ci, 'git', side_effect=RuntimeError('boom')), \
                    mock.patch.dict('os.environ', {'GITHUB_STEP_SUMMARY': ''}):
                self.assertEqual(local_ci.main(base_args), 0)
                self.assertEqual(local_ci.main(base_args + ['--require']), 1)


if __name__ == '__main__':
    unittest.main()
