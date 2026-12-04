#!/usr/bin/env bash
# Compiles (if .S) and runs one or more RVV tests on SmallBobcatConfig Verilator.
# Prints a MiniPNCEL-compatible `TESTS passed=N failed=M` summary line.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG="${CONFIG:-SmallBobcatConfig}"
LINKER="$REPO_ROOT/tests/rvv/bringup_tests/bobcat_linker.ld"
SIM_BIN="$REPO_ROOT/sims/verilator/simulator-chipyard-$CONFIG"
TIMEOUT_CYCLES="${TIMEOUT_CYCLES:-500000}"

if [ "$#" -lt 1 ]; then
  echo "Usage: $0 <test1.S|test1.elf> [test2 ...]" >&2
  exit 2
fi

# Build the Verilator simulator if needed (incremental make).
make -C "$REPO_ROOT/sims/verilator" CONFIG="$CONFIG" -j"${OCELOT_JOBS:-8}"
# Clean sbt's untracked target/ inside read-only tools/cde if generated.
rm -rf "$REPO_ROOT/tools/cde/target"

if [ ! -x "$SIM_BIN" ]; then
  echo "ERROR: Simulator binary not found: $SIM_BIN" >&2
  echo "TESTS passed=0 failed=$#"
  exit 1
fi

passed=0
failed=0
out_dir="$REPO_ROOT/sims/verilator/output/chipyard.TestHarness.$CONFIG"
mkdir -p "$out_dir"

for arg in "$@"; do
  case "$arg" in
    /*) src="$arg" ;;
    *)  src="$REPO_ROOT/$arg" ;;
  esac
  if [ ! -f "$src" ]; then
    echo "FAIL $arg (file not found)"
    failed=$((failed + 1))
    continue
  fi
  base="$(basename "${src%.*}")"
  if [[ "$src" == *.S ]] || [[ "$src" == *.s ]]; then
    elf="$out_dir/${base}.elf"
    if ! riscv64-unknown-elf-gcc -march=rv64imafdcv -mabi=lp64d -Wl,--no-relax -nostdlib -T "$LINKER" "$src" -o "$elf" -static; then
      echo "FAIL $base (compile error)"
      failed=$((failed + 1))
      continue
    fi
  else
    elf="$src"
  fi
  log="$out_dir/${base}.out"
  hex="$out_dir/${base}.loadmem_hex"
  "$REPO_ROOT/scripts/smartelf2hex.sh" "$elf" > "$hex"
  if "$SIM_BIN" +permissive +max-cycles="$TIMEOUT_CYCLES" +loadmem="$hex" +loadmem_addr=80000000 +permissive-off "$elf" </dev/null >"$log" 2>&1; then
    if ! grep -qE "FAILED|ERROR|Assertion failed|Timeout|terminate called" "$log"; then
      echo "PASS $base"
      passed=$((passed + 1))
    else
      echo "FAIL $base (see $log)"
      tail -n 20 "$log"
      failed=$((failed + 1))
    fi
  else
    echo "FAIL $base (exit $?, see $log)"
    tail -n 20 "$log"
    failed=$((failed + 1))
  fi
done

echo "TESTS passed=$passed failed=$failed"
[ "$failed" -eq 0 ]
