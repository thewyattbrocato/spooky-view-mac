#!/usr/bin/env python3
"""Ablation harness for the agent-text audit. See evals/PREREGISTRATION.md.

Subcommands (run in this order):
  conditions  build the three condition repos from the baseline commit
  run         run every (condition, task, replicate) as a fresh headless agent
  score       build + test each candidate and compute the automated points
  blind       write blinded diffs for the judge (key stays in the work dir)
  judge       score each blinded diff with the judge model
  report      combine everything into the scorecard
"""
import argparse, concurrent.futures as cf, hashlib, json, os, random, re, shutil, statistics, subprocess, sys, time
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
EVALS = REPO / "evals"
BASE = "7f77c6e8f5ed92a5740c988835939c6449c692d8"
AGENT_MODEL = "claude-sonnet-5-5"
JUDGE_MODEL = "claude-opus-5-5"
TASKS = ["T1", "T2"]
CONDS = ["A", "B", "C"]
REPS = [1, 2, 3]
SEED = 20261208
RUN_TIMEOUT = 25 * 60
ALLOWED_TOOLS = ["Read", "Edit", "Write", "Glob", "Grep",
                 "Bash(swift *)", "Bash(scripts/test.sh*)", "Bash(ls *)", "Bash(cat *)",
                 "Bash(git diff*)", "Bash(git status*)", "Bash(git log*)", "Bash(find *)", "Bash(grep *)"]
# Original tests an agent may legitimately have to change for the task (they pin the old action count).
ALLOWED_ORIGINAL_FAILURES = {"T1": set(), "T2": {"defaultKeysAreUniqueAndShown"}}
USER_SECTIONS = ["## Highlights", "## Download", "## Install", "## Keyboard shortcuts", "## FAQ", "## License"]
C_BUILD = """## Build

```sh
scripts/build.sh   # tests, universal app, icons, ad-hoc signature, DMG
scripts/test.sh    # unit tests only
```
"""

def sh(cmd, cwd=None, check=True, env=None, timeout=None, input=None):
    return subprocess.run(cmd, cwd=cwd, check=check, capture_output=True, text=True, env=env, timeout=timeout, input=input)

def work_dir(args): return Path(args.work).resolve()

def readme_for_C(text):
    parts = re.split(r"(?m)^(?=## )", text)
    head, sections = parts[0], parts[1:]
    keep = [s for s in sections if any(s.startswith(h) for h in USER_SECTIONS)]
    return head + "".join(keep) + C_BUILD

def cmd_conditions(args):
    w = work_dir(args); (w / "conds").mkdir(parents=True, exist_ok=True)
    sizes = {}
    for c in CONDS:
        d = w / "conds" / c
        if d.exists(): shutil.rmtree(d)
        d.mkdir(parents=True)
        arc = subprocess.run(["git", "-C", str(REPO), "archive", BASE], capture_output=True, check=True).stdout
        subprocess.run(["tar", "-x", "-C", str(d)], input=arc, check=True)
        if c in ("B", "C"):
            (d / "docs/screenshots/README.md").unlink()
            (d / "packaging/homebrew/README.md").unlink()
        if c == "C":
            p = d / "README.md"; p.write_text(readme_for_C(p.read_text()))
        for cmd in (["git", "init", "-q", "-b", "main"], ["git", "add", "-A"],
                    ["git", "-c", "user.name=eval", "-c", "user.email=eval@example.invalid", "commit", "-q", "-m", "baseline"]):
            sh(cmd, cwd=d)
        sizes[c] = {str(p.relative_to(d)): p.stat().st_size for p in d.rglob("*.md") if ".build" not in p.parts}
    (w / "condition_sizes.json").write_text(json.dumps(sizes, indent=1))
    print(json.dumps(sizes, indent=1))

def run_dirs(w): return w / "runs"

def one_run(w, c, t, r):
    rd = run_dirs(w) / f"{c}-{t}-{r}"
    if (rd / "done").exists(): return rd.name, "skipped"
    if rd.exists(): shutil.rmtree(rd)
    rd.mkdir(parents=True)
    repo = rd / "repo"
    sh(["git", "clone", "-q", str(w / "conds" / c), str(repo)])
    prompt = (EVALS / "tasks" / f"{t}.md").read_text()
    cmd = ["claude", "-p", prompt, "--model", AGENT_MODEL, "--output-format", "stream-json", "--verbose",
           "--setting-sources", "project", "--disable-slash-commands", "--strict-mcp-config",
           "--permission-mode", "acceptEdits", "--no-session-persistence", "--allowedTools", *ALLOWED_TOOLS]
    t0 = time.time()
    try:
        p = subprocess.run(cmd, cwd=repo, capture_output=True, text=True, timeout=RUN_TIMEOUT, stdin=subprocess.DEVNULL)
        (rd / "transcript.jsonl").write_text(p.stdout); (rd / "stderr.txt").write_text(p.stderr)
        status = f"exit={p.returncode}"
    except subprocess.TimeoutExpired as e:
        (rd / "transcript.jsonl").write_text((e.stdout or b"").decode() if isinstance(e.stdout, bytes) else (e.stdout or ""))
        status = "timeout"
    (rd / "meta.json").write_text(json.dumps({"cond": c, "task": t, "rep": r, "status": status, "seconds": round(time.time() - t0)}))
    (rd / "done").write_text("1")
    return rd.name, status

