#!/usr/bin/env python3
"""The SPE11A and SPE11B tables of bench_spe11_tables.sh, from the runs in an output folder.

  bench/spe11_tables.py OUT [--print | --print-all]

Per deck (SPE11A, SPE11B) one table: every arm, seen (model set all5: the deck is a training deck) and unseen
(noSPE11A or noSPE11B: the models were trained without it), each cell the wall time (setup + simulation) with
the number of runs and the change against the mean of the deck's Flow default runs, and the Newton
iterations, linear iterations, failed time-step attempts and give-ups of the abort model.  Rows without a
model (fixed and plain settings) have the same values in both columns.

Writes in OUT: TABLE_SPE11A.md and TABLE_SPE11B.md (the best values in red), .html (the same as a web page),
_chat.md (the best values marked with a red dot, for viewers without colour), table_spe11a.csv and
table_spe11b.csv (one line per cell with finished runs; status = seen or unseen), and TABLE.md (both tables
and every run).  bench/run_one.sh rewrites them when a run starts and when it ends.  --print prints both
tables (the _chat.md versions), --print-all TABLE.md.  The planned runs are OUT/jobs.txt (bench/run_all.sh),
the runs OUT/runs/<run>/.

Checks, listed under each table: a Flow default run whose assembly time per linearization (about the same
for every AMG setting and abort model, so a measure of the machine's speed) is more than 5 % above the median of
the default runs ran on a busy machine and is left out of the mean; any other run more than 5 % above it is
named; a run during which another Flow run was seen on the machine is named, and left out of its cell when
the cell has a run without one.
Python 3.8 or later, standard library only.
"""
import csv
import glob
import html as htmlmod
import os
import re
import statistics
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
DECKS = {'spe11a': ('SPE11A', 'noSPE11A'), 'spe11b': ('SPE11B', 'noSPE11B')}
DEFAULT_SETTING = (1.0, 1200)
SEEDED = ('amg', 'abort', 'amg_after_failure', 'abort_after_failure')
NOTES = [
    'Waits for the first linear-solver failure: the model acts only from the first failed linear solve of the '
    'run on (before it, Flow as it is).',
    'Fixed 1.3/1200 is the fixed setting of Neural choice\'s fallback (the best setting of SPE11B\'s sweep); '
    'fixed 1.6/600 is the best setting of SPE11A\'s sweep. Fixed settings through a model file: the setting at '
    'every rebuild of the CPR preconditioner, Flow\'s default setting after a failed linear solve (as with the '
    'neural AMG models).',
    'Plain Flow: the neural code switched off and one AMG setting for the whole run, through a linear-solver '
    'file that differs from Flow\'s default only in the prolongation damping and the coarsening target '
    '(bench/linear_solver/).',
]


def load_jobs(path):
    """OUT/jobs.txt: (deck, arm, a3, a4) per planned run, missing fields None."""
    jobs = []
    if os.path.exists(path):
        for line in open(path):
            f = line.split()
            if len(f) >= 2:
                jobs.append(tuple(f[:4]) + (None,) * (4 - len(f[:4])))
    return jobs


def run_name(job):
    """The run folder of a job, as bench/run_one.sh names it."""
    deck, arm, a3, a4 = job
    if arm == 'default':
        return f'{deck}_default' if a3 in (None, '0') else f'{deck}_default_r{a3}'
    if arm in SEEDED:
        return f'{deck}_{arm}_{a3}_s{a4}'
    if arm == 'fixed_abort':
        return f'{deck}_{arm}_{a3}_{a4}'
    return f'{deck}_{arm}_{a3}'


def setting_words(setting):
    """pd1.3_ct1200 -> 1.3/1200."""
    damping, target = setting[2:].split('_ct')
    return f'{damping}/{target}'


def setting_key(setting):
    damping, target = setting[2:].split('_ct')
    return float(damping), -int(target)


