#!/usr/bin/env python3
"""Keeps the record of the training runs: what ran, with which code, settings and data, and what came of it (decision 0046).

    tool/training/runs.py start RUN SCRIPT       tool/kaggle.sh calls it when it pushes a run: writes runs/RUN.json
    tool/training/runs.py end RUN STATUS         and when the run has ended and its output is in models/kaggle/RUN
    tool/training/runs.py note RUN FIELD=TEXT... what came of a run, by hand: model, trained_on, outcome, decision (0044) and
                                                 packs (asr-nl-3@asr-6,asr-uk-3@asr-6: the packs made from it and their release)
    tool/training/runs.py table                  writes README.md from runs/*.json (start, end and note do it too)
    tool/training/runs.py check                  part of the quality gate: README.md is up to date, every training that ended says
                                                 what came of it, and no script downloads anything without a fixed version
    tool/training/runs.py prelude                prints what tool/kaggle.sh puts before a script

Commit runs/RUN.json, scripts/ and README.md with the change they belong to. Uses the standard library only.
"""
import datetime
import hashlib
import json
import os
import re
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
RUNS, SCRIPTS, SOURCES, README = HERE / "runs", HERE / "scripts", HERE / "sources.json", HERE / "README.md"
KAGGLE = ROOT / "models" / "kaggle"
BY_HAND = ("model", "trained_on", "outcome", "decision", "packs")
# Lines of a log that say how much a run was trained on, and which mix of the weights its development sets chose.
AMOUNTS = re.compile(
    r"^((\w\w )?(fleurs|cv|rehearsal|parliament|vox)[- ]?train.* clips .* h$|(\S+ )?\d+ pairs ready$|\S+ \d+ human translations.*"
    r"|(COLLECTING|TEACHING)-DONE.*|talk-train-\S+ \d+ clips.*|\S+ \d+ pairs turned round, \d+ kept|\S+ \S+ \d+ of \d+ pairs dropped.*|(\w\w )?best on dev \S+)")
WEIGHTS = ("*.nemo", "*.pt", "*.safetensors", "*.tsv.gz", "*.tar")


PRELUDE_ENDS = "# ---- the script ----\n"


def git(*args):
    return subprocess.run(["git", "-C", str(ROOT), *args], capture_output=True, text=True).stdout


def write(path, text):
    """In one step: several runs may end at once, and each reads the records of all."""
    part = path.with_name(f".{path.name}.{os.getpid()}")
    part.write_text(text)
    part.replace(path)


def now():
    return datetime.datetime.now().astimezone().isoformat(timespec="minutes")


def load(run):
    path = RUNS / f"{run}.json"
    return json.loads(path.read_text()) if path.exists() else None


def save(record):
    RUNS.mkdir(exist_ok=True)
    write(RUNS / f"{record['run']}.json", json.dumps(record, indent=1, ensure_ascii=False) + "\n")


def kind(script, settings):
    """What a run is for. Only a training must say what came of it."""
    name = Path(script).name
    if "LIMIT" in settings:
        return "trial"
    if name == "finetune_kaggle.py" and settings.get("STAGE") == "data":
        return "data"
    if name in ("train_kaggle.py", "slovak_train_kaggle.py") or name == "finetune_kaggle.py" and "EVALUATE" not in settings \
            or name == "distill_kaggle.py" and "train" in settings.get("STAGE", "teach"):
        return "training"
    if name in ("distill_kaggle.py", "slovak_data_kaggle.py", "used_pieces_kaggle.py", "label_kaggle.py"):
        return "data"
    return "export" if "export" in name else "measuring"


def start(run, script):
    """Reads what tool/kaggle.sh pushed, not SCRIPT as it is now: a run may have waited for hours for a free place. A script that no
    commit holds is kept."""
    kernel = KAGGLE / run / "kernel"
    head, _, text = (kernel / "train.py").read_text().partition(PRELUDE_ENDS)
    settings = dict(re.findall(r"^os\.environ\['(.*?)'\] = '(.*)'$", head.split("\nSOURCES = ")[0], re.M))
    meta = json.loads((kernel / "kernel-metadata.json").read_text())
    path = (ROOT / script).resolve().relative_to(ROOT)
    record = {"run": run, "kind": kind(path, settings), "script": str(path)}
    commits = git("log", "--format=%h", "--abbrev=7", "-50", "--", str(path)).split()
    same = next((c for c in commits if git("show", f"{c}:{path}").strip() == text.strip()), None)
    record["commit"] = same or git("rev-parse", "--short=7", "HEAD").strip()
    if not same:
        SCRIPTS.mkdir(exist_ok=True)
        text = text.strip() + "\n"
        saved = SCRIPTS / f"{path.stem}-{hashlib.sha256(text.encode()).hexdigest()[:12]}.py"
        write(saved, text)
        record["saved_script"] = f"scripts/{saved.name}"
    sources = meta.get("kernel_sources", []) + meta.get("dataset_sources", [])
    record |= {"settings": settings, "uses": [re.sub("^.*/(tradai-)?", "", x) for x in sources],
               "machine": "GPU" if meta["enable_gpu"] else "CPU", "pushed": now()}
    before = load(run)
    if before:  # pushed again under the same name
        record["earlier"] = before.pop("earlier", []) + [before]
    save(record)


