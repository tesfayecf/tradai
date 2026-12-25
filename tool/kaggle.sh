#!/usr/bin/env bash
# Runs a training script on a free Kaggle T4 and brings its results back to models/kaggle/RUN.
#
#   tool/kaggle.sh RUN SCRIPT.py [NAME=VALUE ...]
#   tool/kaggle.sh lid-1 tool/lid/train_kaggle.py STEPS=7000
#   tool/kaggle.sh asr-nl-1 tool/nemo/finetune_kaggle.py LANGUAGE_CODE=nl HOURS=3.5
#
# NAME=VALUE pairs become environment variables of the script. The kernel is private and downloads
# public data only. Needs ~/.kaggle/access_token of a phone-verified account (30 GPU hours a week, two
# kernels at a time: it waits for a free place) and the Kaggle CLI (VIRTUAL_ENV=.sdk/lid-venv uv pip install kaggle). Run it in tmux.
# WATCH=1 only waits for a run that was already pushed.
set -euo pipefail
cd "$(dirname "$0")/.."
run=${1:?usage: tool/kaggle.sh RUN SCRIPT.py [NAME=VALUE ...]}; script=${2:?missing the script}; shift 2
kaggle=$PWD/.sdk/lid-venv/bin/kaggle; user=${KAGGLE_USER:-tesfa99}
slug="tradai-$run"; work="models/kaggle/$run"
mkdir -p "$work/kernel"
{ echo "import os"; for pair in "$@"; do echo "os.environ['${pair%%=*}'] = '${pair#*=}'"; done; cat "$script"; } > "$work/kernel/train.py"
cat > "$work/kernel/kernel-metadata.json" <<J
{"id":"$user/$slug","title":"$slug","code_file":"train.py","language":"python","kernel_type":"script",
 "is_private":true,"enable_gpu":true,"enable_internet":true,"dataset_sources":[],"model_sources":[]}
J
until [ -n "${WATCH:-}" ]; do
  "$kaggle" kernels push -p "$work/kernel" --accelerator NvidiaTeslaT4 2>&1 | tee "$work/push.log" || true
  ! grep -q "successfully pushed" "$work/push.log" || break
  grep -q "Maximum batch GPU session count" "$work/push.log" || exit 1
  sleep 120
done
sleep 30
last=
while s=$("$kaggle" kernels status "$user/$slug" 2>&1 || true); ! grep -qE "COMPLETE|ERROR|CANCEL" <<<"$s"; do
  [ "$s" = "$last" ] || echo "$(date +%T) $s"; last=$s; sleep 60
done
echo "$(date +%T) $s"
"$kaggle" kernels output "$user/$slug" -p "$work" >/dev/null || true
python3 -c 'import json,sys; print("".join(x["data"] for x in json.load(open(sys.argv[1]))))' "$work/$slug.log" > "$work/train.log" || true
grep -vE '^\s*$|Warning|warn' "$work/train.log" | tail -40; ls "$work"; echo "RUN-DONE $run"