def num(pattern, text, kind=float):
    m = re.search(pattern, text)
    return kind(m.group(1)) if m else None


def read_run(folder, nprocs):
    """The state of a run folder: {'state': queued | running | failed | done, ...}."""
    if not os.path.isdir(folder):
        return {'state': 'queued'}
    code_file = os.path.join(folder, 'exit_code')
    if not os.path.exists(code_file):
        return {'state': 'running'}
    code = open(code_file).read().strip()
    prts = sorted(glob.glob(os.path.join(folder, '*.PRT')))
    text = open(prts[0], errors='replace').read() if prts else ''
    if code != '0' or 'End of simulation' not in text:
        return {'state': 'failed', 'exit': code}
    end = text[text.rfind('End of simulation'):]
    r = {'state': 'done', 'folder': folder, 'name': os.path.basename(folder),
         'wall': num(r'Setup time:\s+([\d.]+) s', end) + num(r'Simulation time:\s+([\d.]+) s', end),
         'newton': num(r'Overall Newton Iterations:\s+(\d+)', end, int),
         'linear': num(r'Overall Linear Iterations:\s+(\d+)', end, int)}
    lins = num(r'Overall Linearizations:\s+(\d+)', end, int)
    assembly = num(r'Assembly time:\s+([\d.]+) s', end)
    r['asm_ms'] = 1000 * assembly / lins if assembly is not None and lins else None
    failed = aborts = rebuilds = changed = 0
    for dbg in sorted(glob.glob(os.path.join(folder, '*.DBG')))[:1]:
        for line in open(dbg, errors='replace'):
            if 'Timestep chopped' in line:
                failed += 1
            elif 'NeuralAbortPolicy: giving up' in line:
                aborts += 1
            elif 'NeuralCprPolicy AMG decision' in line:
                m = re.search(r'damping=([\d.]+) coarsenTarget=(\d+)', line)
                rebuilds += 1
                changed += bool(m) and (float(m.group(1)), int(m.group(2))) != DEFAULT_SETTING
    r.update(failed=failed, aborts=aborts, rebuilds=rebuilds, changed=changed)
    procs = os.path.join(folder, 'max_flow_procs')
    seen = open(procs).read().strip() if os.path.exists(procs) else ''
    r['company'] = bool(seen.isdigit() and nprocs and int(seen) > nprocs)
    return r


def row_template(deck, held, jobs):
    """(section, arm label, {seen | unseen | both: [job, ...]}) for the arms planned for the deck."""
    mine = [j for j in jobs if j[0] == deck]
    seeds = sorted({j[3] for j in mine if j[1] in SEEDED}, key=int)

    def pair(arm):
        return {'seen': [(deck, arm, 'all5', None)], 'unseen': [(deck, arm, held, None)]}

    def seeded(arm, seed):
        return {'seen': [(deck, arm, 'all5', seed)], 'unseen': [(deck, arm, held, seed)]}

    rows = [
        ('Neural choice', 'Neural choice (learned fallback + 3/3 abort)', pair('neural_choice')),
        ('Neural choice', 'Neural choice, fallback to Flow default only (+ 3/3 abort)',
         pair('neural_choice_default_fallback')),
        ('Pure neural', 'Pure neural (Seed 0 AMG + 3/3 abort)', pair('pure_neural')),
        ('Abort alone', 'Abort 3/3 (unanimous; Neural choice\'s abort model)', pair('abort_unanimous')),
        ('Abort alone', 'Abort 2 of 3 (majority)', pair('abort_majority')),
        *[('Abort alone', f'Abort seed {s}', seeded('abort', s)) for s in seeds],
        *[('Abort alone', f'Abort seed {s}, waits for the first linear-solver failure',
           seeded('abort_after_failure', s)) for s in seeds],
        ('Abort alone', 'Abort 3/3, waits for the first linear-solver failure',
         pair('abort_unanimous_after_failure')),
        *[('AMG alone', f'AMG seed {s} (from the first step)', seeded('amg', s)) for s in seeds],
        *[('AMG alone', f'AMG seed {s}, waits for the first linear-solver failure', seeded('amg_after_failure', s))
          for s in seeds],
    ]
    for setting in sorted({j[2] for j in mine if j[1] == 'fixed_abort'}, key=setting_key):
        rows.append(('Fixed AMG + abort', f'Fixed {setting_words(setting)} + 3/3 abort',
                     {'seen': [(deck, 'fixed_abort', setting, 'all5')],
                      'unseen': [(deck, 'fixed_abort', setting, held)]}))
    for setting in sorted({j[2] for j in mine if j[1] == 'fixed'}, key=setting_key):
        rows.append(('Fixed AMG, no model', f'{setting_words(setting)} at every rebuild, through a model file '
                     '(Flow default after a failed solve)', {'both': [(deck, 'fixed', setting, None)]}))
    for setting in sorted({j[2] for j in mine if j[1] == 'plain'}, key=setting_key):
        damping, target = setting_words(setting).split('/')
        rows.append(('Fixed AMG, no model', f'Plain Flow, damping {damping}, coarsen target {target}',
                     {'both': [(deck, 'plain', setting, None)]}))
    planned = set(mine)
    return [(sec, arm, {k: [j for j in v if j in planned] for k, v in by.items()}) for sec, arm, by in rows
            if any(j in planned for v in by.values() for j in v)]


