#!/usr/bin/env bash
# Power-cap A-B-A on the R9700s: how much speed does each watt buy?
# Order: stock, then each cap from high to low, then stock again (the second stock run is the drift check).
# Each step runs prompt reading (pp) and generation (tg) as two separate llama-bench calls, so watts and
# temperatures are measured per phase. Sampled from sysfs every 0.2 s while each call runs:
#   power (W) per card, edge / junction / memory temperature (C) per card, busy %.
# Output: one CSV row per step and phase in $OUT/results.csv, plus the raw samples and llama-bench logs.
# The cap is set with the driver's own power1_cap (sudo), is restored on exit, and resets on reboot anyway.
# This caps power only. A voltage offset (true undervolt) needs amdgpu.ppfeaturemask and is a later step.
#
# Usage: [CAPS="270 240 210 180"] [HIP=0,1] [IMAGE=...] ./power-cap-aba.sh <model.gguf in MODELS_DIR>
#   Write your guesses in the data note BEFORE running (template: docs/plans/power-cap-aba.md).
#   Needs: no containers holding the GPUs (./stop-services.sh, or docker stop lab-llm lemon).
set -euo pipefail
IMAGE_OVERRIDE="${IMAGE:-}"
source "$(dirname "$0")/bench.env"
MODEL_FILE="${1:?usage: $0 <model.gguf in $MODELS_DIR>}"
[ -f "$MODELS_DIR/$MODEL_FILE" ] || { echo "Model not found: $MODELS_DIR/$MODEL_FILE"; exit 1; }
CAPS="${CAPS:-270 240 210 180}"
HIP="${HIP:-0,1}"
IMAGE="${IMAGE_OVERRIDE:-$IMAGE}"              # bench.env image unless IMAGE= is given
REPS="${REPS:-3}"
REST="${REST:-30}"                                   # seconds between steps, so each starts from a similar temperature
PP_ARGS="${PP_ARGS:--p 2048 -n 0}"
TG_ARGS="${TG_ARGS:--p 0 -n 256}"
COMMON="${COMMON:--ngl 99 -sm layer -fa 1}"
OUT="$RESULTS_DIR/$(date +%Y%m%d-%H%M%S)-power-cap-${MODEL_FILE%.gguf}"
mkdir -p "$OUT"
log() { echo "$(date -Is) $*" | tee -a "$OUT/run.log"; }

busy=$(docker ps --format '{{.Names}}')
[ -z "$busy" ] || { log "STOP: running containers may hold the GPUs: $(echo $busy)"; exit 1; }

# The cards the bench will use, in HIP order, and their hwmon folders.
cards=(); hwmons=()
for c in /sys/class/drm/card[0-9]*; do
  [ -f "$c/device/gpu_busy_percent" ] || continue
  grep -q 0x1002 "$c/device/vendor" 2>/dev/null || continue
  cards+=("$c"); hwmons+=("$(ls -d "$c"/device/hwmon/hwmon* | head -1)")
done
[ "${#cards[@]}" -ge 1 ] || { log "STOP: no AMD cards found in /sys/class/drm"; exit 1; }

declare -A DEFAULT
for h in "${hwmons[@]}"; do
  DEFAULT[$h]=$(cat "$h/power1_cap")
  lo=$(( $(cat "$h/power1_cap_min" 2>/dev/null || echo 0) / 1000000 ))
  hi=$(( $(cat "$h/power1_cap_max" 2>/dev/null || cat "$h/power1_cap") / 1000000 ))
  log "$(basename "$(readlink -f "$h/../")"): cap now $(( ${DEFAULT[$h]} / 1000000 )) W, allowed $lo to $hi W"
done
for cap in $CAPS; do
  [ "$cap" -ge "$lo" ] || { log "STOP: cap $cap W is below the driver minimum of $lo W"; exit 1; }
done

set_cap() {  # set_cap <watts|default>
  for h in "${hwmons[@]}"; do
    local uw=${DEFAULT[$h]}; [ "$1" = default ] || uw=$(( $1 * 1000000 ))
    echo "$uw" | sudo tee "$h/power1_cap" > /dev/null
  done
}
restore() { set_cap default; log "caps restored to stock"; }
trap restore EXIT
sudo -v   # ask for the password once, up front

sample() {  # sample <csv>: runs until killed
  local f=$1 hdr="time"
  for i in "${!hwmons[@]}"; do hdr="$hdr,g${i}_busy,g${i}_w,g${i}_edge,g${i}_junction,g${i}_mem"; done
  echo "$hdr" > "$f"
  while true; do
    local line; line=$(date +%s.%N)
    for i in "${!hwmons[@]}"; do
      local h=${hwmons[$i]} c=${cards[$i]}
      local p; p=$(cat "$h/power1_average" 2>/dev/null || cat "$h/power1_input" 2>/dev/null || echo 0)
      line="$line,$(cat "$c/device/gpu_busy_percent"),$(( p / 1000000 ))"
      for t in 1 2 3; do line="$line,$(( $(cat "$h/temp${t}_input" 2>/dev/null || echo 0) / 1000 ))"; done
    done
    echo "$line" >> "$f"; sleep 0.2
  done
}