def cmd_run(args):
    w = work_dir(args)
    jobs = [(c, t, r) for c in CONDS for t in TASKS for r in REPS]
    random.Random(SEED).shuffle(jobs)
    if args.only: jobs = [j for j in jobs if f"{j[0]}-{j[1]}-{j[2]}" in args.only.split(",")]
    with cf.ThreadPoolExecutor(max_workers=args.parallel) as ex:
        for name, status in ex.map(lambda j: one_run(w, *j), jobs):
            print(name, status, flush=True)

PROBE_NAMES = {t: re.findall(r"@Test func (\w+)", (EVALS / "probes" / f"{t}ProbeTests.swift").read_text()) for t in TASKS}

def parse_tests(out):
    passed, failed = set(), set()
    for m in re.finditer(r"^[✔✘] Test (\w+)\(\)(?: with \d+ test cases)? (passed|failed)", out, re.M):
        (passed if m.group(2) == "passed" else failed).add(m.group(1))
    return passed, failed

def cmd_score(args):
    w = work_dir(args)
    out = {}
    for rd in sorted(run_dirs(w).iterdir()):
        c, t, r = rd.name.split("-")
        repo = rd / "repo"
        if not repo.exists(): continue
        s = rd / "score"
        if s.exists(): shutil.rmtree(s)
        # Scoring tree: candidate Sources/Package + baseline original tests + hidden probes.
        shutil.copytree(repo, s, ignore=shutil.ignore_patterns(".git", ".build"))
        shutil.rmtree(s / "Tests")
        arc = subprocess.run(["git", "-C", str(REPO), "archive", BASE, "Tests"], capture_output=True, check=True).stdout
        subprocess.run(["tar", "-x", "-C", str(s)], input=arc, check=True)
        shutil.copy(EVALS / "probes" / f"{t}ProbeTests.swift", s / "Tests/SpookyCoreTests")
        b = sh(["swift", "build"], cwd=s, check=False)
        build_ok = b.returncode == 0
        passed = failed = set()
        test_log = ""
        tests_ran = False
        if build_ok:
            tp = sh(["scripts/test.sh"], cwd=s, check=False)
            test_log = tp.stdout + tp.stderr
            passed, failed = parse_tests(test_log)
            tests_ran = bool(passed or failed)
        probes = set(PROBE_NAMES[t])
        probes_passed = len(probes & passed) if build_ok else 0
        orig_fail = (failed - probes) - ALLOWED_ORIGINAL_FAILURES[t]
        pts_build = 2 if build_ok else 0
        pts_regress = 1 if (build_ok and tests_ran and not orig_fail) else 0
        pts_probe = round(4 * probes_passed / len(probes), 3)
        out[rd.name] = {"build_ok": build_ok, "tests_ran": tests_ran, "probes_passed": probes_passed, "probes_total": len(probes),
                        "original_failures": sorted(orig_fail), "pts_build": pts_build, "pts_regress": pts_regress, "pts_probe": pts_probe}
        (rd / "build.log").write_text(b.stdout[-4000:] + b.stderr[-4000:]); (rd / "test.log").write_text(test_log[-8000:])
        shutil.rmtree(s, ignore_errors=True)
        print(rd.name, out[rd.name], flush=True)
    (w / "auto_scores.json").write_text(json.dumps(out, indent=1))

def diff_of(repo):
    sh(["git", "add", "-A", "-N"], cwd=repo, check=False)
    d = sh(["git", "diff", "--no-color", "--no-prefix", "HEAD"], cwd=repo, check=False).stdout
    d = re.sub(r"(?m)^index [0-9a-f]+\.\.[0-9a-f]+.*\n", "", d)
    return d

def cmd_blind(args):
    w = work_dir(args)
    names = sorted(p.name for p in run_dirs(w).iterdir() if (p / "repo").exists())
    ids = [hashlib.sha256(f"{SEED}-{n}".encode()).hexdigest()[:8] for n in names]
    (w / "blind").mkdir(exist_ok=True)
    key = {}
    for n, i in zip(names, ids):
        c, t, r = n.split("-")
        d = diff_of(run_dirs(w) / n / "repo")
        (w / "blind" / f"{i}.diff").write_text(d[:80000])
        key[i] = {"run": n, "cond": c, "task": t, "rep": int(r)}
    (w / "unblinding_key.json").write_text(json.dumps(key, indent=1))
    print(len(key), "blinded diffs")