def summarise(runs):
    counts = {(r['newton'], r['linear'], r['failed'], r['aborts']) for r in runs}
    walls = [r['wall'] for r in runs]
    s = {k: runs[0][k] for k in ('newton', 'linear', 'failed', 'aborts', 'rebuilds', 'changed')}
    s.update(n=len(runs), wall=statistics.mean(walls), spread=max(walls) - min(walls),
             same_counts=len(counts) == 1, folders=' | '.join(r['folder'] for r in runs))
    asm = [r['asm_ms'] for r in runs if r['asm_ms'] is not None]
    s['asm_ms'] = statistics.mean(asm) if asm else None
    return s


def build(out, deck, jobs, nprocs):
    """The rows of one deck's table, its intro and its checks, and every run of the deck."""
    name, held = DECKS[deck]
    checks, every = [], []
    default_jobs = [j for j in jobs if j[0] == deck and j[1] == 'default']
    reads = {j: read_run(os.path.join(out, 'runs', run_name(j)), nprocs) for j in jobs if j[0] == deck}
    every = [(run_name(j), reads[j]) for j in jobs if j[0] == deck]
    defaults = [reads[j] for j in default_jobs if reads[j]['state'] == 'done']
    for r in defaults:
        if r['company']:
            checks.append(f'{r["name"]}: another Flow run was seen on the machine during this default run')
    clean = [r for r in defaults if not r['company']] or defaults
    asm_med = statistics.median([r['asm_ms'] for r in clean if r['asm_ms']]) if any(r['asm_ms'] for r in clean) else None
    loaded = [r for r in clean if asm_med and r['asm_ms'] and r['asm_ms'] > 1.05 * asm_med]
    for r in loaded:
        checks.append(f'left out of the mean of the default runs (machine busy): {r["name"]}, {r["wall"]:.1f} s, '
                      f'assembly {r["asm_ms"]:.2f} ms per linearization against the median {asm_med:.2f}')
    base_runs = [r for r in clean if r not in loaded]
    base = statistics.mean(r['wall'] for r in base_runs) if base_runs else None
    if len({(r['newton'], r['linear']) for r in base_runs}) > 1:
        checks.append('the Flow default runs differ in their iteration counts')

    def cell(job_list):
        rs = [reads[j] for j in job_list]
        done = [r for r in rs if r['state'] == 'done']
        if not done:
            states = {r['state'] for r in rs}
            if 'failed' in states:
                return 'FAILED (exit ' + ', '.join(sorted({r.get('exit', '?') for r in rs if r['state'] == 'failed'})) + ')'
            return 'running' if 'running' in states else 'queued'
        good = [r for r in done if not r['company']] or done
        for r in done:
            if r['company']:
                checks.append(f'{r["name"]}: another Flow run was seen on the machine during this run'
                              + (' (left out of the cell)' if r not in good else ''))
            if asm_med and r['asm_ms'] and r['asm_ms'] > 1.05 * asm_med:
                checks.append(f'{r["name"]}: assembly {r["asm_ms"]:.2f} ms per linearization against the default '
                              f'runs\' {asm_med:.2f} (busy machine?)')
        s = summarise(good)
        s['change'] = 100 * (s['wall'] / base - 1) if base else None
        return s

    rows = []
    if base_runs:
        d = summarise(base_runs)
        d['change'] = 0.0
        label = (f'Flow default (no model; mean of {len(base_runs)} runs, '
                 f'{min(r["wall"] for r in base_runs):.1f}-{max(r["wall"] for r in base_runs):.1f} s)')
        rows.append(('Flow default', label, {'seen': d, 'unseen': dict(d)}))
    elif default_jobs:
        state = cell(default_jobs)
        rows.append(('Flow default', 'Flow default (no model)', {'seen': state, 'unseen': state}))
    for sec, arm, by in row_template(deck, held, jobs):
        cells = {}
        for status in ('seen', 'unseen'):
            job_list = by.get(status, by.get('both'))
            cells[status] = cell(job_list) if job_list else '—'
            if isinstance(cells[status], dict) and base is None:
                cells[status] = 'waits for the default runs'
        if 'both' in by and isinstance(cells['seen'], dict):
            cells['unseen'] = dict(cells['seen'])   # one copy per column: the red marks are set per column
        rows.append((sec, arm, cells))
    # per column: the fastest arm and every arm that is the same computation (identical counts), the lowest
    # Newton count, the lowest linear count
    for status in ('seen', 'unseen'):
        done = [c[status] for _, _, c in rows if isinstance(c[status], dict) and c[status].get('change') is not None]
        if not done:
            continue
        fastest = min(done, key=lambda c: c['change'])
        key = (fastest['newton'], fastest['linear'], fastest['failed'], fastest['aborts'])
        low_newton, low_linear = min(c['newton'] for c in done), min(c['linear'] for c in done)
        for c in done:
            c['best_wall'] = (c['newton'], c['linear'], c['failed'], c['aborts']) == key
            c['best_newton'] = c['newton'] == low_newton
            c['best_linear'] = c['linear'] == low_linear
    if base_runs:
        d = summarise(base_runs)
        intro = (f'Flow default: {len(base_runs)} runs, {base:.2f} s mean, Newton {d["newton"]:,}, linear '
                 f'{d["linear"]:,}, failed attempts {d["failed"]}'
                 + (f'; assembly {asm_med:.2f} ms per linearization (median)' if asm_med else '') + '. ')
    else:
        intro = 'Flow default: no finished run yet. '
    intro += (f'Change = wall time against that mean. Seen = model set all5 ({name} is a training deck), unseen = '
              f'{held} (trained without {name}); rows without a model have the same values in both columns. Counts '
              'are identical in repeats of an arm unless marked. Red: per column, the fastest arm and every arm '
              'that is the same computation (identical counts), the lowest Newton count and the lowest linear count.')
    return rows, intro, list(dict.fromkeys(checks)), every


