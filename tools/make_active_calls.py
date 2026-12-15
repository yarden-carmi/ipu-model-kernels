"""Every kernel call in use by a model's current plan, with that kernel version's cycles at that call
and the mathematical operation it computes (formula, derived by formulas.py from the call's chain).
Reads the live kernelgen DB read-only (mode=ro); writes a new sqlite file (argv[1]).
Usage: python3 make_active_calls.py out.sqlite     (formulas.py must sit next to this script)"""
import collections
import os
import sqlite3
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from formulas import call_formula  # noqa: E402

LIVE = "file:/data/yarden/kernelgen/ipu-model-kernels/db/kernelgen-v330.sqlite?mode=ro"
BOARD_ONLY_FROM = "2026-12-07 12:09:00"  # UTC: the loop ran board-only from here
out = sys.argv[1]
src = sqlite3.connect(LIVE, uri=True)
LAST_RUN = """(SELECT ch.{col} FROM [check] ch WHERE ch.kernel_version_id = kv.id AND ch.kind = 'run'
               AND ch.subject = 'call:' || g.call_id AND ch.ok = 1 ORDER BY ch.id DESC LIMIT 1)"""
rows = src.execute(f"""
SELECT m.id, m.repo, m.category, ms.plan_id, g.seq, g.repeat, g.call_id, c.text,
       k.name, kv.id, kv.version, kv.commit_sha, kv.words, gs.cycles,
       {LAST_RUN.format(col='cycles')}, {LAST_RUN.format(col='id')}, {LAST_RUN.format(col='at')}, gs.sol_gap,
       ms.status, k.kind
FROM model_summary ms JOIN model m ON m.id = ms.model_id
JOIN group_status gs ON gs.plan_id = ms.plan_id
JOIN plan_group g ON g.id = gs.group_id
JOIN call c ON c.id = g.call_id
JOIN kernel_version kv ON kv.id = gs.kernel_version_id
JOIN kernel k ON k.id = kv.kernel_id
WHERE m.excluded_reason IS NULL AND gs.status = 'on_chip'
ORDER BY m.repo, g.seq""").fetchall()


def i(x):
    return None if x is None else int(x)


def t(x):
    return None if x is None else time.strftime("%Y-%m-%d %H:%M:%S", time.gmtime(x))


formula_of = {}  # call_id -> (formula, source)
for r in rows:
    if r[6] not in formula_of:
        formula_of[r[6]] = call_formula(r[7])

out_rows = []
for r in rows:
    at = t(r[16])
    era = ("board-only" if at and at >= BOARD_ONLY_FROM else
           f"before board-only ({BOARD_ONLY_FROM[:16]}): may be the emulator count")
    base, _, var = r[1].partition(":")
    f, fs = formula_of[r[6]]
    out_rows.append((*r[:13], i(r[13]), i(r[14]), r[15], at, r[17], era, base, var or "whole", r[18], f, fs))

# one row per kernel: its formula is the one most of its calls share
by_kernel = collections.defaultdict(collections.Counter)
kmeta = collections.defaultdict(lambda: [set(), set(), None])
for r, o in zip(rows, out_rows):
    by_kernel[r[8]][(o[-2], o[-1])] += 1
    kmeta[r[8]][0].add(r[1])
    kmeta[r[8]][1].add(r[6])
    kmeta[r[8]][2] = r[19]
kernels = []
for k, cnt in by_kernel.items():
    (f, fs), _ = cnt.most_common(1)[0]
    kernels.append((k, kmeta[k][2], f, fs, len(cnt), len(kmeta[k][1]), len(kmeta[k][0])))
kernels.sort()

dst = sqlite3.connect(out)
dst.executescript("""
CREATE TABLE kernel_call (
  model_id INTEGER, model TEXT, category TEXT, plan_id INTEGER,
  seq INTEGER,              -- the call's place in the model's data path
  repeat INTEGER,           -- how many times the model runs this call
  call_id INTEGER, call TEXT,
  kernel TEXT, kernel_version_id INTEGER, version INTEGER, commit_sha TEXT, program_words INTEGER,
  cycles INTEGER,           -- KERNEL_CYCLES of this kernel version at this call, as the plan uses it
  card_check_cycles INTEGER,-- the latest passing run check of this version at this call
  card_check_id INTEGER, card_check_at TEXT,
  sol_gap REAL,             -- cycles over the call's speed of light
  check_era TEXT, base_model TEXT, variant TEXT, model_state TEXT,
  formula TEXT,             -- the mathematical operation this call computes
  formula_source TEXT       -- chain (from the call's chain ops), aten (from its aten records), fallback (chain op names)
);
CREATE TABLE kernel (
  kernel TEXT PRIMARY KEY, kind TEXT,
  formula TEXT,             -- the operation most of its calls compute
  formula_source TEXT,
  formulas INTEGER,         -- how many different formulas its calls have
  calls INTEGER, models INTEGER
);
CREATE TABLE info (key TEXT, value TEXT);
""")
dst.executemany("INSERT INTO kernel_call VALUES (" + ",".join("?" * 24) + ")", out_rows)
dst.executemany("INSERT INTO kernel VALUES (?,?,?,?,?,?,?)", kernels)
dst.executescript("""
CREATE INDEX kc_model ON kernel_call(model);
CREATE INDEX kc_call ON kernel_call(call_id);
CREATE VIEW per_model AS
  SELECT model, COUNT(*) AS calls, SUM(cycles * repeat) AS cycles_total FROM kernel_call GROUP BY model;
CREATE VIEW distinct_kernel_call AS
  SELECT kernel, kernel_version_id, call_id, call, formula, cycles, COUNT(DISTINCT model) AS models
  FROM kernel_call GROUP BY kernel_version_id, call_id;
CREATE VIEW per_base_model AS SELECT base_model, model_state, COUNT(DISTINCT variant) AS variants, COUNT(*) AS calls, SUM(cycles * repeat) AS cycles_total FROM kernel_call GROUP BY base_model;
""")
nbase = len({o[19] for o in out_rows})
bstate = {}
for o in out_rows:  # a base model is active if any of its plans is
    bstate[o[19]] = "active" if o[21] == "active" or bstate.get(o[19]) == "active" else o[21]
states = collections.Counter(bstate.values())
fb = sum(1 for k in kernels if k[3] == "fallback")
dst.executemany("INSERT INTO info VALUES (?,?)", [
    ("made_at_utc", time.strftime("%Y-%m-%d %H:%M:%S", time.gmtime())),
    ("source", "kernelgen-v330.sqlite read-only: the current plan of every non-excluded model, its groups on chip"),
    ("cycles", "KERNEL_CYCLES (words) on the FPGA card (fpga-v2.2)"),
    ("check_era", f"card_check_at on or after {BOARD_ONLY_FROM[:16]} UTC = the loop ran board-only; earlier checks may be emulator counts (equal to the card by design)"),
    ("models", f"{nbase} base models ({states.get('active', 0)} active, {states.get('complete', 0)} complete); "
               f"LLMs add prefill/decode variants as their own plans: {len({o[3] for o in out_rows})} plans"),
    ("formula", "mathematical operation of each call, derived from its chain ops and params (tools/formulas.py); "
                f"{fb} of {len(kernels)} kernels fall back to the chain op names")])
dst.commit()
print(len(out_rows), "rows;", len(kernels), "kernels;", fb, "fallback kernels")
