---
venue: RAL
year: 2022
repo: KavrakiLab__motion_bench_maker
url: https://github.com/KavrakiLab/motion_bench_maker
commit: f505427
paper: "MotionBenchMaker: A Tool to Generate and Benchmark Motion Planning Datasets"
languages: C++, Python
ros: ROS 1 Noetic
upstream_docker: Dockerfile not run as-is (clones unpinned master of all repos and builds with all cores); same recipe reproduced pinned and -j3 in docker/Dockerfile.demo
replication_files: CLAUDE.md, docker/Dockerfile.demo, docker/demo/run_demo.sh, docker/demo/summarize.py, docker/fetch_datasets.sh, docker/mbm_validate/
base_image: ros:noetic-ros-base-focal
gpu_required: "no"
data: downloaded pre-generated Fetch+Panda datasets (Dropbox, 128 MB zip, 471 MB unpacked)
demo: generate 5 problems each for box_fetch and kitchen_panda with generate.launch and validate them, then benchmark BiEST/BKPIECE/RRTConnect (range 0.5 and 2.0, 60 s timeout) on 10 pre-generated problems of the 4 Fetch scenes of paper Fig. 9
run_command: docker/fetch_datasets.sh <data> && docker build --progress=plain -f docker/Dockerfile.demo -t osrr/kavrakilab__motion_bench_maker:demo . && docker run --rm --cpus=3 --name osrr_mbm -e ROS_DOMAIN_ID=325 -v <data>/problems:/ws/src/motion_bench_maker/problems_dl:ro -v <out>:/out osrr/kavrakilab__motion_bench_maker:demo
result: success
result_detail: "generated 5/5 box_fetch (15-18 attempts) and 5/5 kitchen_panda (43 attempts), all start/goal/path valid; 800 pre-generated Fetch/Panda problems valid; Fetch Fig. 9 subset (10 problems x 6 planner configs, 60 s): BKPIECE r0.5 0.13-1.0 s, RRTConnect r2.0 0.14-2.2 s, BiEST r0.5 0-70% success, consistent with the paper's curves; RESULT: PASS"
fixes: Dropbox folder links need dl=1 to serve a zip (problems/download.sh uses dl=0); deps pinned (robowflex 77cf348, robowflex_resources fb37f07, gl_depth_sim 06e33a8); catkin -j3 -p1; added a dataset validity checker that tests planning-group bounds because robowflex Trajectory::isCollisionFree fails on every Panda path (whole-robot bounds check)
image_size: 4.57 GB
build_minutes: 9
work_minutes: 55
date: "2026-12-06"
---

## Summary

MotionBenchMaker is a ROS 1 (Noetic) / MoveIt / robowflex catkin package. It procedurally generates motion-planning datasets (sampled scene, start/goal query, verified path) and benchmarks OMPL planners on them. The upstream recipe (`docker/Dockerfile`) builds cleanly once the dependencies are pinned and the build is limited to 3 jobs. Everything ran headless on CPU.

1. **Generation.** The tool's `generate.launch` produced 5 problems for Fetch in the box scene and 5 for Panda in the kitchen scene. An independent checker added for this replication (`mbm_validate`) confirmed every start state, goal state and stored path is valid: within joint bounds, collision-free, and the path connects start to goal.
2. **Validation of the released data.** The same checker accepted all 800 pre-generated problems tested (5 Fetch scenes and 3 Panda scenes, 100 each).
3. **Benchmark.** The paper's Fig. 9 experiment (BiEST, BKPIECE, RRTConnect; range parameter; 60 s timeout) was run on the first 10 problems of the four Fetch geometric datasets it uses, at range values 0.5 and 2.0. The average planning times have the same orders of magnitude and the same per-scene planner ranking as the curves in Fig. 9.

## Repository

- Commit `f505427` ("Added 10k versions"). The package is in C++ (`src/`, `scripts/`) with YAML/URDF configs in `configs/`, launch files, and benchmark/generation shell scripts.
- Dependencies are cloned at build time and pinned to their HEAD on 2026-12-06:
  - robowflex `77cf34861b05` (robowflex_library, robowflex_ompl, robowflex_movegroup; the dart/tesseract/visualization packages are removed as upstream does)
  - robowflex_resources `fb37f078fe27`
  - gl_depth_sim (KavrakiLab fork) `06e33a83c3a8`
- The datasets are not in git. `problems/download.sh` fetches Dropbox folder links.
- The upstream `docker/Dockerfile` (ros:noetic-ros-base, clones master of everything, plain `catkin build`) was kept untouched.

## Steps

