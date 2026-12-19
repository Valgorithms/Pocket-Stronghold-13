"""Check the Pocket Stronghold 13 website and wiki sources and the built output.

    python3 tools/pages/check.py            # sources only
    python3 tools/pages/check.py --built    # also the _pages/ build (run build.py first)

Checks:
- site/roadmap.json: fields, statuses, unique ids, pull request references, and a
  "completed" milestone has at least one merged pull request.
- wiki/src: every page is listed in SUMMARY.md and every listed page exists.
- site/ and wiki/src: no em dashes (the repository writes "-").
- With --built: every relative link and image in _pages/ points at a file that exists,
  and every page but the utility pages carries a valid Discord link preview
  (tools/pages/check_preview.py, the same check civ13-wiki runs).
"""
import argparse
import json
import re
import sys
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import unquote, urlsplit

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))
import check_preview  # noqa: E402

NO_PREVIEW = {'404.html', 'print.html', 'search.html', 'toc.html'}
SITE = ROOT / 'site'
WIKI_SRC = ROOT / 'wiki' / 'src'
OUT = ROOT / '_pages'

STATUSES = {'completed', 'in_progress', 'planned'}
STATES = {'merged', 'open', 'draft', 'closed'}
REPOSITORIES = {
    'Valgorithms/Pocket-Stronghold-13',
    'Civ13/Civ13',
    'civ13/byond-devtools',
    'valzargaming/byond-server-manager',
}
ID_RE = re.compile(r'^[a-z0-9]+(-[a-z0-9]+)*$')

errors = []


def fail(message):
    errors.append(message)


def check_roadmap():
    path = SITE / 'roadmap.json'
    try:
        data = json.loads(path.read_text(encoding='utf-8'))
    except ValueError as error:
        fail(f'site/roadmap.json is not valid JSON: {error}')
        return
    if data.get('schema_version') != 1:
        fail('site/roadmap.json: schema_version must be 1')
    milestones = data.get('milestones')
    if not isinstance(milestones, list) or not milestones:
        fail('site/roadmap.json: milestones must be a non-empty list')
        return
    seen = set()
    for index, milestone in enumerate(milestones):
        where = f'site/roadmap.json milestone {index} ({milestone.get("id", "?")})'
        for key in ('id', 'title', 'summary', 'status'):
            if not isinstance(milestone.get(key), str) or not milestone[key].strip():
                fail(f'{where}: "{key}" must be a non-empty string')
        unknown = set(milestone) - {'id', 'title', 'summary', 'status', 'evidence', 'wiki'}
        if unknown:
            fail(f'{where}: unknown fields {sorted(unknown)}')
        mid = milestone.get('id', '')
        if not ID_RE.match(mid):
            fail(f'{where}: id must be lowercase words joined by "-"')
        if mid in seen:
            fail(f'{where}: duplicate id')
        seen.add(mid)
        if milestone.get('status') not in STATUSES:
            fail(f'{where}: status must be one of {sorted(STATUSES)}')
        refs = set()
        evidence = milestone.get('evidence', [])
        for item in evidence:
            ref = f'{item.get("repository")}#{item.get("number")}'
            if item.get('repository') not in REPOSITORIES:
                fail(f'{where}: {ref}: repository must be one of {sorted(REPOSITORIES)}')
            if not isinstance(item.get('number'), int) or item['number'] < 1:
                fail(f'{where}: {ref}: number must be a positive integer')
            if item.get('state') not in STATES:
                fail(f'{where}: {ref}: state must be one of {sorted(STATES)}')
            if not isinstance(item.get('label'), str) or not item['label'].strip():
                fail(f'{where}: {ref}: label must be a non-empty string')
            if ref in refs:
                fail(f'{where}: {ref} is listed twice')
            refs.add(ref)
        if milestone.get('status') == 'completed' and not any(i.get('state') == 'merged' for i in evidence):
            fail(f'{where}: a completed milestone needs at least one merged pull request')
        guide = milestone.get('wiki')
        if guide is not None:
            source = WIKI_SRC / Path(guide).with_suffix('.md')
            if not source.is_file():
                fail(f'{where}: wiki guide {guide} has no source page {source.relative_to(ROOT)}')


def check_summary():
    summary = WIKI_SRC / 'SUMMARY.md'
    listed = set()
    for target in re.findall(r'\]\(([^)]+\.md)\)', summary.read_text(encoding='utf-8')):
        listed.add(target)
        if not (WIKI_SRC / target).is_file():
            fail(f'wiki/src/SUMMARY.md lists {target}, which does not exist')
    for page in WIKI_SRC.rglob('*.md'):
        rel = page.relative_to(WIKI_SRC).as_posix()
        if rel != 'SUMMARY.md' and rel not in listed:
            fail(f'wiki/src/{rel} is not listed in SUMMARY.md')


def check_dashes():
    files = [p for p in SITE.rglob('*') if p.suffix in ('.html', '.json', '.css', '.md')]
    files += list(WIKI_SRC.rglob('*.md'))
    for path in files:
        for number, line in enumerate(path.read_text(encoding='utf-8').splitlines(), 1):
            if '\u2014' in line:
                fail(f'{path.relative_to(ROOT)}:{number}: em dash; write "-" instead')


class Links(HTMLParser):
    def __init__(self):
        super().__init__()
        self.links = []

    def handle_starttag(self, tag, attrs):
        for name, value in attrs:
            if value and ((tag == 'a' and name == 'href') or (name == 'src') or
                          (tag == 'link' and name == 'href')):
                self.links.append(value)


def check_built():
    if not (OUT / 'index.html').is_file():
        fail('_pages/index.html is missing; run tools/pages/build.py first')
        return
    if not (OUT / 'wiki' / 'index.html').is_file():
        fail('_pages/wiki/index.html is missing; build without --site-only')
    for page in OUT.rglob('*.html'):
        if page.name not in NO_PREVIEW:
            found, _ = check_preview.check_html(page.read_text(encoding='utf-8'))
            for message in found:
                fail(f'{page.relative_to(ROOT)}: Discord preview: {message}')
        if page.name == '404.html':
            continue  # links by the absolute site base on purpose
        parser = Links()
        parser.feed(page.read_text(encoding='utf-8'))
        for link in parser.links:
            parts = urlsplit(link)
            if parts.scheme or parts.netloc or link.startswith(('#', 'mailto:', 'javascript:')):
                continue
            if not parts.path:
                continue
            target = (page.parent / unquote(parts.path)).resolve()
            if parts.path.endswith('/'):
                target = target / 'index.html'
            if not target.exists():
                fail(f'{page.relative_to(ROOT)}: broken link {link}')


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--built', action='store_true', help='also check the _pages/ build')
    args = parser.parse_args()
    check_roadmap()
    check_summary()
    check_dashes()
    if args.built:
        check_built()
    for message in errors:
        print(f'ERROR: {message}')
    if errors:
        sys.exit(f'{len(errors)} problem(s) found.')
    print('Pages checks passed.')


if __name__ == '__main__':
    main()
