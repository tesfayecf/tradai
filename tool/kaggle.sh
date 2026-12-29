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
# ACCELERATOR= (empty) asks for a GPU without naming one, which is two T4s as well. A TPU (ACCELERATOR=TpuV5E8) was silently given a
# machine without one on 2026-12-26: print the devices before relying on another accelerator.
# It writes a line with STUCK when Kaggle leaves a run in its queue for 30 minutes.
# WATCH=1 only waits for a run that was already pushed. CPU=1 runs without a GPU, to try a script out. TIMEOUT=9000 lets Kaggle stop it after that
# many seconds; it then counts as failed, so a script should end by itself before.
# SOURCE_RUN=RUN[,RUN] mounts the output of earlier runs under /kaggle/input. Kaggle does not mount that of a
# run that failed: DATASET=NAME mounts one of the user's own datasets instead.
# Every run is recorded in tool/training/runs/RUN.json, and downloads only the versions in tool/training/sources.json (decision 0046).
set -euo pipefail
{ # Read whole before it runs: it waits for hours, and may be edited meanwhile.
cd "$(dirname "$0")/.."
run=${1:?usage: tool/kaggle.sh RUN SCRIPT.py [NAME=VALUE ...]}; script=${2:?missing the script}; shift 2
kaggle=$PWD/.sdk/lid-venv/bin/kaggle; user=${KAGGLE_USER:-tesfa99}
slug="tradai-$run"; work="models/kaggle/$run"
mkdir -p "$work/kernel"
gpu=true; accelerator=(--accelerator "${ACCELERATOR-NvidiaTeslaT4}")
[ -n "${ACCELERATOR-x}" ] || accelerator=()
[[ ${ACCELERATOR:-} != Tpu* ]] || gpu=false
[ -z "${CPU:-}" ] || { gpu=false; accelerator=(); }
[ -z "${TIMEOUT:-}" ] || accelerator+=(--timeout "$TIMEOUT")
{ echo "import os"; for pair in "$@"; do echo "os.environ['${pair%%=*}'] = '${pair#*=}'"; done; python3 tool/training/runs.py prelude; cat "$script"; } > "$work/kernel/train.py"
cat > "$work/kernel/kernel-metadata.json" <<J
{"id":"$user/$slug","title":"$slug","code_file":"train.py","language":"python","kernel_type":"script",
 "is_private":true,"enable_gpu":$gpu,"enable_internet":true,"dataset_sources":[${DATASET:+\"$user/$DATASET\"}],"model_sources":[],
 "kernel_sources":[${SOURCE_RUN:+\"$user/tradai-${SOURCE_RUN//,/\",\"$user/tradai-}\"}]}
J
until [ -n "${WATCH:-}" ]; do
  "$kaggle" kernels push -p "$work/kernel" "${accelerator[@]}" 2>&1 | tee "$work/push.log" || true
  ! grep -q "successfully pushed" "$work/push.log" || { python3 tool/training/runs.py start "$run" "$script" || echo "NOT RECORDED: $run"; break; }
  grep -qE "Maximum batch .* session count|rate limited" "$work/push.log" || exit 1
  sleep $((240 + RANDOM % 120))  # refused attempts count towards the rate limit too
done
sleep 30
last= since=$SECONDS warned=
while s=$("$kaggle" kernels status "$user/$slug" 2>&1 || true); ! grep -qE "COMPLETE|ERROR|CANCEL" <<<"$s"; do
  [ "$s" = "$last" ] || { echo "$(date +%T) $s"; since=$SECONDS; warned=; }; last=$s
  if [ -z "$warned" ] && [[ $s == *QUEUED* ]] && [ $((SECONDS - since)) -gt 1800 ]; then
    echo "$(date +%T) STUCK: $run has been queued for 30 minutes. Kaggle is probably short of GPUs: on 2026-12-26 a run started after 2 h 37 min. Deleting it and pushing it again loses its place"; warned=1
  fi
  sleep 60
done
echo "$(date +%T) $s"
for _ in 1 2 3 4 5; do  # Kaggle limits how often it may be asked
  "$kaggle" kernels output "$user/$slug" -p "$work" >/dev/null || true
  [ ! -s "$work/$slug.log" ] || break
  sleep 60
done
python3 -c 'import json,sys; print("".join(x["data"] for x in json.load(open(sys.argv[1]))))' "$work/$slug.log" > "$work/train.log" || true
grep -vE '^\s*$|Warning|warn' "$work/train.log" | tail -40; ls "$work"
python3 tool/training/runs.py end "$run" "$s" || echo "NOT RECORDED: the end of $run"  # commit tool/training with what came of the run (runs.py note)
echo "RUN-DONE $run"; exit; }