def render(name, rows, intro, checks, mark):
    out = [f'# {name}: neural models and fixed AMG settings, seen and unseen\n', intro + '\n',
           '| Arm | Seen: wall (runs), change | Newton / linear / failed / aborts | Unseen: wall (runs), change | '
           'Newton / linear / failed / aborts |', '|---|---:|---:|---:|---:|']
    section = None
    for sec, arm, cells in rows:
        if sec != section:
            out.append(f'| **{sec}** | | | | |')
            section = sec
        texts = []
        for status in ('seen', 'unseen'):
            c = cells[status]
            if not isinstance(c, dict):
                texts += [c, '—' if c == '—' else '']
                continue
            wall = f'{c["wall"]:.1f} s ({c["n"]}), {c["change"]:+.1f} %'.replace('-', '−')
            newton, linear = f'{c["newton"]:,}', f'{c["linear"]:,}'
            texts.append(mark(wall) if c.get('best_wall') else wall)
            texts.append(f'{mark(newton) if c.get("best_newton") else newton} / '
                         f'{mark(linear) if c.get("best_linear") else linear} / {c["failed"]} / {c["aborts"]}'
                         + ('' if c['same_counts'] else ' (counts differ between runs)'))
        out.append(f'| {arm} | ' + ' | '.join(texts) + ' |')
    out.append('\n' + ' '.join(NOTES) + ' — = not run.')
    if checks:
        out.append('\nChecks:\n' + '\n'.join(f'- {c}' for c in checks))
    return '\n'.join(out) + '\n'