def end(run, status):
    record, folder = load(run), KAGGLE / run
    if record is None:
        raise SystemExit(f"no record of {run}: it was pushed without tool/training/runs.py start")
    record["ended"], record["result"] = now(), next((w for w in ("complete", "error", "cancel") if w in status.lower()), "unknown")
    log = folder / f"tradai-{run}.log"
    try:
        lines = json.loads(log.read_text())
    except (OSError, ValueError):
        lines = []
    if lines:
        record["hours"] = round(lines[-1]["time"] / 3600, 2)
        text = [x.strip() for x in "".join(x["data"] for x in lines).split("\n")]
        record["amounts"] = list(dict.fromkeys(x for x in text if AMOUNTS.match(x)))
    noted = folder / "sources.jsonl"
    if noted.exists():
        record["sources"] = dict(sorted(json.loads(x) for x in noted.read_text().splitlines()))
    record["files"] = {str(f.relative_to(folder)): digest(f) for pattern in WEIGHTS for f in sorted(folder.rglob(pattern))}
    save(record)


def digest(file):
    found = hashlib.sha256()
    with open(file, "rb") as f:
        while block := f.read(1 << 20):
            found.update(block)
    return found.hexdigest()


def note(run, *pairs):
    record = load(run)
    if record is None:
        raise SystemExit(f"no record of {run}")
    for pair in pairs:
        field, _, value = pair.partition("=")
        if field not in BY_HAND:
            raise SystemExit(f"{field} is not one of {', '.join(BY_HAND)}")
        record[field] = dict(x.split("@") for x in value.split(",")) if field == "packs" else value
    save(record)


# ---- the table ----

INTRO = """# Training log

Every run that trained, measured or prepared a model of this project on Kaggle: with which code, settings and data, and what came
of it. **`tool/training/runs.py` writes this file from [`runs/`](runs/); do not edit it.** Why it works this way:
[decision 0046](../../_agents/decisions/0046-every-training-run-is-recorded.md); how to record a run: [`DEVELOP.md`](../../DEVELOP.md#training-runs).

- A run's name leads to its record: all settings, the runs it builds on, the exact version of each source, and the SHA-256 of the weights
  and texts it made. Those files are not in the repository: they are in `models/kaggle/RUN` of the machine that ran it.
- The number of a run is not that of a pack: the pack `asr-nl-3` comes from the run `asr-nluk-2`.
- **Code** is the commit whose script ran, or a copy of the script when it was not committed.
- **Hours** are those on Kaggle's machine, without the wait for it. Two T4s work side by side and count once.
"""


def cell(text):
    return str(text or "").replace("|", "\\|").replace("\n", " ")


def table(head, rows):
    return "\n".join([f"| {' | '.join(head)} |", f"|{' --- |' * len(head)}", *(f"| {' | '.join(map(cell, r))} |" for r in rows)]) + "\n"


