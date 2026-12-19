"""Crawler-visible link previews for the website and wiki, as civ13-wiki makes them.

Each page gets a canonical link, Open Graph and Twitter tags, and an inline
Discord component embed (<script id="discord:component-embed">) so a link posted
in Discord unfolds into a card: the page title, its summary, the game's pickaxe
image and buttons to the page and the Discord. tools/pages/check_preview.py
validates what this emits; tools/pages/check.py --built runs it on every page.
"""
import html
import json
import re
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import quote, urljoin

MARKER = '<!-- chapter-preview -->'
IMAGE_PATH = 'assets/pickaxe.png'
IMAGE_ALT = 'Pocket Stronghold 13 pickaxe'
IMAGE_SIZE = '192'
# mdBook utility pages are not advertised as chapters.
UTILITY_PAGES = {'print.html', 'search.html', '404.html', 'toc.html'}


def serialize(payload):
    text = json.dumps(payload, ensure_ascii=False, separators=(',', ':'))
    text = text.replace('<', '\\u003c').replace('>', '\\u003e').replace('&', '\\u0026')
    if len(text.encode('utf-8')) > 3000:
        raise ValueError('Preview exceeds 3000 UTF-8 bytes')
    return text


def metadata(config, title, description, canonical, label):
    """Return the head tags for one page."""
    if len(canonical) > 512:
        raise ValueError(f'Page URL exceeds the link button limit: {canonical}')
    site = config['title']
    image = urljoin(config['site_url'], IMAGE_PATH)
    payload = {'component': {'type': 17, 'components': [
        {'type': 10, 'content': '## ' + title},
        {'type': 10, 'content': description},
        {'type': 12, 'items': [{'media': {'url': image}, 'description': IMAGE_ALT}]},
        {'type': 1, 'components': [
            {'type': 2, 'style': 5, 'label': label, 'url': canonical},
            {'type': 2, 'style': 5, 'label': 'Community', 'url': config['discord']},
        ]},
    ]}}
    tags = [f'<link rel="canonical" href="{html.escape(canonical, quote=True)}">']
    values = {'description': description, 'og:title': title, 'og:description': description,
              'og:url': canonical, 'og:type': 'website', 'og:site_name': site,
              'og:image': image, 'og:image:alt': IMAGE_ALT,
              'og:image:width': IMAGE_SIZE, 'og:image:height': IMAGE_SIZE,
              'twitter:card': 'summary', 'twitter:title': title,
              'twitter:description': description, 'twitter:image': image,
              'twitter:image:alt': IMAGE_ALT}
    for name, value in values.items():
        attr = 'property' if name.startswith('og:') else 'name'
        tags.append(f'<meta {attr}="{name}" content="{html.escape(value, quote=True)}">')
    tags.append('<script id="discord:component-embed" type="application/json">' + serialize(payload) + '</script>')
    return '\n    '.join(tags)


def page_url(config, relative):
    """Absolute URL of a built page; index.html files map to their folder."""
    if relative == 'index.html':
        relative = ''
    elif relative.endswith('/index.html'):
        relative = relative[:-len('index.html')]
    return urljoin(config['site_url'], quote(relative, safe='/'))


class Chapter(HTMLParser):
    """Reads an mdBook page's title and the first paragraph of its content."""

    def __init__(self):
        super().__init__()
        self.title = []
        self.paragraphs = []
        self.in_title = False
        self.in_main = False
        self.paragraph = None
        self.skip = 0

    def handle_starttag(self, tag, attrs):
        if tag == 'title':
            self.in_title = True
        if tag == 'main':
            self.in_main = True
        if tag in ('script', 'style'):
            self.skip += 1
        if tag == 'p' and self.in_main:
            self.paragraph = []

    def handle_endtag(self, tag):
        if tag == 'title':
            self.in_title = False
        if tag == 'main':
            self.in_main = False
        if tag in ('script', 'style'):
            self.skip = max(0, self.skip - 1)
        if tag == 'p' and self.paragraph is not None:
            text = ' '.join(''.join(self.paragraph).split())
            if text:
                self.paragraphs.append(text)
            self.paragraph = None

    def handle_data(self, data):
        if self.in_title:
            self.title.append(data)
        if self.paragraph is not None and not self.skip:
            self.paragraph.append(data)


def wiki_previews(config, wiki_root: Path):
    """Replace the marker theme/head.hbs puts in every wiki page with its preview."""
    count = 0
    for path in sorted(wiki_root.rglob('*.html')):
        source = path.read_text(encoding='utf-8')
        relative = path.relative_to(wiki_root).as_posix()
        if MARKER not in source:
            if path.name in UTILITY_PAGES:
                continue
            raise ValueError(f'Missing preview marker (wiki/theme/head.hbs): wiki/{relative}')
        # mdBook's template emits the book-level description; the chapter's own replaces it.
        source = re.sub(r'\n\s*<meta name="description" content="[^"]*">', '', source, count=1)
        if path.name in UTILITY_PAGES:
            source = source.replace(MARKER, '')
        else:
            chapter = Chapter()
            chapter.feed(source)
            title = ''.join(chapter.title).strip()[:160]
            description = (chapter.paragraphs[0] if chapter.paragraphs
                           else f'Read {title} in the {config["title"]} wiki.')[:300]
            canonical = page_url(config, 'wiki/' + relative)
            source = source.replace(MARKER, metadata(config, title, description, canonical, 'Read this guide'))
            count += 1
        path.write_text(source, encoding='utf-8')
    return count
