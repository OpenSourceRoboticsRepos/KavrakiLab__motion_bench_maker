#!/usr/bin/env python3
"""Summarize OMPL-format benchmark logs written by robowflex (motion_bench_maker benchmark).
Per log and planner: runs, success rate, mean planning time (failures counted at their
time, i.e. ~timeout, as in the paper's 'average planning time'), mean time of successes,
median time, and fraction of 'correct' (collision-free) paths.
Usage: summarize.py <log> [<log> ...]   (also writes <log>.csv next to each log)"""
import sys, statistics

def parse(path):
    lines = [l.rstrip("\n") for l in open(path)]
    i = 0
    res = {}
    while i < len(lines) and not lines[i].endswith(" planners"):
        i += 1
    nplan = int(lines[i].split()[0]); i += 1
    for _ in range(nplan):
        name = lines[i].strip(); i += 1
        ncommon = int(lines[i].split()[0]); i += 1 + ncommon
        nprops = int(lines[i].split()[0]); i += 1
        props = [lines[i + k].split()[0] for k in range(nprops)]; i += nprops
        nruns = int(lines[i].split()[0]); i += 1
        rows = []
        for _ in range(nruns):
            vals = [v.strip() for v in lines[i].split(";")][:nprops]; i += 1
            rows.append(dict(zip(props, vals)))
        while i < len(lines) and lines[i].strip() != ".":
            i += 1
        i += 1
        res[name] = rows
    return res

def f(x):
    try:
        return float(x)
    except Exception:
        return float("nan")

def main():
    for path in sys.argv[1:]:
        data = parse(path)
        out = [("planner", "runs", "success_rate", "mean_time_s", "mean_time_success_s", "median_time_s", "correct_rate")]
        for name, rows in data.items():
            t = [f(r["time"]) for r in rows]
            s = [r["success"] in ("1", "true") for r in rows]
            c = [r.get("correct", "0") in ("1", "true") for r in rows]
            ts = [x for x, ok in zip(t, s) if ok]
            out.append((name, len(rows), sum(s) / len(rows), statistics.mean(t),
                        statistics.mean(ts) if ts else float("nan"), statistics.median(t),
                        sum(c) / len(rows)))
        print(f"[bench] {path}")
        print("[bench]   %-16s %5s %8s %10s %12s %10s %8s" % ("planner", "runs", "success", "mean_t[s]", "mean_t_ok[s]", "median[s]", "correct"))
        for r in out[1:]:
            print("[bench]   %-16s %5d %8.2f %10.3f %12.3f %10.3f %8.2f" % r)
        with open(path + ".csv", "w") as fh:
            for r in out:
                fh.write(",".join(str(x) for x in r) + "\n")

if __name__ == "__main__":
    main()
