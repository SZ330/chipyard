#!/usr/bin/env bash
# Cross-check every tests/rvv/vxrm_tests/*.S on spike (golden model). pass = exit 0 (tohost==1).
set -u
R="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
T=$(mktemp -d)
rc=0
for s in "$R"/tests/rvv/vxrm_tests/*.S; do
  b=$(basename "${s%.S}")
  "$R/scripts/ocelot_env.sh" bash -c "riscv64-unknown-elf-gcc -march=rv64imafdcv -mabi=lp64d -Wl,--no-relax -nostdlib -T $R/tests/rvv/bringup_tests/bobcat_linker.ld $s -o $T/$b.elf -static && timeout 300 spike --isa=rv64gcv $T/$b.elf" >$T/$b.log 2>&1
  e=$?
  echo "$b spike exit=$e (testnum on fail = exit code; 0 = PASS)"
  [ $e -ne 0 ] && { rc=1; tail -3 $T/$b.log; }
done
exit $rc
