#!/bin/bash
# Download and unpack the pre-generated MotionBenchMaker datasets (Fetch + Panda, ~130 MB zip,
# ~470 MB unpacked incl. sensed octomaps) into <dir>/problems/<scene>_<robot>/.
# Same Dropbox folders as problems/download.sh, with dl=1 so a zip of the folder is served.
set -e
DIR=${1:?usage: fetch_datasets.sh <dir> [fetch panda ...]}; shift || true
ROBOTS=${@:-fetch panda}
declare -A URL=(
  [fetch]="https://www.dropbox.com/sh/9fqe48lblts24b9/AABq8yYmhHcKpAg1GCBA95_ya?dl=1"
  [panda]="https://www.dropbox.com/sh/zut1dy76py19sw5/AAB7OvU3PG9tJ_q9lSR7faOWa?dl=1"
  [baxter]="https://www.dropbox.com/sh/4pubt8a7eqwm5t8/AABa5IM6sa3LgrN4q_fs6I5aa?dl=1"
  [ur5]="https://www.dropbox.com/sh/y6o4j4c80uga9tu/AABMK_hyRgZJ6k-ijzDwHrEla?dl=1"
)
mkdir -p "$DIR/problems" "$DIR/zips"
for r in $ROBOTS; do
  wget -q "${URL[$r]}" -O "$DIR/zips/$r.zip"
  rm -rf "$DIR/zips/$r"; unzip -q -o "$DIR/zips/$r.zip" -d "$DIR/zips/$r" -x / || true
  for z in "$DIR/zips/$r"/*.zip; do unzip -q -o "$z" -d "$DIR/problems"; done
done
ls "$DIR/problems"
