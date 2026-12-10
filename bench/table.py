#!/usr/bin/env python3
"""The neural CPR table of a benchmark output folder: writes OUT/TABLE.md.

  table.py OUT [--print | --print-all]

OUT is the output folder of bench_neural_cpr_table.sh or compare_neural_cpr.sh (bench/run_all.sh): the
planned runs are in OUT/jobs.txt, each run in OUT/runs/<run>/.  bench/run_one.sh calls this when a run
starts and when it ends, so TABLE.md follows the queue; run it by hand at any time.  --print also prints
the table, --print-all the whole file.

TABLE.md holds
  1. the table: per deck and model set, Flow's default (mean wall time of its runs) and, per arm, the
     change of the wall time / the change of the Newton iterations against it, in per cent;
  2. the arms amg and abort seed by seed;
  3. every run: wall time, Newton and linear iterations, failed time-step attempts, attempts the abort
     model gave up, AMG rebuilds where the AMG model picked another setting than Flow's.
Wall time = "Setup time" + "Simulation time" of flow.log.  The counts come from flow.log and the run's
.DBG file.  A run with more Flow processes on the machine than its own ranks (max_flow_procs) ran
alongside another Flow run: it is listed, flagged, and left out of every mean.

Python 3.8 or later, standard library only.
"""
import datetime
import glob
import os
import re
import sys
from statistics import mean

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
SEEDED = [("amg", "AMG"), ("abort", "abort")]
SINGLE = [("pure_neural", "Pure neural (Seed 0 + 3/3)", "5in_lodo_{}_p1.model"),
          ("neural_choice", "Neural choice + 3/3", "learned_reliability_{}.model")]
PAPER_LAUNCH = "32 ranks x 2 threads"


def load_decks(path):
    """bench/decks.txt: [{key, name, held}] in the order of the table's rows."""
    decks = []
    for line in open(path):
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        f = [x.strip() for x in line.split("|")]
        decks.append({"key": f[0], "name": f[1], "held": None if f[2] in ("", "-") else f[2]})
    return decks


def load_jobs(path):
    """OUT/jobs.txt: (deck, arm, set, seed) per planned run; a default run has set None and seed = its
    number, a one-model-per-set arm has seed None."""
    jobs = []
    if not os.path.exists(path):
        return jobs
    for line in open(path):
        f = line.split()
        if len(f) >= 2 and f[1] == "default":
            jobs.append((f[0], "default", None, int(f[2]) if len(f) > 2 else 0))
        elif len(f) == 4:
            jobs.append((f[0], f[1], f[2], int(f[3])))
        elif len(f) == 3:
            jobs.append((f[0], f[1], f[2], None))
    return jobs


def run_name(job):
    """The run folder of a job, as bench/run_one.sh names it."""
    deck, arm, s, seed = job
    if arm == "default":
        return f"{deck}_default" if not seed else f"{deck}_default_r{seed}"
    return f"{deck}_{arm}_{s}" if seed is None else f"{deck}_{arm}_{s}_s{seed}"


def num(pattern, text, kind=float):
    m = re.search(pattern, text)
    return kind(m.group(1)) if m else None


def read_run(d):
    """What a run folder holds, or None if there is no run."""
    log = os.path.join(d, "flow.log")
    if not os.path.isdir(d) or not os.path.exists(log):
        return None
    t = open(log, errors="replace").read()
    code = os.path.join(d, "exit_code")
    r = {"dir": d, "exit": open(code).read().strip() if os.path.exists(code) else "running",
         "newton": num(r"Overall Newton Iterations:\s+(\d+)", t, int),
         "linear": num(r"Overall Linear Iterations:\s+(\d+)", t, int),
         "setup": num(r"Setup time:\s+([0-9.]+)", t), "sim": num(r"Simulation time:\s+([0-9.]+)", t)}
    r["wall"] = r["setup"] + r["sim"] if r["setup"] is not None and r["sim"] is not None else None
    g = lf = nf = amg = amgc = 0
    for f in sorted(glob.glob(os.path.join(d, "*.DBG")))[:1]:
        for line in open(f, errors="replace"):
            if "NeuralAbortPolicy: giving up" in line:
                g += 1
            elif "NeuralCprPolicy AMG decision" in line:
                amg += 1
                amgc += not re.search(r"damping=1\.0+ coarsenTarget=1200 ", line)
            elif "Caught Exception" in line:
                if "Convergence failure for linear solver" in line and "neural abort policy" not in line:
                    lf += 1
                elif "Solver convergence failure" in line:
                    nf += 1
    r["giveups"], r["linfail"], r["newtonfail"], r["amg"], r["amgchanged"] = g, lf, nf, amg, amgc
    p = os.path.join(d, "max_flow_procs")
    try:
        r["procs"] = int(open(p).read().strip())
    except (OSError, ValueError):
        r["procs"] = 0
    return r