def html_page(markdown_text):
    """A standalone web page of one table (the best values in red)."""
    lines = markdown_text.splitlines()
    title, table, notes = lines[0].lstrip('# '), [], []
    for line in lines[1:]:
        if line.startswith('|'):
            table.append(line)
        elif line.strip():
            notes.append(line)

    def inline(text):
        text = htmlmod.escape(text)
        text = re.sub(r'\*\*(.+?)\*\*', r'<b>\1</b>', text)
        return text.replace('&lt;span class=&quot;best&quot;&gt;', '<span class="best">').replace('&lt;/span&gt;', '</span>')

    rows = []
    for i, line in enumerate(table):
        if i == 1:
            continue
        cells = [c.strip() for c in line.strip('|').split('|')]
        if i > 0 and all(not c for c in cells[1:]):
            rows.append(f'<tr class="section"><td colspan="5">{inline(cells[0])}</td></tr>')
            continue
        tag = 'th' if i == 0 else 'td'
        rows.append('<tr>' + ''.join(f'<{tag}>{inline(c)}</{tag}>' for c in cells) + '</tr>')
    body = '\n'.join(rows)
    rest = ''.join(f'<p>{inline(n)}</p>' for n in notes[1:])
    return f"""<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8"><title>{htmlmod.escape(title)}</title>
<style>
body {{ font-family: system-ui, sans-serif; margin: 2em; color: #222; }}
table {{ border-collapse: collapse; font-size: 14px; }}
th, td {{ border: 1px solid #ccc; padding: 4px 8px; }}
td:not(:first-child), th:not(:first-child) {{ text-align: right; white-space: nowrap; }}
tr.section td {{ background: #f2f2f2; font-weight: bold; }}
.best {{ color: #d00000; font-weight: bold; }}
p {{ max-width: 70em; }}
</style></head><body>
<h1>{htmlmod.escape(title)}</h1>
<p>{inline(notes[0]) if notes else ''}</p>
<table>
{body}
</table>
{rest}
</body></html>
"""


