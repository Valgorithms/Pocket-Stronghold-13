"""Run offline CI locally and attest the pass so hosted CI can skip attested suites.

Modes:
  run          run selected offline workflow suites (tools/ci/offline_suites.json),
               write a receipt and Markdown summary (with an `offline-ci-report v1`
               block), then optionally push and publish a `local-ci/attested`
               status pointing at a commit comment holding the receipt.
  attest       publish an existing passed receipt.
  verify-suite hosted per-workflow gate. Always exits 0: any doubt means hosted CI
               runs (fail-open to hosted, never a red check).
  ready        hosted Ready gate: accepts a trusted `local-ci/attested` receipt OR
               an exact-head `<!-- offline-ci-report v1 -->` report in the PR body
               or comments. With `--require`, exits 1 when neither covers the head.

Trust: statuses are accepted only from GitHub user ids in
tools/ci/local_attesters.json as read from the PR base commit, never the PR head.
See docs/local-ci-attestation.md.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import re
import shutil
import subprocess
import sys
import time
import urllib.error
import urllib.request

ROOT = Path(__file__).resolve().parents[1]
_ATTEST_DIR = ROOT / 'core' / 'tools' / 'ci'
if (_ATTEST_DIR / 'local_ci_attest.py').is_file():
    if str(_ATTEST_DIR) not in sys.path:
        sys.path.insert(0, str(_ATTEST_DIR))
    import local_ci_attest as _attest
else:
    _attest = None


def _repository():
    """owner/name of the repository being attested: GITHUB_REPOSITORY on hosted
    runners, else the origin remote, else Valgorithms/Pocket-Stronghold-13."""
    if _attest is not None:
        return _attest.resolve_repository(ROOT, default='Valgorithms/Pocket-Stronghold-13')
    name = os.environ.get('GITHUB_REPOSITORY', '').strip()
    if not name:
        try:
            url = subprocess.run(['git', 'remote', 'get-url', 'origin'], cwd=ROOT, capture_output=True,
                                 text=True, timeout=10).stdout.strip()
        except (OSError, subprocess.SubprocessError):
            url = ''
        match = re.search(r'github\.com[:/]+([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+?)(?:\.git)?/?$', url)
        name = match.group(1) if match else ''
    return name if re.fullmatch(r'[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+', name) else 'Valgorithms/Pocket-Stronghold-13'


REPO = _repository()
API = _attest.API if _attest is not None else 'https://api.github.com'
CONTEXT = _attest.CONTEXT if _attest is not None else 'local-ci/attested'
MARKER = _attest.MARKER if _attest is not None else '<!-- local-ci-receipt v1 -->'
REPORT_MARKER = _attest.REPORT_MARKER if _attest is not None else '<!-- offline-ci-report v1 -->'
ATTESTERS = _attest.ATTESTERS if _attest is not None else 'tools/ci/local_attesters.json'
DESCRIPTION = _attest.DESCRIPTION if _attest is not None else re.compile(r'local-ci v1 sha256=([0-9a-f]{64})')
RECEIPT_BLOCK = _attest.RECEIPT_BLOCK if _attest is not None else re.compile(r'```json\n(.*?)\n```', re.S)
# Changes here can alter what the gate or workflow checks do, so they always run hosted.
CONTROL_PATHS = ('.github/', 'scripts/local_ci.py', 'scripts/offline_ci.py', 'tools/ci/')
SHA = _attest.SHA if _attest is not None else re.compile(r'[0-9a-f]{40}')


def canonical(value):
    if _attest is not None:
        return _attest.canonical(value)
    return json.dumps(value, sort_keys=True, indent=2)


def sha256_text(text):
    if _attest is not None:
        return _attest.sha256_text(text)
    return hashlib.sha256(text.encode('utf-8')).hexdigest()


def control_paths(paths):
    return sorted(p for p in paths if any(p == c or (c.endswith('/') and p.startswith(c)) for c in CONTROL_PATHS))


def load_byond_version(root=ROOT):
    """Read pinned BYOND major.minor from dependencies.sh."""
    text = (Path(root) / 'dependencies.sh').read_text(encoding='utf-8')
    major = re.search(r'^export\s+BYOND_MAJOR=(\d+)\s*$', text, re.M)
    minor = re.search(r'^export\s+BYOND_MINOR=(\d+)\s*$', text, re.M)
    if not major or not minor:
        raise ValueError('Could not read BYOND_MAJOR/BYOND_MINOR from dependencies.sh')
    return f'{major.group(1)}.{minor.group(1)}'


def load_attesters(path):
    if _attest is not None:
        return _attest.load_attesters(path)
    data = json.loads(Path(path).read_text(encoding='utf-8'))
    if data.get('schema') != 1 or not isinstance(data.get('attesters'), list):
        raise ValueError('Invalid attester list')
    ids = set()
    for row in data['attesters']:
        if type(row.get('id')) is not int or row['id'] <= 0 or not isinstance(row.get('login'), str):
            raise ValueError('Invalid attester entry')
        ids.add(row['id'])
    return ids


def verified_receipt(*, head, statuses, get_comment, attesters):
    """The receipt behind the latest trusted local-ci/attested status on `head`.

    Returns (receipt, []) when the status, its creator, the linked commit comment
    and the digest all check out, else (None, reasons)."""
    if _attest is not None:
        return _attest.verified_receipt(
            head=head, statuses=statuses, get_comment=get_comment, attesters=attesters, repo=REPO
        )
    mine = [s for s in statuses if s.get('context') == CONTEXT]
    if not mine:
        return None, ['No local-ci/attested status']
    status = mine[0]  # The API lists newest first; only the latest counts.
    creator = (status.get('creator') or {}).get('id')
    if status.get('state') != 'success':
        return None, ['Latest local-ci/attested status is not success']
    if creator not in attesters:
        return None, ['Status creator is not a trusted attester']
    match = DESCRIPTION.fullmatch(status.get('description') or '')
    if not match:
        return None, ['Status description has no receipt digest']
    url = status.get('target_url') or ''
    link = re.fullmatch(re.escape(f'https://github.com/{REPO}/commit/{head}') + r'#commitcomment-(\d+)', url)
    if not link:
        return None, ['Status does not link a commit comment on this head']
    comment = get_comment(int(link.group(1)))
    if not comment or (comment.get('user') or {}).get('id') != creator:
        return None, ['Receipt comment missing or written by someone else']
    if comment.get('commit_id') != head:
        return None, ['Receipt comment is on another commit']
    body = (comment.get('body') or '').replace('\r\n', '\n')
    block = RECEIPT_BLOCK.search(body)
    if not body.startswith(MARKER) or not block:
        return None, ['Receipt comment has no receipt block']
    text = block.group(1)
    if sha256_text(text) != match.group(1):
        return None, ['Receipt differs from the digest in the status']
    return json.loads(text), []


def parse_offline_reports(text):
    """Extract all `<!-- offline-ci-report v1 -->` JSON payloads from Markdown text."""
    if _attest is not None:
        return _attest.parse_offline_reports(text)
    normalized = (text or '').replace('\r\n', '\n')
    reports = []
    if REPORT_MARKER not in normalized:
        return reports
    for chunk in normalized.split(REPORT_MARKER)[1:]:
        match = RECEIPT_BLOCK.search(chunk)
        if not match:
            continue
        try:
            payload = json.loads(match.group(1))
        except (ValueError, TypeError):
            continue
        if isinstance(payload, dict):
            reports.append(payload)
    return reports


def _validate_pr_report(report, *, head, tree):
    """Validate one parsed `offline-ci-report v1` payload against exact head & tree."""
    if _attest is not None:
        return _attest.validate_pr_report(report, head=head, tree=tree)
    if report.get('schema') != 1:
        return False, 'Report schema is not 1'
    kind = report.get('kind')
    if kind not in ('offline-ci', 'local-ci'):
        return False, f'Unknown report kind: {kind!r}'
    if report.get('head') != head or report.get('tree') != tree:
        return False, 'Report is for another commit or tree'
    if kind == 'offline-ci':
        if report.get('status') != 'passed':
            return False, 'Offline report did not pass'
        suites = report.get('suites')
        if not isinstance(suites, list):
            return False, 'Offline report has no suites list'
        return True, dict(
            source_kind=kind,
            status=report.get('status'),
            platform=report.get('platform'),
            counts=report.get('counts'),
            not_run=sorted(r.get('id') for r in suites if isinstance(r, dict) and r.get('status') in ('skipped', 'partial')),
        )
    if report.get('status') not in ('passed', 'hosted_required'):
        return False, 'Local CI report did not pass'
    offline = report.get('offline')
    if not isinstance(offline, dict) or offline.get('status') != 'passed':
        return False, 'Local CI report offline suites did not pass'
    suites = offline.get('suites') or []
    return True, dict(
        source_kind=kind,
        status=report.get('status'),
        platform=report.get('platform'),
        counts=offline.get('counts'),
        not_run=sorted(r.get('id') for r in suites if isinstance(r, dict) and r.get('status') in ('skipped', 'partial')),
    )


def format_local_summary(receipt):
    """Render a compact Markdown summary with an `offline-ci-report v1` block."""
    if _attest is not None:
        return _attest.format_local_summary(receipt)
    offline = receipt.get('offline') or {}
    suites = offline.get('suites') or []
    compact_suites = [
        {
            k: v for k, v in (
                ('id', r.get('id')),
                ('status', r.get('status')),
                ('os', r.get('os')),
                ('partial', r.get('partial')),
                ('reason', r.get('reason')),
            ) if v is not None
        }
        for r in suites if isinstance(r, dict)
    ]
    payload = dict(
        schema=1,
        kind='local-ci',
        status=receipt['status'],
        head=receipt['head'],
        tree=receipt['tree'],
        byond=receipt.get('byond'),
        platform=receipt.get('platform'),
        offline=dict(
            status=offline.get('status'),
            counts=offline.get('counts') or {},
            suites=compact_suites,
        ),
    )
    lines = [
        REPORT_MARKER,
        f'Local CI **{receipt["status"]}** for `{receipt["head"][:12]}` ({receipt.get("platform", "")}, BYOND {receipt.get("byond", "")}).',
        f'- Offline suites: `{offline.get("status")}` (' + ', '.join(f'{k} {v}' for k, v in (offline.get('counts') or {}).items()) + ')',
        '',
        '| Suite | Status | OS | Notes |',
        '| --- | --- | --- | --- |',
    ]
    for r in compact_suites:
        note = r.get('reason') or r.get('partial') or ''
        lines.append(f'| `{r["id"]}` | {r["status"]} | {r.get("os", "")} | {note} |')
    lines += ['', '```json', json.dumps(payload, indent=2, sort_keys=True), '```', '']
    return '\n'.join(lines)


def readiness(*, head, tree, statuses, get_comment, attesters, pr_body=None, pr_comments=None):
    """Ready-gate verdict: did a trusted `local-ci/attested` receipt or exact-head PR report cover this head?"""
    if _attest is not None:
        return _attest.readiness(
            head=head, tree=tree, statuses=statuses, get_comment=get_comment,
            attesters=attesters, pr_body=pr_body, pr_comments=pr_comments, repo=REPO,
        )
    verdict = dict(head=head, covered=False, source=None, reasons=[])
    receipt, reasons = verified_receipt(head=head, statuses=statuses, get_comment=get_comment, attesters=attesters)
    if receipt:
        verdict.update(attester=receipt.get('attester'), status=receipt.get('status'), platform=receipt.get('platform'))
        if receipt.get('kind') != 'local-ci' or receipt.get('head') != head or receipt.get('tree') != tree:
            verdict['reasons'] = ['Receipt is for another commit or tree']
        elif receipt.get('status') not in ('passed', 'hosted_required'):
            verdict['reasons'] = ['Local run did not pass']
        elif not isinstance(receipt.get('offline'), dict):
            verdict['reasons'] = ['Local run did not include offline workflow suites (run --all)']
        elif receipt['offline'].get('status') != 'passed':
            verdict['reasons'] = ['Offline workflow suites did not pass']
        else:
            rows = receipt['offline'].get('suites') or []
            verdict.update(covered=True, source='trusted-attestation', counts=receipt['offline'].get('counts'),
                           not_run=sorted(r.get('id') for r in rows if r.get('status') in ('skipped', 'partial')))
            return verdict
    else:
        verdict['reasons'] = list(reasons)

    candidates = []
    if pr_comments:
        for comment in reversed(list(pr_comments)):
            body = (comment or {}).get('body') or ''
            for report in reversed(parse_offline_reports(body)):
                candidates.append(('pr-comment', report))
    if pr_body:
        for report in reversed(parse_offline_reports(pr_body)):
            candidates.append(('pr-body', report))
    report_reasons = []
    for source, report in candidates:
        ok, info = _validate_pr_report(report, head=head, tree=tree)
        if ok:
            verdict.update(covered=True, source=source, reasons=[], **info)
            return verdict
        report_reasons.append(f'{source}: {info}')
    if report_reasons:
        verdict['reasons'].extend(report_reasons[:5])
    return verdict


def suite_verdict(*, suite, head, tree, statuses, get_comment, attesters, os_name=None):
    """Per-workflow attestation check: skips only when a full passed run covers this suite."""
    if _attest is not None:
        return _attest.suite_verdict(
            suite=suite, head=head, tree=tree, statuses=statuses,
            get_comment=get_comment, attesters=attesters, os_name=os_name, repo=REPO,
        )
    verdict = dict(head=head, suite=suite, skip=False, skip_linux=False, skip_windows=False, os=None, reasons=[])
    receipt, reasons = verified_receipt(head=head, statuses=statuses, get_comment=get_comment, attesters=attesters)
    if not receipt:
        verdict['reasons'] = reasons
        return verdict
    expect = dict(schema=1, kind='local-ci', status='passed', head=head, tree=tree)
    for key, value in expect.items():
        if receipt.get(key) != value:
            verdict['reasons'].append('Receipt ' + key + ' mismatch')
    offline = receipt.get('offline')
    if not isinstance(offline, dict) or offline.get('status') != 'passed':
        verdict['reasons'].append('Offline workflow suites did not pass')
    if verdict['reasons']:
        return verdict
    row = next((item for item in (offline.get('suites') or []) if isinstance(item, dict) and item.get('id') == suite), None)
    if not row:
        verdict['reasons'] = ['Receipt did not record suite ' + suite]
        return verdict
    if row.get('status') != 'passed' or row.get('partial'):
        verdict['reasons'] = ['Receipt suite ' + suite + ' is not a complete pass']
        return verdict
    matched_os = row.get('os')
    skip_linux = matched_os == 'linux'
    skip_windows = matched_os == 'windows'
    skip = True if os_name in (None, 'any') else (matched_os == os_name)
    return dict(head=head, suite=suite, skip=skip, skip_linux=skip_linux, skip_windows=skip_windows,
                os=matched_os, attester=receipt.get('attester'), reasons=[])


# ---- GitHub API ---------------------------------------------------------

def token():
    if _attest is not None:
        return _attest.github_token()
    for name in ('GITHUB_TOKEN', 'GH_TOKEN'):
        if os.environ.get(name):
            return os.environ[name]
    gh = shutil.which('gh')
    if gh:
        result = subprocess.run([gh, 'auth', 'token'], capture_output=True, text=True, timeout=30)
        if result.returncode == 0 and result.stdout.strip():
            return result.stdout.strip()
    raise RuntimeError('No GitHub token: set GITHUB_TOKEN or run `gh auth login`')


def api(method, path, body=None, auth=None):
    if _attest is not None:
        return _attest.github_api(method, path, body=body, auth=auth, user_agent='ps13-local-ci')
    request = urllib.request.Request(API + path, method=method,
                                     data=json.dumps(body).encode() if body is not None else None)
    request.add_header('Accept', 'application/vnd.github+json')
    request.add_header('X-GitHub-Api-Version', '2022-11-28')
    request.add_header('User-Agent', 'ps13-local-ci')
    if auth:
        request.add_header('Authorization', 'Bearer ' + auth)
    if body is not None:
        request.add_header('Content-Type', 'application/json')
    with urllib.request.urlopen(request, timeout=30) as response:
        return json.loads(response.read().decode('utf-8') or 'null')


def paged(path, auth, limit=10):
    if _attest is not None:
        return _attest.github_paged(path, auth=auth, limit=limit, api_fn=api)
    rows = []
    for page in range(1, limit + 1):
        batch = api('GET', f'{path}{"&" if "?" in path else "?"}per_page=100&page={page}', auth=auth)
        rows.extend(batch)
        if len(batch) < 100:
            break
    return rows


# ---- local run ------------------------------------------------------------

def git(*args, cwd=ROOT):
    return subprocess.check_output(['git', *args], cwd=cwd, stderr=subprocess.PIPE, timeout=120).decode().strip()


def say(message):
    print('[local-ci] ' + message, flush=True)


def open_pr(branch):
    try:
        rows = api('GET', f'/repos/{REPO}/pulls?state=open&head={REPO.split("/")[0]}:{branch}')
    except (urllib.error.URLError, OSError):
        return None
    return rows[0] if rows else None


def require_clean():
    dirty = git('status', '--porcelain', '--untracked-files=normal')
    if dirty:
        if (ROOT / '.gitmodules').is_file():
            dirty += '\nA submodule left at an older commit is listed too: git submodule update --init core'
        raise RuntimeError('Working tree is not clean; commit or stash first:\n' + dirty)


def local_run(args):
    out = Path(args.output).resolve()
    if out.exists():
        shutil.rmtree(out)
    out.mkdir(parents=True)
    require_clean()
    head, tree = git('rev-parse', 'HEAD'), git('rev-parse', 'HEAD^{tree}')
    branch = args.branch or git('rev-parse', '--abbrev-ref', 'HEAD')
    if branch == 'HEAD':
        raise RuntimeError('Detached HEAD; pass --branch')
    if branch == 'master':
        raise RuntimeError('Run this on a PR branch, not master')
    pr = open_pr(branch)
    base_ref = (pr or {}).get('base', {}).get('ref') or 'master'
    say(f'fetching {args.remote}/{base_ref}')
    git('fetch', '--quiet', args.remote, base_ref)
    base = args.base or git('rev-parse', 'FETCH_HEAD')
    say(f'head {head[:12]} base {base[:12]} ({"PR #" + str(pr["number"]) if pr else "no open PR yet"})')

    sys.path.insert(0, str(ROOT / 'scripts'))
    import offline_ci
    changed = offline_ci.changed_paths(base)
    touched_control = control_paths(changed)
    scope = []
    if touched_control:
        scope.append('CI-control paths changed: ' + ', '.join(touched_control[:5]))
    if scope and not args.all and not args.force_run:
        for reason in scope:
            say('hosted CI is required: ' + reason)
        say('nothing to attest; push normally and let GitHub run CI (or pass --all to generate a ready-gate report)')
        return 3

    data, workflows = offline_ci.load(ROOT), offline_ci.pr_workflows(ROOT)
    chosen = data['suites'] if args.all else offline_ci.select(data, changed, workflows)
    merge_base = git('merge-base', base, head)
    say(f'running {len(chosen)} offline workflow suites')
    offline = offline_ci.run_selected(chosen, out / 'offline', timeout=args.suite_timeout, say=say, base=merge_base)
    if git('rev-parse', 'HEAD') != head or git('status', '--porcelain', '--untracked-files=no'):
        offline.update(status='failed', error='An offline suite changed tracked files or HEAD')
    counts = offline['counts']
    say(f'offline suites {offline["status"]}: ' + ', '.join(f'{k} {v}' for k, v in counts.items()))
    for row in offline['suites']:
        if row['status'] in ('skipped', 'partial'):
            say(f'  {row["id"]} {row["status"]}: ' + (row.get('reason') or row.get('partial') or 'see receipt'))

    version = load_byond_version(ROOT)
    checks_ok = offline['status'] == 'passed'
    status = 'passed' if (checks_ok and not scope) else 'hosted_required' if checks_ok else 'failed'
    receipt = dict(
        schema=1,
        kind='local-ci',
        status=status,
        head=head,
        tree=tree,
        base=base,
        branch=branch,
        byond=version,
        offline=offline,
        platform=f'{platform.system()} {platform.release()}',
        python=platform.python_version(),
        finished=time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime()),
    )
    (out / 'receipt.json').write_text(canonical(receipt) + '\n', encoding='utf-8')
    (out / 'summary.md').write_text(format_local_summary(receipt), encoding='utf-8')
    say('summary ' + str(out / 'summary.md'))
    if not checks_ok:
        say('FAILED; nothing attested. Logs: ' + str(out))
        return 1
    if scope:
        say('all local checks passed, but hosted CI is still required (' + '; '.join(scope) + ')')
        if args.no_attest:
            return 0
        say('publishing receipt for the ready gate only; hosted CI still runs every job')
    else:
        say('all checks passed; receipt ' + str(out / 'receipt.json'))
    if args.no_attest:
        return 0
    if args.push:
        say(f'pushing {head[:12]} to {args.remote}/{branch}')
        subprocess.run(['git', 'push', args.remote, f'{head}:refs/heads/{branch}'], cwd=ROOT, check=True)
    else:
        remote = git('ls-remote', args.remote, 'refs/heads/' + branch).split('\t')[0]
        if remote != head:
            raise RuntimeError(f'{args.remote}/{branch} is not at {head[:12]}; use --push')
    return publish(receipt, args.remote_wait)


def publish(receipt, wait_seconds=0):
    if _attest is not None:
        _attest.publish_receipt(
            receipt,
            repo=REPO,
            wait_seconds=wait_seconds,
            auth=token(),
            api_fn=api,
            log=say,
        )
        return 0
    auth = token()
    me = api('GET', '/user', auth=auth)
    receipt = dict(receipt, attester=me['login'])
    text = canonical(receipt)
    what = ('Local CI pass' if receipt['status'] == 'passed'
            else 'Local checks passed; hosted CI is still required (CI-control paths changed). Local run')
    body = f'{MARKER}\n{what} for `{receipt["head"]}` by @{me["login"]} on {receipt["platform"]}.\n\n```json\n{text}\n```\n'
    head = receipt['head']
    for attempt in range(max(1, wait_seconds // 2)):
        try:
            comment = api('POST', f'/repos/{REPO}/commits/{head}/comments', dict(body=body), auth=auth)
            break
        except urllib.error.HTTPError as error:
            if error.code != 422 or attempt + 1 >= max(1, wait_seconds // 2):
                raise
            time.sleep(2)
    api('POST', f'/repos/{REPO}/statuses/{head}', dict(
        state='success', context=CONTEXT, target_url=comment['html_url'],
        description=f'local-ci v1 sha256={sha256_text(text)}'), auth=auth)
    say(f'attested {head[:12]}: {comment["html_url"]}')
    return 0


def attest(args):
    receipt = json.loads(Path(args.receipt).read_text(encoding='utf-8'))
    if receipt.get('status') not in ('passed', 'hosted_required') or receipt.get('kind') != 'local-ci':
        raise RuntimeError('Receipt did not pass')
    receipt.pop('attester', None)
    return publish(receipt, args.remote_wait)


# ---- hosted gates ---------------------------------------------------------

def ready(args):
    """Hosted ready gate: accept trusted attestation or an exact-head offline report."""
    if _attest is not None:
        return _attest.run_ready_gate(
            head=args.head,
            checkout=args.checkout,
            attesters=args.attesters,
            pr=args.pr,
            require=args.require,
            repo=REPO,
            git_tree_fn=lambda h, c: git('rev-parse', h + '^{tree}', cwd=Path(c)),
            api_fn=api,
            paged_fn=lambda path, auth=None, api_fn=None: paged(path, auth),
        )
    verdict = dict(head=args.head, covered=False, source=None, reasons=[])
    try:
        if not SHA.fullmatch(args.head or ''):
            raise ValueError('Invalid head')
        tree = git('rev-parse', args.head + '^{tree}', cwd=Path(args.checkout))
        attesters = load_attesters(args.attesters)
        auth = os.environ.get('GITHUB_TOKEN')
        statuses = api('GET', f'/repos/{REPO}/commits/{args.head}/statuses?per_page=100', auth=auth)

        def get_comment(number):
            try:
                return api('GET', f'/repos/{REPO}/comments/{number}', auth=auth)
            except urllib.error.HTTPError:
                return None

        verdict = readiness(head=args.head, tree=tree, statuses=statuses, get_comment=get_comment, attesters=attesters)
        if not verdict['covered'] and args.pr:
            try:
                pr_data = api('GET', f'/repos/{REPO}/pulls/{args.pr}', auth=auth)
                pr_body = (pr_data or {}).get('body') or ''
            except urllib.error.HTTPError:
                pr_body = ''
            try:
                pr_comments = paged(f'/repos/{REPO}/issues/{args.pr}/comments', auth=auth)
            except urllib.error.HTTPError:
                pr_comments = []
            verdict = readiness(head=args.head, tree=tree, statuses=statuses, get_comment=get_comment,
                                attesters=attesters, pr_body=pr_body, pr_comments=pr_comments)
    except Exception as error:
        verdict['reasons'] = ['Gate error: ' + str(error)[:300]]
    if verdict['covered']:
        if verdict.get('source') == 'trusted-attestation':
            text = (f'Ready gate: a trusted `local_ci.py run --all` by @{verdict.get("attester")} on '
                    f'{verdict.get("platform")} covers this head.')
        else:
            where = 'PR body' if verdict.get('source') == 'pr-body' else 'PR comment'
            text = (f'Ready gate: an offline report (`{verdict.get("source_kind")}`) in the {where} on '
                    f'{verdict.get("platform")} covers exact head `{args.head[:12]}`.')
        if verdict.get('not_run'):
            text += ' Not run locally (hosted CI runs them): ' + ', '.join(verdict['not_run']) + '.'
        print(text)
        code = 0
    else:
        text = ('Ready gate: no trusted local run or exact-head offline report covers this head. '
                'Before review, run `py -3 scripts/local_ci.py run --all --push` (Linux: `python3 ...`), '
                'or run `py -3 scripts/offline_ci.py run` and paste `.ci/offline/summary.md` '
                '(or `.ci/local/summary.md`) into the PR description or a comment. '
                + ' '.join(verdict['reasons']))
        level = 'error' if args.require else 'warning'
        print(f'::{level} title=Ready gate::' + text.replace('\n', ' '))
        code = 1 if args.require else 0
    summary = os.environ.get('GITHUB_STEP_SUMMARY')
    if summary:
        with open(summary, 'a', encoding='utf-8') as handle:
            handle.write(text + '\n')
    return code


def verify_suite(args):
    """Hosted per-workflow gate. Always exits 0; any doubt runs all hosted OS legs."""
    if _attest is not None:
        return _attest.run_verify_suite(
            suite=args.suite,
            head=args.head,
            checkout=args.checkout,
            attesters=args.attesters,
            os_name=args.os,
            output=args.output,
            repo=REPO,
            git_tree_fn=lambda h, c: git('rev-parse', h + '^{tree}', cwd=Path(c)),
            api_fn=api,
        )
    verdict = dict(head=args.head, suite=args.suite, skip=False, skip_linux=False, skip_windows=False,
                   os=None, reasons=[])
    try:
        if not SHA.fullmatch(args.head or ''):
            raise ValueError('Invalid head')
        tree = git('rev-parse', args.head + '^{tree}', cwd=Path(args.checkout))
        attesters = load_attesters(args.attesters)
        auth = os.environ.get('GITHUB_TOKEN')
        statuses = api('GET', f'/repos/{REPO}/commits/{args.head}/statuses?per_page=100', auth=auth)

        def get_comment(number):
            try:
                return api('GET', f'/repos/{REPO}/comments/{number}', auth=auth)
            except urllib.error.HTTPError:
                return None
        verdict = suite_verdict(suite=args.suite, head=args.head, tree=tree, statuses=statuses,
                                get_comment=get_comment, attesters=attesters, os_name=args.os)
    except Exception as error:  # Fail open: run hosted CI on any doubt.
        verdict['reasons'] = ['Gate error: ' + str(error)[:300]]
    remaining = [runner for key, runner in (('linux', 'ubuntu-latest'), ('windows', 'windows-latest'))
                 if not verdict[f'skip_{key}']]
    skip_all = len(remaining) == 0
    os_matrix = json.dumps(remaining if remaining else ['ubuntu-latest'], separators=(',', ':'))
    lines = [
        f'skip={str(bool(verdict["skip"])).lower()}',
        f'skip_linux={str(bool(verdict["skip_linux"])).lower()}',
        f'skip_windows={str(bool(verdict["skip_windows"])).lower()}',
        f'skip_all={str(skip_all).lower()}',
        f'os_matrix={os_matrix}',
    ]
    if args.output:
        with open(args.output, 'a', encoding='utf-8') as handle:
            handle.write('\n'.join(lines) + '\n')
    print('\n'.join(lines))
    summary = os.environ.get('GITHUB_STEP_SUMMARY')
    if summary:
        with open(summary, 'a', encoding='utf-8') as handle:
            if skip_all or (args.os and verdict['skip']):
                handle.write(f'Suite `{args.suite}` skipped: attested on `{verdict.get("os")}` by @{verdict.get("attester")}.\n')
            else:
                handle.write(f'Suite `{args.suite}` runs on `{os_matrix}`.\n')
    return 0


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest='mode', required=True)
    run = sub.add_parser('run', help='run offline CI locally and attest the pass')
    run.add_argument('--push', action='store_true', help='push HEAD to the branch after checks pass, then attest')
    run.add_argument('--no-attest', action='store_true', help='run checks and write the receipt and summary only')
    run.add_argument('--base', help='comparison base SHA (default: tip of the PR base branch)')
    run.add_argument('--branch', help='branch name (default: current branch)')
    run.add_argument('--remote', default='origin')
    run.add_argument('--force-run', action='store_true', help='run checks even when hosted CI is required (never attests)')
    run.add_argument('--all', action='store_true',
                     help='run every suite in tools/ci/offline_suites.json; run before marking a draft PR ready')
    run.add_argument('--output', default=str(ROOT / '.ci/local'))
    run.add_argument('--remote-wait', type=int, default=20, help='seconds to retry while GitHub learns a new push')
    run.add_argument('--suite-timeout', type=int, default=900, help='per-command deadline in seconds')
    publish_parser = sub.add_parser('attest', help='publish an existing passed receipt')
    publish_parser.add_argument('--receipt', default=str(ROOT / '.ci/local/receipt.json'))
    publish_parser.add_argument('--remote-wait', type=int, default=20)
    gate_ready = sub.add_parser('ready', help='hosted ready gate: verify local coverage or exact-head offline report')
    gate_ready.add_argument('--head', required=True)
    gate_ready.add_argument('--checkout', default='.')
    gate_ready.add_argument('--attesters', required=True, help='allowlist read from the base commit')
    gate_ready.add_argument('--pr', type=int, help='pull request number to check for offline-ci-report v1 blocks')
    gate_ready.add_argument('--require', action='store_true', help='exit 1 when no valid receipt or report covers the head')
    gate_suite = sub.add_parser('verify-suite', help='hosted per-workflow gate (always exits 0)')
    gate_suite.add_argument('--suite', required=True)
    gate_suite.add_argument('--head', required=True)
    gate_suite.add_argument('--checkout', default='.')
    gate_suite.add_argument('--attesters', required=True, help='allowlist read from the base commit')
    gate_suite.add_argument('--os', choices=('linux', 'windows', 'macos', 'any'))
    gate_suite.add_argument('--output', default=os.environ.get('GITHUB_OUTPUT'))
    args = parser.parse_args(argv)
    try:
        return {'run': local_run, 'attest': attest, 'ready': ready, 'verify-suite': verify_suite}[args.mode](args)
    except (RuntimeError, subprocess.CalledProcessError, urllib.error.URLError) as error:
        say('error: ' + str(error))
        return 2


if __name__ == '__main__':
    sys.exit(main())