def render():
    runs = sorted((json.loads(p.read_text()) for p in RUNS.glob("*.json")), key=lambda r: (r["pushed"], r["run"]), reverse=True)
    sources = json.loads(SOURCES.read_text())
    link = lambda r: f"[`{r['run']}`](runs/{r['run']}.json)"
    code = lambda r: f"[copy]({r['saved_script']})" if "saved_script" in r else f"`{r['commit']}`"
    settings = lambda r: f"`{' '.join(f'{k}={v}' for k, v in r['settings'].items())}`" if r["settings"] else ""
    decision = lambda r: f"[{r['decision']}](../../{decision_file(r['decision'])})" if r.get("decision") else ""
    result = lambda r: r.get("result", "not ended")
    hours = lambda r: f"{r['hours']:.1f} {r['machine']}" if "hours" in r else r["machine"]
    packs = [(f"`{pack}`", release, r.get("model"), r.get("trained_on"), link(r), decision(r)) for r in runs for pack, release in r.get("packs", {}).items()]
    of = lambda *kinds: [r for r in runs if r["kind"] in kinds]
    used = {}
    for r in of("training", "data"):
        for name, version in r.get("sources", {}).items():
            used.setdefault(name, []).append(r["run"])
    rows = [(f"[{n.removeprefix('datasets/')}](https://huggingface.co/{n}/tree/{s['revision']})", "data" if n.startswith("datasets/") else "model",
             f"`{s['revision'][:7]}`", s["licence"], len(used.get(n, []))) for n, s in sources["huggingface"].items()]
    rows += [(f"[{s['name']}]({u})", "file", f"`{s['sha256'][:7]}`", s["licence"], len(used.get(u, []))) for u, s in sources["files"].items()]
    rows += [(f"[{s['name']}]({u})", "data", "changes every week; each run notes a checksum", s["licence"],
              len({r for n, found in used.items() if n.startswith(u) for r in found})) for u, s in sources["changing"].items()]
    return "\n".join([
        INTRO,
        "## Packs made from these runs\n",
        table(["Pack", "Release", "Model", "Trained on", "Run", "Decision"], packs),
        "## Training runs\n",
        table(["Run", "Pushed", "Hours", "Settings", "Model", "Trained on", "What came of it", "Decision", "Code"],
              [(link(r), r["pushed"][:10], hours(r), settings(r), r.get("model"), r.get("trained_on"),
                r.get("outcome") or result(r), decision(r), code(r)) for r in of("training")]),
        "## Runs that made training data\n",
        table(["Run", "Pushed", "Hours", "Settings", "What it made", "Code"],
              [(link(r), r["pushed"][:10], hours(r), settings(r), r.get("outcome") or result(r), code(r)) for r in of("data")]),
        "## Exports, measurements and trials\n",
        table(["Run", "Pushed", "Hours", "Kind", "Settings", "Builds on", "Result", "Code"],
              [(link(r), r["pushed"][:10], hours(r), r["kind"], settings(r), ", ".join(r["uses"]), r.get("outcome") or result(r), code(r))
               for r in of("export", "measuring", "trial")]),
        "## Data and models used\n",
        "The versions in [`sources.json`](sources.json), which every run downloads. The last column counts the training and data runs that used each.\n",
        table(["Source", "Kind", "Version", "Licence", "Runs"], rows)])


def decision_file(number):
    found = sorted((ROOT / "_agents" / "decisions").glob(f"{number}-*.md"))
    if not found:
        raise SystemExit(f"there is no decision {number}")
    return found[0].relative_to(ROOT)


# ---- the check ----

def calls(text, name):
    """Every call of [name] in a script, with what is between its parentheses."""
    for m in re.finditer(rf"(?<!import )\b{name}\(", text):
        depth, i = 1, m.end()
        while depth:
            depth += {"(": 1, ")": -1}.get(text[i], 0)
            i += 1
        yield text[m.end(): i - 1]


def check():
    wrong = []
    for path in sorted(RUNS.glob("*.json")):
        r = json.loads(path.read_text())
        if r["kind"] == "training" and "ended" in r:
            wrong += [f"runs/{path.name}: say {field} with tool/training/runs.py note" for field in ("model", "trained_on", "outcome") if not r.get(field)]
        if "saved_script" in r and not (HERE / r["saved_script"]).exists():
            wrong.append(f"runs/{path.name}: {r['saved_script']} is missing")
    sources = json.loads(SOURCES.read_text())
    wrong += [f"sources.json: {n} needs a full revision and a licence" for n, s in sources["huggingface"].items()
              if not re.fullmatch("[0-9a-f]{40}", s["revision"]) or not s["licence"]]
    for path in sorted((ROOT / "tool").glob("*/*_kaggle.py")):
        text, name = path.read_text(), path.relative_to(ROOT)
        if "resolve/main" in text:
            wrong.append(f"{name}: downloads resolve/main; use hub()")
        for function in ("snapshot_download", "hf_hub_download"):
            wrong += [f"{name}: {function} without revision=pinned()" for c in calls(text, function) if "revision=" not in c]
        wrong += [f"{name}: from_pretrained({c}) downloads the latest version; give it a folder" for c in calls(text, "from_pretrained")
                  if c.split(",")[0] != "folder"]
    if not wrong and README.read_text() != render():
        wrong.append("README.md is old: run tool/training/runs.py table")
    if wrong:
        raise SystemExit("training runs:\n" + "\n".join(wrong))
    print("training runs: ok")


def main(command="", *args):
    if command == "prelude":
        print(f"SOURCES = {json.loads(SOURCES.read_text())!r}")
        print((HERE / "kaggle_prelude.py").read_text(), end="")
    elif command == "check":
        check()
    elif command in ("start", "end", "note", "table"):
        if command != "table":
            {"start": start, "end": end, "note": note}[command](*args)
        write(README, render())
    else:
        raise SystemExit(__doc__)


if __name__ == "__main__":
    main(*sys.argv[1:])
