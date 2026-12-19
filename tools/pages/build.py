"""Build the Pocket Stronghold 13 website and wiki into one GitHub Pages folder.

    python3 tools/pages/build.py            # Windows: py -3 tools/pages/build.py
    python3 tools/pages/build.py --serve    # build, then serve on http://localhost:8013/

The website comes from site/ (pages, layout, roadmap.json, assets) and needs only
Python. The wiki comes from wiki/ and is built with mdBook, pinned in
dependencies.sh (MDBOOK_VERSION and its SHA-256). The first build downloads that
mdBook into .pages-tools/ (gitignored). Every page gets a Discord link preview
(tools/pages/previews.py). The output is _pages/ (gitignored); the Pages workflow (.github/workflows/pages.yml) pushes it to the gh-pages branch.
"""
import argparse
import hashlib
import html
import io
import json
import os
import platform
import shutil
import subprocess
import sys
import tarfile
import urllib.request
import zipfile
from pathlib import Path
from string import Template

sys.path.insert(0, str(Path(__file__).resolve().parent))
import previews  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SITE = ROOT / 'site'
WIKI = ROOT / 'wiki'
OUT = ROOT / '_pages'
TOOLS = ROOT / '.pages-tools'
WINDOWS = platform.system() == 'Windows'

STATUS_LABELS = {
    'completed': 'Built',
    'in_progress': 'In progress',
    'planned': 'Planned',
}
EVIDENCE_STATES = {
    'merged': 'Merged',
    'open': 'Under review',
    'draft': 'Early draft',
    'closed': 'Closed without merging',
}


def dependencies():
    """Read the export lines of dependencies.sh into a dict."""
    values = {}
    for line in (ROOT / 'dependencies.sh').read_text(encoding='utf-8').splitlines():
        line = line.strip()
        if line.startswith('export ') and '=' in line:
            key, value = line[len('export '):].split('=', 1)
            values[key.strip()] = value.strip()
    return values


def mdbook_path():
    """Return a pinned mdbook, downloading it into .pages-tools/ when missing."""
    deps = dependencies()
    version = deps['MDBOOK_VERSION']
    exe = TOOLS / ('mdbook.exe' if WINDOWS else 'mdbook')
    stamp = TOOLS / 'mdbook.version'
    if exe.is_file() and stamp.is_file() and stamp.read_text(encoding='utf-8').strip() == version:
        return exe
    if WINDOWS:
        name = f'mdbook-v{version}-x86_64-pc-windows-msvc.zip'
        expected = deps['MDBOOK_WINDOWS_SHA256']
    elif platform.system() == 'Linux' and platform.machine().lower() in ('x86_64', 'amd64'):
        name = f'mdbook-v{version}-x86_64-unknown-linux-gnu.tar.gz'
        expected = deps['MDBOOK_LINUX_SHA256']
    else:
        found = shutil.which('mdbook')
        if found:
            print(f'No pinned mdBook download for this platform; using {found}.')
            return Path(found)
        sys.exit('No pinned mdBook download for this platform. Install mdBook '
                 f'{version} on PATH and run again.')
    url = f'https://github.com/rust-lang/mdBook/releases/download/v{version}/{name}'
    print(f'Downloading {url}')
    request = urllib.request.Request(url, headers={'User-Agent': 'ps13-pages-build'})
    with urllib.request.urlopen(request, timeout=120) as response:
        data = response.read()
    digest = hashlib.sha256(data).hexdigest()
    if digest != expected:
        sys.exit(f'mdBook download hash mismatch: got {digest}, dependencies.sh pins {expected}.')
    TOOLS.mkdir(exist_ok=True)
    if name.endswith('.zip'):
        with zipfile.ZipFile(io.BytesIO(data)) as archive:
            exe.write_bytes(archive.read('mdbook.exe'))
    else:
        with tarfile.open(fileobj=io.BytesIO(data), mode='r:gz') as archive:
            exe.write_bytes(archive.extractfile('mdbook').read())
        os.chmod(exe, 0o755)
    stamp.write_text(version + '\n', encoding='utf-8')
    return exe


def read_page(path):
    """Split a site page into its header fields and its HTML body.

    A page starts with a block of `key: value` lines between two `---` lines.
    """
    text = path.read_text(encoding='utf-8')
    if not text.startswith('---\n'):
        sys.exit(f'{path.relative_to(ROOT)} must start with a --- header block.')
    header, body = text[4:].split('\n---\n', 1)
    fields = {}
    for line in header.splitlines():
        if line.strip():
            key, value = line.split(':', 1)
            fields[key.strip()] = value.strip()
    for key in ('title', 'description', 'nav'):
        if key not in fields:
            sys.exit(f'{path.relative_to(ROOT)} header is missing "{key}".')
    return fields, body


def esc(text):
    return html.escape(str(text), quote=True)


def evidence_link(item):
    repo = item['repository']
    return f'https://github.com/{repo}/pull/{item["number"]}'


