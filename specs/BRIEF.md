# Project Brief: Ocelot (BOOMv3 + RVV 1.0) GitHub Issues Wave 2

## 1. Goal

Fix all **22 remaining open GitHub issues** reported against `tenstorrent/riscv-ocelot` (`#4`, `#11`–`#13`, `#15`–`#17`, `#19`–`#20`, `#22`–`#23`, `#25`–`#35`) inside the `generators/boom` submodule of this Chipyard superproject, building on top of the already-landed Wave 1 fixes (`vxrm` rounding/`vxsat` `#18` and precise vector exceptions `#14`, `#21`, `#24`).

The 22 issues are organized into four clean, orthogonal hardware specifications:

1. **CSR, Decode, Speculation & Scoreboard (`specs/CSR_DECODE_SPEC.md`)** — Issues `#4`, `#13`, `#16`, `#17`, `#19`, `#20`:
   - `mstatus.VS = Off` illegal-instruction trap (`#13`)
   - Non-speculative `vset{i}vl{i}` CSR updates & `OviReqQueue` trap kill (`#16`)
   - `mstatus.VS` Dirty (`set_vs_dirty`) tracking on committing vector uops (`#17`)
   - `vsetvl`/`vsetvli`/`vsetivli` resetting `vstart = 0` (`#19`)
   - Preserving reserved `zimm` bits in `vsetvli`/`vsetivli` (`#20`)
   - `OviScoreboard` pointer wrap-bit & slot-validity fix preventing `cannot_issue_twice_assume` (`#4`)
2. **Vector LSU Addressing, EMUL Decode & Strided Segments (`specs/VEC_LSU_ADDR_SPEC.md`)** — Issues `#15`, `#32`, `#33`:
   - Full 64-bit address canonicalization / range checking in OVI wrapper (`#15`)
   - Signed 3-bit `vlmul` decode for fractional LMUL (`LMUL=1/2` with `EEW >= 4*SEW`) (`#32`)
   - Signed offset arithmetic for strided segment accesses with negative packed stride (`#33`)
3. **Vector Integer ALU, Mask & Extension Datapath (`specs/VEC_INT_MASK_SPEC.md`)** — Issues `#22`, `#25`, `#26`, `#27`:
   - Full 64-bit `XLEN` scalar destination writeback for `vcpop.m` and `vfirst.m` (`#22`)
   - `SEW = 8` mask-producing write-enable using registered `vsew_1a` instead of live `i_csr.v_vsew` (`#25`)
   - `vsext.vf8` and `vzext.vf8` enabled in `vext_1a` / `vsext_1a` and multi-LMUL source stepping (`#26`)
   - Zero-extended 5-bit immediate for `.vi` / `.wi` vector shift instructions (`#27`)
4. **Vector FPU & Divide/Estimate Unit (`specs/VEC_FPU_DIV_SPEC.md`)** — Issues `#11`, `#12`, `#23`, `#28`, `#29`, `#30`, `#31`, `#34`, `#35`:
   - Widening FP sNaN invalid-flag propagation in `tt_vfp_encoder_lane.sv` / FPU pipeline (`#11`)
   - `recFNToIN` 3-bit flag mapping to 5-bit `fflags` (`NV = invalidExc | overflow`, `NX = inexact`) (`#12`)
   - Tininess detection **after** rounding (`flControl_tininessAfterRounding`) across all vector HardFloat units (`#23`)
   - Accumulating `fflags` (`NV`) across all iterations of `LMUL > 1` FP compares (`#28`)
   - `SEW = 64` support for `vfrec7.v` and `vfrsqrt7.v` (`#29`)
   - Latching `i_frm` at dispatch in `tt_vec_div_unit.sv` (`#30`)
   - Correct upper/lower pass element-mask `fflags` gating for narrowing FP conversions (`#31`)
   - Respecting `vstart` in `tt_vec_div_unit.sv` so prestart elements are not overwritten (`#34`)
   - `SEW = 64` FP64 divide/sqrt support (`tt_fp64_div.sv`) in `tt_vec_div_unit.sv` so `vfdiv`/`vfrdiv`/`vfsqrt` at `e64` complete cleanly (`#35`)

## 2. Submodule Boundaries

- **Editable submodule:** `generators/boom` (`riscv-ocelot`: BOOMv3 Chisel under `generators/boom/src/main/scala/**` and SystemVerilog VPU under `generators/boom/src/main/resources/vsrc/vpu/**`).
- **Read-only submodules:** `generators/rocket-chip` and all 26 other Chipyard submodules are configured `read_only: true`. Do **not** edit them. (`generators/rocket-chip`'s `CSRFile` already exposes `vector_illegal`, `set_vs_dirty`, `set_vxsat`, `set_vstart`, `set_vl`, `set_vtype`.)
- **Superproject files:** Specifications (`specs/**`), test programs (`tests/rvv/**`), standalone VPU Verilator testbenches (`tests/vpu_unit/**`), and build/check scripts (`scripts/**`, `Makefile`).
- **Workspace submodule checkouts:** Work items that build/run full `SmallBobcatConfig` Verilator simulations inside their workspace should list the read-only Chipyard build submodules (same list as `checks[].submodules` in `.minipncel/coordination.json`) in their `submodules` field; validation automatically checks them out for all SoC checks.

## 3. Build & Verification Environment

All Chisel/Verilator/RISC-V builds and simulations run through `scripts/ocelot_env.sh` (`/data2/sz330/tmp/tt-chipyard-whisper.sif`, `verilator` 4.226, `sbt`, `java` 17, `riscv64-unknown-elf-gcc`, `spike`):

- **Existing Wave 1 regression checks (MUST stay green):**
  - `make vpu-unit-test` (`tests/vpu_unit/`, 2,427,440 unit tests)
  - `make soc-smoke-test` (5 baseline RVV bringup ELFs)
  - `make vxrm-test` (10 VXRM/`vxsat` SoC tests)
  - `make vec-exc-test` (5 vector exception SoC tests)
- **Wave 2 feature checks (each must print `TESTS passed=<N> failed=<M>` and exit non-zero on failure):**
  - `make csr-decode-test` (`tests/rvv/csr_decode_tests/*.S`)
  - `make vec-lsu-test` (`tests/rvv/lsu_tests/*.S`)
  - `make vec-int-mask-test` (`tests/rvv/int_mask_tests/*.S`)
  - `make vec-fpu-div-test` (`tests/rvv/fpu_div_tests/*.S`)

## 4. Decomposition Guidance

Each of the four Wave 2 specs targets a largely disjoint RTL area and has its own dedicated `tests/rvv/<suite>/*.S` target. Do **not** add placeholder tests that skip failing cases — every test in a Wave 2 suite must fail on baseline RTL and pass after the corresponding fix. Reuse `tests/rvv/common/rvv_test.h` and `tests/rvv/exc_tests/exc_common.h` for assembly macros and trap handlers.