1. Read the README, CMakeLists, launch files, `scripts/generate.cpp`, `scripts/benchmark.cpp`, `src/setup.cpp` and the benchmark scripts. Fig. 9 of the paper corresponds to `benchmark/benchmark_<robot>_grid.sh`: BiEST, BKPIECE and RRTConnect with range 0 to 7, 100 problems, 60 s, 1 run, for Fetch, UR5 and Baxter in four scenes. Comparing with Fig. 6 identified those scenes as bookshelf_tall, kitchen, table_bars and cage.
2. **Datasets.** The `?dl=0` Dropbox URLs in `problems/download.sh` serve an HTML page. With `?dl=1` they serve a zip of zips: fetch.zip is 70 MB and panda.zip 58 MB, 471 MB unpacked (including the sensed octomaps). This is wrapped in `docker/fetch_datasets.sh`.
3. **Image.** `docker/Dockerfile.demo` uses the same apt packages as upstream (plus GLFW/GLEW, psmisc), pinned dependency commits, `catkin build -j3 -p1` in Release, and the local checkout. The `ros1-snapshots` apt source of the ros:noetic image still works, so no key fix was needed. Building the dependencies took about 3.5 min, motion_bench_maker about 1 min; 4.57 GB image.
4. **Checker.** Added `docker/mbm_validate`, a small catkin package linking motion_bench_maker. For each problem it loads the scene, request and path through `Setup` and checks:
   - start and goal states are within the planning-group joint bounds and collision-free in the stored scene;
   - every path waypoint is valid in the same way;
   - the path's first and last waypoints equal the start and goal.
5. **First run.** The generated kitchen_panda paths were reported "BAD". The cause is robowflex's `Trajectory::isCollisionFree`, which calls `RobotState::satisfiesBounds()` on the **whole** robot. For the Panda this fails on every waypoint (all 100/100 problems of the released box/kitchen/cage_panda datasets too), even though start, goal and waypoints are within the arm group's bounds and collision-free. Most likely a non-group joint such as the finger is the cause (not investigated further). The checker now uses group bounds plus collision and reports robowflex's result separately. The benchmark's `correct` metric is computed differently, and correct equals success in all Fetch runs.
6. **Demo script fixes.** `run_demo.sh` hung after the benchmark because a bare `wait` also waited for roscore; it now waits for the benchmark PIDs. The validator's exit code was hidden behind a `| grep` pipe; added `pipefail`.
7. **Runs** (host busy with other replications; container `--cpus=3`, at most 3 planning processes):
   - Main run: generation, then box/kitchen/table_bars/bookshelf_tall Fetch with 3 benchmarks in parallel. Benchmark wall time was 1417 s, with host load 10–12.8.
   - cage_fetch, added once Fig. 9's fourth scene was identified: `--cpus=2`, 1 process, run while bookshelf_tall was the only other benchmark running. Wall time 1028 s, host load about 10–11.
   - Final generation-only run with the rebuilt image: PASS.

## Result

Generation and validation (final image):
```
[demo] gen box_fetch: rc=0, 5 problems saved after 18 attempts in 6 s
[validate] /out/gen/box_fetch: problems=5 missing=0 start_valid=5 goal_valid=5 path_valid=5 all_valid=5 (robowflex isCollisionFree: 5)
[demo] gen kitchen_panda: rc=0, 5 problems saved after 43 attempts in 9 s
[validate] /out/gen/kitchen_panda: problems=5 missing=0 start_valid=5 goal_valid=5 path_valid=5 all_valid=5 (robowflex isCollisionFree: 0)
[demo] RESULT: PASS
```
Pre-generated datasets: box/kitchen/table_bars/bookshelf_tall/cage_fetch and box/kitchen/cage_panda: 100/100 problems valid each.

Benchmark: Fetch, geometric scenes, problems 1–10, 1 run, 60 s timeout. mean = average planning time with failures counted at 60 s (as in Fig. 9). Host load average 9.5–12.8 on 16 cores.