def every_run_table(every):
    out = ['| Run | Wall, s | Newton | Linear | Failed attempts | Give-ups | AMG picks changed | Assembly, ms per '
           'linearization | Note |', '|---|---:|---:|---:|---:|---:|---:|---:|---|']
    for name, r in every:
        if r['state'] != 'done':
            out.append(f'| `{name}` | {r["state"]}{" (exit " + r["exit"] + ")" if r.get("exit") else ""} '
                       '| | | | | | | |')
            continue
        picks = f'{r["changed"]} of {r["rebuilds"]}' if r['rebuilds'] else '–'
        asm = f'{r["asm_ms"]:.2f}' if r['asm_ms'] is not None else '–'
        note = 'another Flow run alongside' if r['company'] else ''
        out.append(f'| `{name}` | {r["wall"]:.1f} | {r["newton"]:,} | {r["linear"]:,} | {r["failed"]} | '
                   f'{r["aborts"]} | {picks} | {asm} | {note} |')
    return out


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    out = os.path.abspath(sys.argv[1])
    jobs = load_jobs(os.path.join(out, 'jobs.txt'))
    launch = open(os.path.join(out, 'launch.txt')).read().strip() if os.path.exists(os.path.join(out, 'launch.txt')) else ''
    m = re.match(r'(\d+) ranks', launch)
    nprocs = int(m.group(1)) if m else 1
    decks = [d for d in DECKS if any(j[0] == d for j in jobs)]
    if not decks:
        sys.exit(0)   # nothing planned for SPE11A or SPE11B: no table
    done = sum(1 for j in jobs if read_run(os.path.join(out, 'runs', run_name(j)), nprocs)['state'] == 'done')
    whole = [f'# SPE11A and SPE11B: neural models and fixed AMG settings\n',
             f'Written {time.strftime("%Y-%m-%d %H:%M")}. {done} of {len(jobs)} planned runs are finished. '
             f'Launch: {launch or "unknown"}. One file per deck: '
             + ', '.join(f'TABLE_{DECKS[d][0]}.md' for d in decks) + ' (also .html, and _chat.md without colour).\n']
    chats = []
    for deck in decks:
        name = DECKS[deck][0]
        rows, intro, checks, every = build(out, deck, jobs, nprocs)
        md = render(name, rows, intro, checks, lambda t: f'<span style="color:red">**{t}**</span>')
        chat = render(name, rows, intro, checks, lambda t: f'\U0001F534 **{t}**')
        page = html_page(render(name, rows, intro, checks, lambda t: f'<span class="best">{t}</span>'))
        for suffix, text in (('.md', md), ('_chat.md', chat), ('.html', page)):
            with open(os.path.join(out, f'TABLE_{name}{suffix}'), 'w') as f:
                f.write(text)
        fields = ['deck', 'section', 'arm', 'status', 'runs', 'wall_s', 'spread_s', 'change_pct', 'newton', 'linear',
                  'failed', 'aborts', 'amg_rebuilds', 'amg_changed', 'asm_ms', 'same_counts', 'best_wall',
                  'best_newton', 'best_linear', 'folders']
        with open(os.path.join(out, f'table_{deck}.csv'), 'w', newline='') as f:
            w = csv.DictWriter(f, fieldnames=fields)
            w.writeheader()
            for sec, arm, cells in rows:
                for status in ('seen', 'unseen'):
                    c = cells[status]
                    if not isinstance(c, dict):
                        continue
                    w.writerow(dict(deck=name, section=sec, arm=arm, status=status, runs=c['n'],
                                    wall_s=round(c['wall'], 2), spread_s=round(c['spread'], 2),
                                    change_pct=round(c['change'], 2), newton=c['newton'], linear=c['linear'],
                                    failed=c['failed'], aborts=c['aborts'], amg_rebuilds=c['rebuilds'],
                                    amg_changed=c['changed'],
                                    asm_ms=round(c['asm_ms'], 3) if c['asm_ms'] is not None else '',
                                    same_counts=c['same_counts'], best_wall=c.get('best_wall', False),
                                    best_newton=c.get('best_newton', False), best_linear=c.get('best_linear', False),
                                    folders=c['folders']))
        whole += ['#' + md, f'### Every run, {name}\n'] + every_run_table(every) + ['']
        chats.append(chat)
    with open(os.path.join(out, 'TABLE.md'), 'w') as f:
        f.write('\n'.join(whole) + '\n')
    if '--print-all' in sys.argv:
        print('\n'.join(whole))
    elif '--print' in sys.argv:
        print('\n'.join(chats))


if __name__ == '__main__':
    main()
