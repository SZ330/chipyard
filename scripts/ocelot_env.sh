#!/usr/bin/env bash
# Runs a command inside the Chipyard/Ocelot Apptainer container with the conda
# toolchain (verilator 4.226, sbt, java, riscv64-unknown-elf-gcc, spike) active.
set -euo pipefail

SIF="${OCELOT_SIF:-/data2/sz330/tmp/tt-chipyard-whisper.sif}"
CACHE_ROOT="${OCELOT_CACHE_ROOT:-/data2/sz330/tmp/ocelot-sbt-cache}"
HOME_DIR="${OCELOT_HOME:-/data2/sz330/tmp/ocelot-home}"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# sbt's boot server binds a unix socket under java.io.tmpdir; sun_path is limited to ~107 chars,
# which long worktree paths exceed. Use a short per-checkout dir (variables.mk honours JAVA_TMP_DIR).
JAVA_TMP_DIR="${OCELOT_JAVA_TMP:-/data2/sz330/tmp/ocelot-jt/$(printf '%s' "$REPO_ROOT" | md5sum | cut -c1-8)}"
mkdir -p "$HOME_DIR" "$CACHE_ROOT" "$JAVA_TMP_DIR"

# Seed sbt/ivy boot caches into this worktree/checkout if absent so builds stay offline, fast, and lock-free across parallel jobs.
BASE_REPO="/data2/sz330/tmp/ocelot-chipyard"
if [ "$REPO_ROOT" != "$BASE_REPO" ]; then
  for d in .sbt .ivy2; do
    if [ ! -e "$REPO_ROOT/$d" ] && [ -d "$BASE_REPO/$d" ]; then
      cp -a "$BASE_REPO/$d" "$REPO_ROOT/$d"
    fi
  done
  mkdir -p "$REPO_ROOT/.java_tmp"
fi

exec apptainer exec \
  --cleanenv \
  -H "$HOME_DIR" \
  --bind /data2/sz330/tmp:/data2/sz330/tmp \
  --env COURSIER_CACHE="$CACHE_ROOT/coursier" \
  --env SIM_NAME=verilator \
  --env JAVA_TMP_DIR="$JAVA_TMP_DIR" \
  "$SIF" \
  bash -c '
    set -eo pipefail
    source /opt/conda/etc/profile.d/conda.sh
    conda activate /chipyard/.conda-env
    set -u
    cd "$1"
    shift
    exec "$@"
  ' -- "$PWD" "$@"