def ok(r):
    return r is not None and r["exit"] == "0" and r["wall"] is not None and r["newton"] is not None


def pct(a, b):
    return 100.0 * (a - b) / b


def fmt(v):
    return f"{v:+.1f}".replace("-", "−")


def reached(d):
    """How far a running Flow run is, from its .PRT file."""
    last = None
    for prt in glob.glob(os.path.join(d, "*.PRT"))[:1]:
        for line in open(prt, errors="replace"):
            m = re.match(r"Report step\s+\d+/\d+ at day ([0-9.]+)/([0-9.]+)", line)
            if m:
                last = m
    return f"day {float(last.group(1)):,.0f} of {float(last.group(2)):,.0f}" if last else "no report step yet"


class Folder:
    def __init__(self, out):
        self.out = os.path.abspath(out)
        self.runs = os.path.join(self.out, "runs")
        self.jobs = load_jobs(os.path.join(self.out, "jobs.txt"))
        self.decks = load_decks(os.environ.get("DECKS_TABLE") or os.path.join(HERE, "decks.txt"))
        own = os.path.join(self.out, "decks.txt")   # a deck of your own (compare_neural_cpr.sh)
        if os.path.exists(own):
            self.decks = load_decks(own)
        try:
            self.launch = open(os.path.join(self.out, "launch.txt")).read().strip()
        except OSError:
            self.launch = PAPER_LAUNCH
        m = re.match(r"(\d+) ", self.launch)
        self.np = int(m.group(1)) if m else 32
        self.models = os.path.join(os.environ.get("MODELS") or os.path.join(REPO, "models"), "amg")
        self._cache = {}

    def run(self, job):
        name = run_name(job)
        if name not in self._cache:
            self._cache[name] = read_run(os.path.join(self.runs, name))
        return self._cache[name]

    def alone(self, r, slack=1):
        """The run finished and no other Flow run ran alongside (one stray process is let through for a
        model run, none for a default run)."""
        return ok(r) and r["procs"] <= self.np + slack

    def default_of(self, deck):
        """Flow's default of a deck: the mean of its finished default runs that ran alone; if every one
        had company, the mean of all of them, flagged."""
        runs = [self.run(j) for j in self.jobs if j[0] == deck and j[1] == "default"]
        clean = [r for r in runs if self.alone(r, 0)]
        used = clean or [r for r in runs if ok(r)]
        if not used:
            return None
        return {"wall": mean(r["wall"] for r in used), "newton": mean(r["newton"] for r in used),
                "linear": mean(r["linear"] for r in used), "n": len(used), "company": not clean}

    def same(self, r, base):
        """The models never acted and the run took the default's iterations: wall difference = noise."""
        return (base is not None and r["giveups"] == 0 and r["amgchanged"] == 0
                and r["newton"] == base["newton"] and r["linear"] == base["linear"])

    def sets_of(self, deck):
        """(label, set) per row of a deck: a training deck has a seen and an unseen row."""
        if deck["held"]:
            return [("seen", "all5"), ("**UNSEEN**", deck["held"])]
        return [("test-only", "all5")]

    def planned(self, deck, arm, s):
        return [j for j in self.jobs if j[0] == deck and j[1] == arm and j[2] == s]

    # ---- the parts of TABLE.md
    def status(self, now):
        runs = [(j, self.run(j)) for j in self.jobs]
        done = [(j, r) for j, r in runs if r is not None and r["exit"] != "running"]
        failed = [run_name(j) for j, r in done if not ok(r)]
        live = [(j, r) for j, r in runs if r is not None and os.path.exists(os.path.join(r["dir"], ".running"))]
        if len(done) == len(runs) and not live:
            line = f"All {len(runs)} planned runs are finished."
        else:
            line = f"**Runs finished: {len(done)} of {len(runs)}.**"
            for j, r in live:
                info = open(os.path.join(r["dir"], "run_info.txt")).read() if os.path.exists(os.path.join(r["dir"], "run_info.txt")) else ""
                m = re.search(r"start \S+ (\d\d:\d\d)", info)
                line += f" Running: `{run_name(j)}`, started {m.group(1) if m else '?'}, {reached(r['dir'])} at {now:%H:%M}."
            nxt = [run_name(j) for j, r in runs if r is None]
            if nxt:
                line += " Next: " + ", ".join(f"`{n}`" for n in nxt[:3]) + (f" and {len(nxt) - 3} more." if len(nxt) > 3 else ".")
        if failed:
            line += f" **{len(failed)} failed** (not in the table; see \"Every run\"): " + ", ".join(f"`{n}`" for n in failed) + "."
        return line

    def table(self):
        lines, seeds, seed_ids = [], [], sorted({j[3] for j in self.jobs if j[1] in dict(SEEDED)})
        for deck in self.decks:
            key = deck["key"]
            if not any(j[0] == key for j in self.jobs):
                continue
            base = self.default_of(key)
            for label, s in self.sets_of(deck):
                cells = []   # (text, rounded wall change or None)
                for arm, head in SEEDED:
                    jobs = self.planned(key, arm, s)
                    if not jobs:
                        cells.append(("not run", None))
                        continue
                    rs = {j[3]: self.run(j) for j in jobs}
                    good = [r for r in rs.values() if self.alone(r)]
                    if base:
                        seeds.append(f"| {deck['name']} | {label} | {head} | " + " | ".join(
                            fmt(pct(rs[i]["wall"], base["wall"])) if self.alone(rs.get(i)) else "–" for i in seed_ids) + " |")
                    if not base or not good:
                        cells.append(("not run yet", None))
                        continue
                    w = round(pct(mean(r["wall"] for r in good), base["wall"]), 1)
                    n = pct(mean(r["newton"] for r in good), base["newton"])
                    cells.append((f"{fmt(w)} / {fmt(n)}" + ("" if len(good) == len(jobs) else f" ({len(good)}/{len(jobs)})"), w))
                for arm, _, model in SINGLE:
                    jobs = self.planned(key, arm, s)
                    if not jobs:
                        cells.append(("not run" if os.path.exists(os.path.join(self.models, model.format(s))) else "—", None))
                        continue
                    r = self.run(jobs[0])
                    if not base or not self.alone(r):
                        cells.append(("not run yet" if r is None or r["exit"] == "running" or not base else "no clean run", None))
                        continue
                    w = round(pct(r["wall"], base["wall"]), 1)
                    cells.append((f"{fmt(w)} / {fmt(pct(r['newton'], base['newton']))}", w))
                best = min([w for _, w in cells if w is not None] + [0.0])
                text = [f"**{t}**" if w is not None and w == best and best < 0 else t for t, w in cells]
                default = (f"{base['wall']:.1f} s" + (" (!)" if base["company"] else "")) if base else "not run yet"
                lines.append(f"| {deck['name']} | {label} | {default} | " + " | ".join(text) + " |")
        return lines, seeds, seed_ids

    def every_run(self):
        out = []
        for deck in self.decks:
            jobs = [j for j in self.jobs if j[0] == deck["key"]]
            if not jobs:
                continue
            base = self.default_of(deck["key"])
            out += [f"### {deck['name']}", "",
                    "| Run | Wall, s | Change | Newton | Linear | Failed attempts: linear / Newton | Give-ups | AMG picks changed | Note |",
                    "|---|---:|---:|---:|---:|---:|---:|---:|---|"]
            for j in jobs:
                r = self.run(j)
                name = f"`{run_name(j)}`"
                if r is None:
                    out.append(f"| {name} | – | – | – | – | – | – | – | not run yet |")
                    continue
                if not ok(r):
                    note = "running" if r["exit"] == "running" else f"**failed** (exit {r['exit']}): see flow.log in its folder"
                    out.append(f"| {name} | – | – | {r['newton'] if r['newton'] is not None else '–'} | "
                               f"{r['linear'] if r['linear'] is not None else '–'} | – | – | – | {note} |")
                    continue
                default = j[1] == "default"
                notes = []
                if not self.alone(r, 0 if default else 1):
                    notes.append(f"another Flow run alongside ({r['procs']} Flow processes seen): not in the means")
                elif not default and self.same(r, base):
                    notes.append("the models never acted: the default's iterations")
                change = "–" if default or not base else fmt(pct(r["wall"], base["wall"])) + " %"
                amg = "–" if default or not r["amg"] else f"{r['amgchanged']} of {r['amg']}"
                out.append(f"| {name} | {r['wall']:.1f} | {change} | {r['newton']:,} | {r['linear']:,} | "
                           f"{r['linfail']} / {r['newtonfail']} | {r['giveups']} | {amg} | {'; '.join(notes)} |")
            out.append("")
        return out

    def text(self):
        now = datetime.datetime.now()
        lines, seeds, seed_ids = self.table()
        nseeds = len(seed_ids)
        launch = self.launch + ("" if self.launch.startswith(PAPER_LAUNCH) else
                                " (iteration counts differ from the 32-rank runs of the paper)")
        out = [f"# Neural CPR table: {os.path.basename(self.out)}, written {now:%Y-%m-%d %H:%M}", "",
               self.status(now), "",
               f"Launch: {launch}. Cell = change of the wall time (setup + simulation) / change of the Newton "
               "iterations, in per cent, against Flow's default of this folder (mean of its default runs). "
               "AMG = neural AMG model alone; abort = neural abort model alone "
               f"(both: mean of {nseeds} seed{'s' if nseeds != 1 else ''}). Pure neural = Seed 0 neural AMG model + "
               "three-of-three neural abort model. Neural choice = neural AMG model with a learned fallback + "
               "three-of-three neural abort model. Every model acts from the first time step. Models: seen = "
               "trained with the deck (set all5), UNSEEN = trained without it (the deck's hold-out set), test-only "
               "= the deck is in no training set (set all5). Bold = quickest arm of the row, where it beats Flow's "
               "default. \"—\" = no model (Neural choice has hold-out models for SPE11A and SPE11B only); (k/n) = "
               "k of n seeds finished; (!) = every default run had another Flow run alongside.", "",
               "| Deck | Models | Flow default | " + " | ".join(h for _, h in SEEDED) + " | "
               + " | ".join(h for _, h, _ in SINGLE) + " |",
               "|---|---|---:|" + "---:|" * (len(SEEDED) + len(SINGLE))] + lines
        if seeds:
            out += ["", "## AMG and abort, every seed (change of the wall time, per cent)", "",
                    "| Deck | Models | Arm | " + " | ".join(f"Seed {i}" for i in seed_ids) + " |",
                    "|---|---|---|" + "---:|" * len(seed_ids)] + seeds
        top = len(out)
        out += ["", "## Every run", "",
                "Change = wall time against the mean of the deck's default runs. Failed attempts = time-step "
                "attempts that ended in a linear-solver failure / a Newton failure and were cut (attempts the "
                "abort model gave up are counted under give-ups, not here). AMG picks changed = AMG rebuilds "
                "where the AMG model picked another setting than Flow's default (prolongation damping 1.0, "
                "coarsening target 1200), of the rebuilds it decided.", ""] + self.every_run()
        return "\n".join(out).rstrip() + "\n", "\n".join(out[:top]) + "\n"


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if len(args) != 1:
        sys.exit(__doc__)
    folder = Folder(args[0])
    if not folder.jobs:
        sys.exit(0)   # a folder without a plan (single runs of bench/run_one.sh): no table
    whole, top = folder.text()
    path = os.path.join(folder.out, "TABLE.md")
    with open(path + ".new", "w") as f:
        f.write(whole)
    os.replace(path + ".new", path)
    if "--print-all" in sys.argv:
        print(whole, end="")
    elif "--print" in sys.argv:
        print(top + f"\nEvery run with its iteration counts: {path}")


if __name__ == "__main__":
    main()