def roadmap_html(roadmap):
    """Render the roadmap cards from site/roadmap.json."""
    cards = []
    for milestone in roadmap['milestones']:
        status = milestone['status']
        rows = []
        for item in milestone.get('evidence', []):
            state = EVIDENCE_STATES[item['state']]
            rows.append(
                f'<li><a href="{esc(evidence_link(item))}">{esc(item["label"])}</a> '
                f'<span class="evidence-state evidence-{esc(item["state"])}">{state}</span></li>')
        progress = (f'<ul class="roadmap-evidence">{"".join(rows)}</ul>' if rows
                    else '<p>No pull requests linked yet.</p>')
        guide = ''
        if milestone.get('wiki'):
            guide = (f'<p class="roadmap-guide"><a href="wiki/{esc(milestone["wiki"])}">'
                     'Read the wiki guide</a></p>')
        cards.append(
            f'<article class="roadmap-card roadmap-{esc(status)}" id="{esc(milestone["id"])}">\n'
            f'  <p class="roadmap-status">{STATUS_LABELS[status]}</p>\n'
            f'  <h2>{esc(milestone["title"])}</h2>\n'
            f'  <p>{esc(milestone["summary"])}</p>\n'
            f'  {guide}\n'
            f'  <details><summary>Development progress ({len(rows)} pull requests)</summary>'
            f'{progress}</details>\n'
            '</article>')
    counts = {key: sum(1 for m in roadmap['milestones'] if m['status'] == key) for key in STATUS_LABELS}
    summary = (f'<p class="roadmap-counts">{counts["completed"]} built, '
               f'{counts["in_progress"]} in progress, {counts["planned"]} planned.</p>')
    return summary + '\n<div class="roadmap-list">\n' + '\n'.join(cards) + '\n</div>'


def build_site():
    layout = Template((SITE / 'layout.html').read_text(encoding='utf-8'))
    config = json.loads((SITE / 'site.json').read_text(encoding='utf-8'))
    roadmap = json.loads((SITE / 'roadmap.json').read_text(encoding='utf-8'))
    pages = sorted((SITE / 'pages').glob('*.html'))
    for page in pages:
        fields, body = read_page(page)
        if '{{roadmap}}' in body:
            body = body.replace('{{roadmap}}', roadmap_html(roadmap))
        # 404.html is served from any depth, so it links by the site's absolute base.
        root = config['base_url'] if page.name == '404.html' else ''
        nav = []
        for label, href in config['nav']:
            current = ' aria-current="page"' if label == fields['nav'] else ''
            nav.append(f'<a href="{root}{href}"{current}>{esc(label)}</a>')
        if page.name == '404.html':
            preview = f'<meta name="description" content="{esc(fields["description"])}">'
        else:
            preview = previews.metadata(config, fields['title'] if page.name != 'index.html' else config['title'],
                                        fields['description'], previews.page_url(config, page.name), 'Read more')
        rendered = layout.substitute(
            preview=preview,
            title=esc(fields['title']),
            site_title=esc(config['title']),
            description=esc(fields['description']),
            root=root,
            nav='\n          '.join(nav),
            content=body.strip(),
            repository=esc(config['repository']),
            discord=esc(config['discord']),
        )
        (OUT / page.name).write_text(rendered, encoding='utf-8')
    shutil.copytree(SITE / 'assets', OUT / 'assets')
    (OUT / '.nojekyll').write_text('', encoding='utf-8')


def build_wiki():
    exe = mdbook_path()
    subprocess.run([str(exe), 'build', str(WIKI), '--dest-dir', str(OUT / 'wiki')], check=True)
    config = json.loads((SITE / 'site.json').read_text(encoding='utf-8'))
    # mdBook's stock theme-color is white; wiki/theme/head.hbs sets the site's own.
    for page in (OUT / 'wiki').rglob('*.html'):
        text = page.read_text(encoding='utf-8')
        cleaned = text.replace('<meta name="theme-color" content="#ffffff">', '', 1)
        if cleaned != text:
            page.write_text(cleaned, encoding='utf-8')
    print(f'Generated {previews.wiki_previews(config, OUT / "wiki")} wiki chapter previews')


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--serve', action='store_true', help='serve _pages/ on localhost after building')
    parser.add_argument('--port', type=int, default=8013)
    parser.add_argument('--site-only', action='store_true', help='skip the wiki (no mdBook needed)')
    args = parser.parse_args()
    if OUT.exists():
        shutil.rmtree(OUT)
    OUT.mkdir()
    build_site()
    if not args.site_only:
        build_wiki()
    print(f'Built {OUT.relative_to(ROOT)}/')
    if args.serve:
        import functools
        import http.server
        handler = functools.partial(http.server.SimpleHTTPRequestHandler, directory=str(OUT))
        print(f'Serving on http://localhost:{args.port}/ (Ctrl+C to stop)')
        http.server.ThreadingHTTPServer(('127.0.0.1', args.port), handler).serve_forever()


if __name__ == '__main__':
    main()
