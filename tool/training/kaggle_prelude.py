# tool/kaggle.sh puts this before every script it pushes, after SOURCES, the content of tool/training/sources.json.
# It fixes the version of everything a run downloads, and notes what it used for the record (tool/training/runs.py).
import hashlib
import json
import os
from pathlib import Path


def _note(source, version):
    with open(os.environ.get("SOURCES_NOTED", "/kaggle/working/sources.jsonl"), "a") as f:
        f.write(json.dumps([source, version]) + "\n")


def pinned(repo):
    """The revision to download of a Hugging Face repository; a data set's name starts with datasets/."""
    if repo not in SOURCES["huggingface"]:  # noqa: F821
        raise RuntimeError(f"{repo} is not in tool/training/sources.json: read its licence, then add it with its revision")
    revision = SOURCES["huggingface"][repo]["revision"]  # noqa: F821
    _note(repo, revision)
    return revision


def hub(repo):
    """The address of the files of a Hugging Face repository, at its fixed revision."""
    return f"https://huggingface.co/{repo}/resolve/{pinned(repo)}"


def checked(url, data):
    """[data], the bytes or the Path of a file downloaded from [url], which has no revisions. Stops if it is not the file it was
    when sources.json was written; what changes every week (Tatoeba) is only noted."""
    digest = hashlib.sha256()
    if isinstance(data, Path):
        with open(data, "rb") as f:
            while block := f.read(1 << 20):
                digest.update(block)
    else:
        digest.update(data)
    if url.startswith("https://huggingface.co/"):
        return data
    known = SOURCES["files"].get(url)  # noqa: F821
    if known is None and not any(url.startswith(u) for u in SOURCES["changing"]):  # noqa: F821
        raise RuntimeError(f"{url} is not in tool/training/sources.json: read its licence, then add it")
    if known and known["sha256"] != digest.hexdigest():
        raise RuntimeError(f"{url} has changed: {digest.hexdigest()}, not {known['sha256']}")
    _note(url, f"sha256:{digest.hexdigest()}")
    return data


# ---- the script ----
