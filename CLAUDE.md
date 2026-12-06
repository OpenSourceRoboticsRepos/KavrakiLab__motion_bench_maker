# CLAUDE.md

## What this is

MotionBenchMaker (Chamzas et al., RA-L 2022, DOI 10.1109/LRA.2021.3133603): a ROS 1 / MoveIt
catkin package (C++) on top of robowflex that procedurally generates motion-planning datasets
(sampled scene variations + start/goal queries grounded to a robot + verified example paths,
optionally "sensed" octomap scenes) and benchmarks OMPL planners on them. Pre-generated
datasets (8 scenes x 5 robots, 100 problems each) are downloaded from Dropbox
(`problems/download.sh`); they are not in git.

## Build

catkin workspace with `robowflex` (robowflex_library, robowflex_ompl; dart/tesseract/visualization
removed), `robowflex_resources` (robot URDF/SRDF configs), `gl_depth_sim` (KavrakiLab fork, for
sensed scenes) and this package. ROS Noetic, `catkin build` in Release. Upstream recipe:
`docker/Dockerfile` (clones everything from master; builds with all cores).

## Run

- Generate: `roslaunch motion_bench_maker generate.launch config:=package://motion_bench_maker/configs/problems/box_fetch.yaml dataset:=<dir> sensed:=false end:=N planner_name:=<ompl config>`
  Each attempt samples a scene (SceneSampler) and a random query (ProblemGenerator, IK on
  end-effector poses), verifies feasibility by planning (60 s), and saves
  `scene####.yaml`, `request####.yaml`, `path####.yaml`, `config.yaml`.
- Benchmark: `roslaunch motion_bench_maker benchmark.launch dataset:=<dir> results:=<dir>/ exp_name:=X start:=1 end:=N runs:=R time:=60 planners:="RRTConnect_0_50,BiEST_0_50"`
  Writes an OMPL benchmark log `<results>_<exp_name>.log` (PlannerArena format).
  Planner names are keys of `configs/ompl/ompl_planning_<robot>.yaml` (e.g. `<planner>_<range>`).
- `benchmark/benchmark_<robot>_{grid,time,...}.sh`: the paper's experiments (Fig. 9 = `grid`,
  range parameter 0..7 for BiEST/BKPIECE/RRTConnect, 100 problems, 60 s timeout).
- `visualize.launch` needs RViz (not used headless).

## Architecture

- `src/scene_sampler.cpp` — SE(3) variations of YAML scenes / URDF joint sampling.
- `src/problem_generator.cpp` — start/goal queries from object-relative EE poses (IK).
- `src/octomap_generator.cpp` — sensed scenes via gl_depth_sim (OpenGL) -> point cloud -> octomap.
- `src/setup.cpp` — dataset I/O (config, scenes, requests, paths), planner creation.
- `scripts/*.cpp` — executables: generate, benchmark, visualize, sample_scenes, ...
- `configs/` — robots, scenes (nominal scene, queries, variations, sensors), OMPL configs, problem specs.

## Docker (replication)

- `docker/Dockerfile.demo` — headless CPU image `osrr/kavrakilab__motion_bench_maker:demo`
  (upstream recipe, deps pinned, local checkout, `-j3`), plus `docker/mbm_validate`
  (C++ checker: start/goal within bounds and collision-free, stored path collision-free and
  connecting start->goal) and `docker/demo/run_demo.sh` (generation + validation + benchmark,
  `[demo] RESULT: PASS|FAIL`), `docker/demo/summarize.py` (success rate / times from OMPL logs).
- `docker/fetch_datasets.sh <dir>` — downloads the Fetch/Panda datasets (Dropbox, dl=1).
- Run: `docker run --rm --cpus=3 --name osrr_mbm -e ROS_DOMAIN_ID=325 -v <dir>/problems:/ws/src/motion_bench_maker/problems_dl:ro -v <out>:/out osrr/kavrakilab__motion_bench_maker:demo`
  (roscore runs inside the container on port 11625).

<!-- osrr-prebuilt-image -->
- Prebuilt image (instead of building): the fork's GitHub Actions workflow (`.github/workflows/osrr-docker.yml`)
  builds this Dockerfile on every push to `osrr-replication` and publishes it as a public package (linux/amd64):
  `docker pull ghcr.io/opensourceroboticsrepos/kavrakilab__motion_bench_maker:demo`
  `docker tag ghcr.io/opensourceroboticsrepos/kavrakilab__motion_bench_maker:demo osrr/kavrakilab__motion_bench_maker:demo`
  then use the same `docker run` command as above. The demo itself still runs locally (data/GPU as noted above).
