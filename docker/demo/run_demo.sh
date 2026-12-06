#!/bin/bash
# Headless MotionBenchMaker demo (replication helper, not upstream).
#  1) generate a small dataset with the tool (generate.launch) for DEMO_GEN_CONFIGS
#     and validate every generated problem (start/goal in bounds + collision-free,
#     stored path collision-free and connecting start->goal) with mbm_validate;
#  2) validate and benchmark pre-generated datasets mounted at $DATA (problems_dl)
#     with the paper's planners (BiEST, BKPIECE, RRTConnect; range values as in Fig. 9).
# Prints "[demo] RESULT: PASS|FAIL".
set -u -o pipefail
source /ws/devel/setup.bash
PORT=${ROS_PORT:-11625}
export ROS_MASTER_URI=http://localhost:${PORT}
OUT=${OUT:-/out}
DATA=${DATA:-/ws/src/motion_bench_maker/problems_dl}
GEN_CONFIGS=${DEMO_GEN_CONFIGS:-"box_fetch:RRTConnect_DEFAULT kitchen_panda:RRTConnect_0_50"}
GEN_SAMPLES=${DEMO_GEN_SAMPLES:-5}
SCENES=${DEMO_SCENES:-"bookshelf_tall_fetch kitchen_fetch table_bars_fetch cage_fetch"}
PLANNERS=${DEMO_PLANNERS:-"BiEST_0_50,BKPIECE_0_50,RRTConnect_0_50,BiEST_2_00,BKPIECE_2_00,RRTConnect_2_00"}
NPROB=${DEMO_BENCH_PROBLEMS:-10}
RUNS=${DEMO_BENCH_RUNS:-1}
TIME=${DEMO_TIME:-60}
PAR=${DEMO_PAR:-3}
mkdir -p "$OUT/gen" "$OUT/bench" "$OUT/logs"
fail=0

roscore -p "$PORT" > "$OUT/logs/roscore.log" 2>&1 &
RC=$!
trap 'kill $RC 2>/dev/null; killall -q rosmaster 2>/dev/null' EXIT
for i in $(seq 1 30); do rostopic list >/dev/null 2>&1 && break; sleep 1; done
echo "[demo] roscore on port $PORT; nproc=$(nproc); load: $(cat /proc/loadavg)"

# ---------- 1) dataset generation with the tool ----------
if [ "${DEMO_SKIP_GEN:-0}" != "1" ]; then
  for spec in $GEN_CONFIGS; do
    cfg=${spec%%:*}; pl=${spec#*:}
    ds="$OUT/gen/$cfg"; rm -rf "$ds"; mkdir -p "$ds"
    echo "[demo] generating $GEN_SAMPLES problems for $cfg (verification planner $pl, sensed:=false)"
    t0=$(date +%s)
    timeout 1800 roslaunch motion_bench_maker generate.launch sensed:=false \
      config:="package://motion_bench_maker/configs/problems/$cfg.yaml" dataset:="$ds" \
      planner_name:="$pl" end:=$GEN_SAMPLES > "$OUT/logs/gen_$cfg.log" 2>&1
    rc=$?; t1=$(date +%s)
    att=$(grep -c "Attempting \[" "$OUT/logs/gen_$cfg.log")
    nreq=$(ls "$ds"/request*.yaml 2>/dev/null | wc -l)
    echo "[demo] gen $cfg: rc=$rc, $nreq problems saved after $att attempts in $((t1-t0)) s"
    [ "$nreq" -eq "$GEN_SAMPLES" ] || fail=1
    rosrun mbm_validate validate "$ds" 1 "$GEN_SAMPLES" 2>"$OUT/logs/val_gen_$cfg.err" | grep "^\[validate\]" || fail=1
  done
fi

# ---------- 2) benchmark on pre-generated datasets ----------
if [ "${DEMO_SKIP_BENCH:-0}" != "1" ]; then
  for sc in $SCENES; do
    if [ ! -f "$DATA/$sc/config.yaml" ]; then echo "[demo] missing dataset $DATA/$sc"; fail=1; continue; fi
    rosrun mbm_validate validate "$DATA/$sc" 1 "$NPROB" 2>"$OUT/logs/val_$sc.err" | grep "^\[validate\]" || fail=1
  done
  echo "[demo] benchmark: scenes=[$SCENES] problems 1..$NPROB, runs=$RUNS, time=$TIME s, planners=$PLANNERS, $PAR in parallel"
  t0=$(date +%s)
  pids=()
  for sc in $SCENES; do
    [ -f "$DATA/$sc/config.yaml" ] || continue
    mkdir -p "$OUT/bench/$sc"
    ( roslaunch motion_bench_maker benchmark.launch dataset:="$DATA/$sc" results:="$OUT/bench/$sc/" \
        exp_name:="$sc" start:=1 end:=$NPROB runs:=$RUNS time:=$TIME sensed:=false \
        planners:="$PLANNERS" > "$OUT/logs/bench_$sc.log" 2>&1; echo "[demo] bench $sc done rc=$? ($(date +%T), load $(cut -d' ' -f1-3 /proc/loadavg))" ) &
    pids+=($!)
    # throttle: at most $PAR benchmark processes (do not wait on roscore)
    while [ $(jobs -pr | grep -v "^$RC\$" | wc -l) -ge $PAR ]; do sleep 2; done
  done
  for p in "${pids[@]}"; do wait $p; done
  t1=$(date +%s)
  echo "[demo] benchmark wall time $((t1-t0)) s"
  logs=$(ls "$OUT"/bench/*.log 2>/dev/null)
  if [ -z "$logs" ]; then echo "[demo] no benchmark logs"; fail=1; else python3 /ws/src/motion_bench_maker/docker/demo/summarize.py $logs; fi
  for sc in $SCENES; do ls "$OUT"/bench/${sc}*.log >/dev/null 2>&1 || { echo "[demo] no log for $sc"; fail=1; }; done
fi

if [ $fail -eq 0 ]; then echo "[demo] RESULT: PASS"; else echo "[demo] RESULT: FAIL"; fi
exit $fail