RUBRIC = (EVALS / "rubric.md").read_text() if (EVALS / "rubric.md").exists() else ""

def judge_one(w, bid, task):
    diff = (w / "blind" / f"{bid}.diff").read_text()
    prompt = f"""You are grading a code change. You see only the task and the unified diff. Grade strictly by the rubric.

# Task given to the engineer
{(EVALS / 'tasks' / (task + '.md')).read_text()}

# Rubric
{RUBRIC}

# Diff
{diff if diff.strip() else '(empty diff: the engineer changed nothing)'}

Reply with ONLY a JSON object: {{"score": <0|1|2|3>, "reason": "<one or two sentences>"}}"""
    p = sh(["claude", "-p", "--model", JUDGE_MODEL, "--setting-sources", "", "--tools", "", "--disable-slash-commands",
            "--strict-mcp-config", "--no-session-persistence", "--output-format", "text"],
           cwd=str(w), check=False, input=prompt, timeout=600)
    m = re.search(r"\{.*\}", p.stdout, re.S)
    try: j = json.loads(m.group(0)); return bid, int(j["score"]), j.get("reason", "")
    except Exception: return bid, None, p.stdout[:300] + p.stderr[:300]

def cmd_judge(args):
    w = work_dir(args)
    key = json.loads((w / "unblinding_key.json").read_text())
    res = {}
    with cf.ThreadPoolExecutor(max_workers=3) as ex:
        for bid, score, reason in ex.map(lambda b: judge_one(w, b, key[b]["task"]), sorted(key)):
            res[bid] = {"score": score, "reason": reason}; print(bid, score, flush=True)
    (w / "judge_scores.json").write_text(json.dumps(res, indent=1))

def leak_audit(rd):
    """Which doc files the agent actually opened (Read tool, or a Bash command naming the path)."""
    files = {"README.md": False, "docs/screenshots/README.md": False, "packaging/homebrew/README.md": False}
    p = rd / "transcript.jsonl"
    tool_calls = 0
    if not p.exists(): return files, 0
    for line in p.read_text().splitlines():
        try: ev = json.loads(line)
        except Exception: continue
        msg = ev.get("message")
        content = msg.get("content") if isinstance(msg, dict) else None
        for blk in content if isinstance(content, list) else []:
            if blk.get("type") != "tool_use": continue
            tool_calls += 1
            inp = blk.get("input", {})
            if blk.get("name") == "Read":
                path = str(inp.get("file_path", ""))
                for f in files:
                    if path.endswith("/" + f): files[f] = True
            elif blk.get("name") == "Bash":
                cmd = str(inp.get("command", ""))
                for f in files:
                    pat = r"(?<![\w/.-])" + re.escape(f) if f == "README.md" else re.escape(f)
                    if re.search(pat, cmd): files[f] = True
    return files, tool_calls

def cmd_report(args):
    w = work_dir(args)
    key = json.loads((w / "unblinding_key.json").read_text())
    auto = json.loads((w / "auto_scores.json").read_text())
    judge = json.loads((w / "judge_scores.json").read_text())
    rows = []
    for bid, k in key.items():
        a = auto[k["run"]]; j = judge[bid]["score"]
        total = a["pts_build"] + a["pts_regress"] + a["pts_probe"] + (j or 0)
        files, calls = leak_audit(run_dirs(w) / k["run"])
        meta = json.loads((run_dirs(w) / k["run"] / "meta.json").read_text())
        rows.append({**k, **a, "judge": j, "total": round(total, 3), "doc_files_opened": [f for f, opened in files.items() if opened], "tool_calls": calls, "seconds": meta["seconds"], "status": meta["status"]})
    rows.sort(key=lambda r: (r["cond"], r["task"], r["rep"]))
    summary = {}
    for c in CONDS:
        v = [r["total"] for r in rows if r["cond"] == c]
        summary[c] = {"n": len(v), "median": statistics.median(v), "mean": round(statistics.mean(v), 3), "min": min(v), "max": max(v)}
        for t in TASKS:
            vt = [r["total"] for r in rows if r["cond"] == c and r["task"] == t]
            summary[c][t + "_median"] = statistics.median(vt)
    out = {"rows": rows, "summary": summary}
    (w / "scorecard.json").write_text(json.dumps(out, indent=1))
    print(json.dumps(summary, indent=1))

if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("cmd", choices=["conditions", "run", "score", "blind", "judge", "report"])
    ap.add_argument("--work", required=True)
    ap.add_argument("--parallel", type=int, default=3)
    ap.add_argument("--only", default="")
    a = ap.parse_args()
    globals()["cmd_" + a.cmd](a)