bench() {  # bench <label> <phase> <args>: prints the llama-bench mean tokens/s
  local label=$1 phase=$2; shift 2
  local s="$OUT/samples-$label-$phase.csv"
  sample "$s" & local sp=$!
  docker run --rm --device /dev/kfd --device /dev/dri --group-add video --group-add render \
    --security-opt seccomp=unconfined -v "$MODELS_DIR":/models:ro -e HIP_VISIBLE_DEVICES="$HIP" \
    "$IMAGE" build/bin/llama-bench -m "/models/$MODEL_FILE" $COMMON "$@" -r "$REPS" -o jsonl \
    > "$OUT/bench-$label-$phase.jsonl" 2> "$OUT/bench-$label-$phase.err" \
    || { kill $sp; log "STOP: llama-bench failed at $label $phase, see bench-$label-$phase.err"; exit 1; }
  kill $sp; wait $sp 2>/dev/null || true
  python3 - "$OUT/bench-$label-$phase.jsonl" "$s" "$label" "$phase" "${#hwmons[@]}" >> "$OUT/results.csv" <<'PY'
import csv, json, sys
bench, samples, label, phase, n = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4], int(sys.argv[5])
rows = [json.loads(l) for l in open(bench) if l.strip().startswith("{")]
ts = sum(r["avg_ts"] for r in rows) / len(rows)
sd = max(r.get("stddev_ts", 0) for r in rows)
data = list(csv.DictReader(open(samples)))
# Only samples where any card is working: loading and idle gaps would pull the average down.
work = [d for d in data if max(int(d[f"g{i}_busy"]) for i in range(n)) >= 50]
watts = sum(sum(int(d[f"g{i}_w"]) for i in range(n)) for d in work) / max(len(work), 1)
peak = lambda k: max((int(d[f"g{i}_{k}"]) for d in data for i in range(n)), default=0)
print(f"{label},{phase},{ts:.2f},{sd:.2f},{watts:.0f},{ts / watts if watts else 0:.4f},"
      f"{peak('edge')},{peak('junction')},{peak('mem')},{len(work)}")
PY
}

step() {  # step <label> <watts|default>
  set_cap "$2"; sleep 3
  log "step $1: cap $2"
  bench "$1" pp $PP_ARGS
  bench "$1" tg $TG_ARGS
  tail -2 "$OUT/results.csv" | sed 's/^/    /' | tee -a "$OUT/run.log"
  sleep "$REST"
}

{
  echo "# power-cap-aba $(date -Is)"
  echo "model: $MODEL_FILE"; echo "image: $IMAGE"; echo "HIP: $HIP"; echo "caps: stock $CAPS stock"
  echo "common: $COMMON"; echo "pp: $PP_ARGS"; echo "tg: $TG_ARGS"; echo "reps: $REPS, rest: ${REST}s"
  uname -r; cat /sys/module/amdgpu/version 2>/dev/null || true
} > "$OUT/provenance.txt"
echo "step,phase,tokens_s,stddev,gpu_watts,tokens_per_joule,peak_edge_c,peak_junction_c,peak_mem_c,samples" > "$OUT/results.csv"

log "warm-up (not scored)"; set_cap default
docker run --rm --device /dev/kfd --device /dev/dri --group-add video --group-add render \
  --security-opt seccomp=unconfined -v "$MODELS_DIR":/models:ro -e HIP_VISIBLE_DEVICES="$HIP" \
  "$IMAGE" build/bin/llama-bench -m "/models/$MODEL_FILE" $COMMON -p 512 -n 64 -r 1 > /dev/null 2>&1 || true

step stock-a default
for cap in $CAPS; do step "cap$cap" "$cap"; done
step stock-b default

python3 - "$OUT/results.csv" <<'PY' | tee -a "$OUT/run.log"
import csv, sys
r = {(x["step"], x["phase"]): x for x in csv.DictReader(open(sys.argv[1]))}
for ph in ("pp", "tg"):
    a, b = float(r[("stock-a", ph)]["tokens_s"]), float(r[("stock-b", ph)]["tokens_s"])
    drift = abs(a - b) / a * 100
    print(f"{ph}: stock drift {drift:.1f}%" + ("  WARNING: over 2%, the caps can't be read below this" if drift > 2 else ""))
    base_ts = (a + b) / 2
    base_w = (float(r[("stock-a", ph)]["gpu_watts"]) + float(r[("stock-b", ph)]["gpu_watts"])) / 2
    for (step, p), x in r.items():
        if p != ph or step.startswith("stock"): continue
        print(f"  {step:8} {float(x['tokens_s']) / base_ts * 100 - 100:+6.1f}% speed  "
              f"{float(x['gpu_watts']) / base_w * 100 - 100:+6.1f}% watts  peak mem {x['peak_mem_c']} C")
PY
log "done: $OUT"