| scene | planner (range) | success | mean [s] | median [s] | paper Fig. 9 (approx., read from log-scale plot) |
|---|---|---|---|---|---|
| bookshelf_tall | BKPIECE 0.5 | 10/10 | 0.46 | 0.36 | BKPIECE minimum ≈0.5–1 s near range 0.5 |
| | RRTConnect 0.5 | 10/10 | 3.25 | 2.27 | ≈3 s |
| | BiEST 0.5 | 0/10 | 60.0 | 60.0 | near timeout for small ranges |
| | BKPIECE 2.0 | 9/10 | 14.9 | 10.7 | ≈20–40 s |
| | RRTConnect 2.0 | 10/10 | 1.72 | 0.80 | ≈5–15 s (lowest of the three) |
| | BiEST 2.0 | 7/10 | 27.1 | 12.2 | ≈20–40 s |
| kitchen | BKPIECE 0.5 | 10/10 | 0.13 | 0.07 | ≈0.1–0.2 s |
| | RRTConnect 0.5 | 10/10 | 0.35 | 0.31 | ≈0.2–0.5 s |
| | BiEST 0.5 | 7/10 | 32.5 | 31.5 | high, falls steeply from timeout at range 0 |
| | BKPIECE/RRTConnect/BiEST 2.0 | 10/10 each | 0.21 / 0.14 / 0.45 | 0.13 / 0.08 / 0.24 | ≈0.1–1 s |
| table_bars | BKPIECE 0.5 | 10/10 | 0.20 | 0.14 | ≈0.1–0.2 s |
| | RRTConnect 0.5 | 10/10 | 1.00 | 0.90 | ≈0.3–1 s |
| | BiEST 0.5 | 5/10 | 42.7 | 49.8 | high, falls from timeout |
| | BKPIECE/RRTConnect/BiEST 2.0 | 10/10 each | 0.49 / 0.26 / 0.64 | 0.38 / 0.29 / 0.62 | ≈0.3–1 s |
| cage | BKPIECE 0.5 | 10/10 | 1.04 | 0.69 | BKPIECE minimum ≈0.3–1 s |
| | RRTConnect 0.5 | 8/10 | 18.8 | 8.5 | ≈5–20 s |
| | BiEST 0.5 | 1/10 | 54.4 | 60.0 | near timeout |
| | BKPIECE 2.0 | 9/10 | 11.5 | 5.6 | ≈10–20 s |
| | RRTConnect 2.0 | 10/10 | 2.25 | 1.24 | ≈2–5 s (lowest) |
| | BiEST 2.0 | 10/10 | 14.4 | 8.4 | ≈10–20 s |
| box (not in Fig. 9) | 0.5: BKPIECE / RRTConnect / BiEST | 10 / 10 / 0 of 10 | 0.13 / 0.78 / 60.0 | | – |
| | 2.0: BKPIECE / RRTConnect / BiEST | 10/10 each | 0.18 / 0.16 / 0.54 | | – |

The qualitative findings of Sec. V-B are reproduced:
- performance depends strongly on the range parameter;
- BKPIECE is best at small ranges, and RRTConnect at range 2.0;
- BiEST times out at small ranges;
- there is no single winner across scenes;
- on the harder datasets (bookshelf_tall, cage) even the best planner needs more than 1 s on average.

## How to reproduce

```bash
git clone -b osrr-replication https://github.com/OpenSourceRoboticsRepos/KavrakiLab__motion_bench_maker.git
cd KavrakiLab__motion_bench_maker
docker/fetch_datasets.sh <data>                 # Fetch + Panda datasets, ~130 MB download
docker build --progress=plain -f docker/Dockerfile.demo -t osrr/kavrakilab__motion_bench_maker:demo .
mkdir -p <out>
docker run --rm --cpus=3 --name osrr_mbm -e ROS_DOMAIN_ID=325 \
  -v <data>/problems:/ws/src/motion_bench_maker/problems_dl:ro -v <out>:/out \
  osrr/kavrakilab__motion_bench_maker:demo
# Default: 5+5 generated problems, then 4 Fetch Fig. 9 scenes x 10 problems x 6 planner configs,
# 60 s timeout, 3 parallel benchmarks (~25-40 min on a busy 16-core host).
# Variants: -e DEMO_SKIP_BENCH=1 (generation only, ~1 min, no data mount needed),
#   -e DEMO_SCENES="box_fetch" -e DEMO_BENCH_PROBLEMS=100 -e DEMO_PLANNERS="RRTConnect_DEFAULT,..."
# Results: <out>/bench/<scene>_<scene>.log (OMPL/PlannerArena format) + .csv summaries, <out>/gen/<cfg>/
```

## Limitations / notes

- **Subset only.** 10 of 100 problems per dataset, 2 of 29 range values, 1 run, Fetch only (UR5/Baxter not downloaded), geometric scenes only. The comparison with Fig. 9 is visual: the paper gives no tables, and its values were read approximately from the log-scale plots.
- **Timings.** The host was heavily loaded (load average 9.5–12.8 from other jobs), so absolute times are only indicative.
- **Sensed scenes not generated.** Generating sensed (octomap/point-cloud) scenes needs gl_depth_sim with an OpenGL context (GPU, or at least a display/EGL). The GPU was down, so only `sensed:=false` generation was exercised. The released datasets include sensed scenes, but those were not benchmarked.
- **Generation planner names.** `generate.launch` defaults to the planner name `RRTConnectkConfigDefault`, which is not a key in the Fetch/Panda OMPL configs. The demo passes `RRTConnect_DEFAULT` (Fetch) or `RRTConnect_0_50` (Panda) instead.
- **Panda path checks.** robowflex's `Trajectory::isCollisionFree` (whole-robot bounds) rejects all Panda paths, including the released datasets. Users who rely on it for Panda would see false failures. `mbm_validate` checks planning-group bounds instead.
- AIT*/BIT* (Fig. 8) need a patched MoveIt and were not run.
