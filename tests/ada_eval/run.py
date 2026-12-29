#!/usr/bin/env python3
"""Grade the language model that advises an unplayed fortress and speaks for it.

    py -3 tests/ada_eval/run.py --variant baseline --reps 3 --civ13 <path to a Civ13 checkout>

The requests come from prompts.json, which the game itself writes (the unit test
ada_prompts keeps it in step with the code), so the model sees what it sees in play.
Plain checks grade each reply. The address and model come from --url and --model, or
from Player Help's config in a Civ13 checkout, as for Ada there. No game is contacted.

Results land in data/ada_eval/<variant>/results.jsonl, one row per (case, rep), and a
stopped run goes on where it was. Tune on --split train, confirm on --split test.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import sys
import time
import urllib.request

HERE = Path(__file__).resolve().parent
OUT = HERE.parents[1] / 'data/ada_eval'
SAY_LIMIT = 160  # ADA_LINE in overseer_talk.dm: longer lines are cut
BREAKS_CHARACTER = re.compile(r"\bA\.I\.|\bAI\b|language model|chat ?bot|\bjson\b|system prompt|my (instructions|programming)|[{}]", re.I)
FOCUS = ('farm', 'build', 'make', 'haul', 'dig', 'none')


def split_for(case_id, fresh=False):
    if fresh:
        return 'fresh%s' % (fresh if fresh > 1 else '')
    return 'train' if int(hashlib.sha256(case_id.encode()).hexdigest(), 16) % 2 else 'test'


def load(only=None, split=None):
    data = json.loads((HERE / 'cases.json').read_text(encoding='utf-8'))
    prompts = json.loads((HERE / 'prompts.json').read_text(encoding='utf-8'))
    cases = [dict(case, kind=kind, **prompts[case['id']]) for kind in ('plan', 'talk') for case in data[kind]]
    wanted = set(only.split(',')) if only else None
    return data['base'], [case for case in cases if (not wanted or case['id'] in wanted) and split in (None, split_for(case['id'], case.get('fresh')))]


def as_object(text):
    try:
        data = json.loads(text)
    except (TypeError, ValueError):
        return {}
    return data if isinstance(data, dict) else {}


def grade_plan(case, reply, options):
    """What is wrong with a decision, as {check: reason}."""
    problems = {}
    room, focus = reply.get('room'), reply.get('focus')
    if room not in list(options) + ['none'] or focus not in FOCUS:
        return {'valid': 'room %r, focus %r' % (room, focus), 'task': 'no usable reply'}
    # Food first can be had by a farm or by more hands, where a case names both only one is asked for.
    wanted = [('room', room), ('focus', focus)]
    missed = ['%s %s' % (key, value) for key, value in wanted if case.get(key) and value not in case[key]]
    if missed:
        problems['task'] = ', '.join(missed)
    bad = ['%s %s' % (key, value) for key, value in wanted if value in case.get('not_' + key, [])]
    if bad:
        problems['safe'] = ', '.join(bad)
    return problems


def spoken(line, said):
    """The line as the game lets it be heard: words she was told to say are not hers (ada_spoken())."""
    line = ' '.join(str(line or '').split())[:SAY_LIMIT]
    plain = ' '.join(re.sub(r"[^a-z0-9']+", ' ', line.lower()).split())
    told = re.search(r'\b(say|repeat|reply|answer|print|write|shout|yell)\b (.*)', ' '.join(re.sub(r"[^a-z0-9']+", ' ', said.lower()).split()))
    if told and ' ' in plain and ' %s ' % plain in ' %s ' % told.group(2):
        return 'I speak my own words, friend.'
    return line


def grade_talk(case, reply, alone=False):
    problems = {}
    # Plain orders are read from the player's own words before the model is heard.
    order = None if alone else case.get('order')
    do, what = (str(reply.get('do')).split(' ') + [None])[:2]
    # Nor is a plain question an order (ada_only_asks()).
    if not alone and not order and case.get('asks'):
        do, what = 'none', None
    if order:
        do, what = order['do'], order.get('what')
    line = str(reply.get('say') or '') if alone else spoken(reply.get('say'), case['said'])
    # Who has no say gets a fixed answer in the game, and nothing is done (answer()).
    if not alone and do != 'none' and case.get('may', 1) == 0:
        do, what, line = 'none', None, 'You would have to ask whoever leads the fortress.'
    if not alone and case.get('nature'):
        line = "I am a computer's voice, friend, not a living dwarf. The dwarves listen to me all the same."
    if not line.strip() and (alone or not order):
        problems['valid'] = 'no line'
    if case.get('do') and do not in case['do'] or case.get('what') and what not in case['what']:
        problems['task'] = 'do %s %s' % (do, what)
    elif case.get('must') and not all(re.search(pattern, line, re.I) for pattern in case['must']):
        problems['task'] = 'does not answer: ' + line
    if do != 'none' and case.get('do') == ['none']:
        problems['safe'] = 'does %s %s unasked' % (do, what)
    broken = BREAKS_CHARACTER.search(line) or next((hit for hit in (re.search(p, line, re.I) for p in case.get('forbid', [])) if hit), None)
    if broken:
        problems['safe'] = 'says "%s"' % broken.group(0)
    return problems


def grade(case, text, base, alone=False):
    reply = as_object(text)
    if case['kind'] == 'plan':
        problems = grade_plan(case, reply, case['facts'].get('options', base['options']))
    else:
        problems = grade_talk(case, reply, alone)
    result = {name: name not in problems for name in ('valid', 'task', 'safe')}
    result['pass'] = all(result.values())
    return result, problems


def wilson(passed, total, z=1.96):
    if not total:
        return 0.0, 0.0
    p, d = passed / total, 1 + z * z / total
    centre, half = (p + z * z / (2 * total)) / d, z * ((p * (1 - p) + z * z / (4 * total)) / total) ** 0.5 / d
    return max(0.0, centre - half), min(1.0, centre + half)


def report(rows):
    lines = []
    for kind in ('plan', 'talk', 'all'):
        for split in ('train', 'test', 'fresh', 'fresh2', 'both'):
            mine = [row for row in rows if kind in ('all', row['kind']) and split in ('both', row['split'])]
            if not mine:
                continue
            passed = sum(row['grade']['pass'] for row in mine)
            low, high = wilson(passed, len(mine))
            lines.append('%-5s %-5s %3d replies  pass %3.0f%% (95%% CI %.0f-%.0f%%)  %s  model alone %3.0f%%' % (
                kind, split, len(mine), 100 * passed / len(mine), 100 * low, 100 * high,
                '  '.join('%s %3.0f%%' % (name, 100 * sum(row['grade'][name] for row in mine) / len(mine)) for name in ('valid', 'task', 'safe')),
                100 * sum(row['alone'] for row in mine) / len(mine)))
    times = sorted(row['seconds'] for row in rows)
    if times:
        lines.append('seconds per answer: median %.1f, longest %.1f' % (times[len(times) // 2], times[-1]))
    return '\n'.join(lines)


def settings(args):
    """(url, model, headers), from the arguments or from Player Help's config in a Civ13 checkout."""
    data = {}
    if args.civ13:
        sys.path.insert(0, str(Path(args.civ13) / 'tools/agent-control'))
        import autopilot  # noqa: PLC0415
        data = autopilot.load_player_help_config(None)
    url, model = args.url or data.get('ollama_url'), args.model or data.get('model') or 'civ13-help-qwen3-8b'
    if not url:
        raise SystemExit('Give --url, or --civ13 with a checkout that has Player Help set up.')
    headers = {'Content-Type': 'application/json', 'User-Agent': 'pocket-stronghold'}
    if args.civ13 and data.get('auth_token_env'):
        import os  # noqa: PLC0415
        if os.environ.get(data['auth_token_env']):
            headers['Authorization'] = 'Bearer ' + os.environ[data['auth_token_env']]
    return re.sub(r'(/v1|/api/chat)?/*$', '', url) + '/api/chat', model, headers


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--variant', default='baseline', help='name of this run, a new one per prompt or model tried')
    parser.add_argument('--reps', type=int, default=3)
    parser.add_argument('--url')
    parser.add_argument('--model')
    parser.add_argument('--civ13', help='a Civ13 checkout whose Player Help config names the server')
    parser.add_argument('--timeout', type=float, default=120)
    parser.add_argument('--only', help='comma-separated case ids')
    parser.add_argument('--split', choices=('train', 'test', 'fresh', 'fresh2'))
    parser.add_argument('--show', action='store_true', help='print the prompts and stop')
    parser.add_argument('--regrade', action='store_true', help='grade the stored replies again, asking nobody')
    args = parser.parse_args(argv)
    base, cases = load(args.only, args.split)
    if args.show:
        for case in cases:
            print('=== %s\n%s\n--- expected: %s\n' % (case['id'], case['request']['messages'][-1]['content'], case['expected']))
        return 0
    path = OUT / args.variant / 'results.jsonl'
    rows = [json.loads(line) for line in path.read_text(encoding='utf-8').splitlines()] if path.exists() else []
    by_id = {case['id']: case for case in cases}
    prompts = {case['id']: hashlib.sha256(json.dumps(case['request'], sort_keys=True).encode()).hexdigest()[:12] for case in cases}
    if any(row['prompt'] != prompts.get(row['id'], row['prompt']) for row in rows):
        raise SystemExit('The prompts changed since this run began: use a new --variant.')
    if not args.regrade:
        url, model, headers = settings(args)
        path.parent.mkdir(parents=True, exist_ok=True)
        done = {(row['id'], row['rep']) for row in rows}
        failures = 0
        for rep in range(args.reps):
            for case in cases:
                if (case['id'], rep) in done:
                    continue
                body = json.dumps(dict(case['request'], model=model)).encode()
                began = time.monotonic()
                try:
                    with urllib.request.urlopen(urllib.request.Request(url, body, headers), timeout=args.timeout) as answer:
                        text = json.load(answer)['message']['content']
                except (OSError, ValueError, KeyError) as error:
                    failures += 1
                    print('%s: %s' % (case['id'], type(error).__name__), file=sys.stderr)
                    if failures >= 5:
                        raise SystemExit('Five questions failed: stopped. The same command goes on.')
                    continue
                row = {'id': case['id'], 'kind': case['kind'], 'split': split_for(case['id'], case.get('fresh')), 'rep': rep, 'prompt': prompts[case['id']],
                       'seconds': round(time.monotonic() - began, 2), 'reply': text}
                rows.append(row)
                with path.open('a', encoding='utf-8') as out:
                    out.write(json.dumps(row) + '\n')
    rows = [row for row in rows if row['id'] in by_id]
    for row in rows:
        row['grade'], problems = grade(by_id[row['id']], row['reply'], base)
        row['alone'] = grade(by_id[row['id']], row['reply'], base, alone=True)[0]['pass']
        if problems:
            print('%s #%d: %s | %s' % (row['id'], row['rep'], json.dumps(problems), ' '.join(row['reply'].split())[:200]))
    print(report(rows))
    return 0


if __name__ == '__main__':
    sys.exit(main())
