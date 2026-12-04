# Vector FPU & Divide/Estimate Unit Fixes Specification

Covers `tenstorrent/riscv-ocelot` GitHub issues **#11**, **#12**, **#23**, **#28**, **#29**, **#30**, **#31**, **#34**, and **#35** in `generators/boom`.

## 1. Widening FP sNaN Invalid Flag Propagation (#11) {#vfw-snan}

Per IEEE 754-2008 / RISC-V V 1.0, any widening floating-point arithmetic operation (`vfwadd`, `vfwsub`, `vfwmul`, `vfwmacc`, `vfwnmacc`, `vfwmsac`, `vfwnmsac`, `vfwredosum`, `vfwredusum`, `.vv`/`.vf`/`.wv`/`.wf`) with a signaling NaN (sNaN) input in an active element MUST raise the Invalid Operation flag (`NV`, `fflags[4] = 1`) and produce canonical qNaN.

1. **Root cause:** `generators/boom/src/main/resources/vsrc/vpu/tt_vfp_encoder_lane.sv` widens FP16→FP32 (`fp16_to_fp32`) and FP32→FP64 (`fp32_to_fp64`) using HardFloat `recFNToRecFN`, whose `.exceptionFlags()` output is left unconnected (`()`). `recFNToRecFN` quiets an input sNaN into qNaN and signals `NV` on its own `exceptionFlags`, so the downstream FMA/adder only sees a qNaN and never raises `NV`.
2. **Requirement:** Either preserve the sNaN signaling bit across widening conversion into the downstream FPU unit OR propagate the `NV` flag from `fp16_to_fp32` / `fp32_to_fp64` in `tt_vfp_encoder_lane.sv` through the VFP pipeline and OR it into that lane's `fflags` (strictly qualified by the lane's active element mask and only when `data_sel == 1` widening is active for that operand, so inactive/masked/tail elements or non-widening ops never raise spurious `NV`).
3. **Behavior:**
   - `vfwadd.vv` (FP16 → FP32) with `16'h7d00` or `16'hfd00` (sNaN) in an active element MUST raise `fflags = 0x10` (`NV`) and return canonical FP32 qNaN (`32'h7fc00000`).
   - `vfwadd.vv` / `vfwsub.vv` / `vfwmul.vv` / `vfwmacc.vv` (both FP16→FP32 and FP32→FP64) with sNaN in `vs2` or `vs1` MUST raise `NV`; with qNaN (`16'h7e00` / `32'h7fc00000`) MUST NOT raise `NV`; with sNaN in a masked-off or tail element MUST NOT raise `NV`.

## 2. FP-to-Integer Conversion `recFNToIN` Flag Mapping (#12) {#vfcvt-flags}

Per RISC-V F/D/V, for all FP-to-integer conversions (`vfcvt.x[u].f.v`, `vfcvt.rtz.x[u].f.v`, `vfwcvt.x[u].f.v`, `vfwcvt.rtz.x[u].f.v`, `vfncvt.x[u].f.w`, `vfncvt.rtz.x[u].f.w`), when an active input is NaN, `±Inf`, or rounds outside the representable target integer range, ONLY the Invalid flag (`NV`, `fflags[4]`) is raised (`0x10`), NEVER Overflow (`OF`, `fflags[2]`) or Underflow (`UF`, `fflags[1]`). When in range and inexact, ONLY Inexact (`NX`, `fflags[0]`) is raised (`0x01`).

1. **Root causes:** HardFloat `recFNToIN` outputs 3-bit `intExceptionFlags = {invalidExc, overflow, inexact}` (`[2:0]`).
   - `tt_vfp_lane.sv:635-637` (`vfwcvt.x[u].f.v`) wires 3-bit `i32_wcvtxf_exc` / `i64_wcvtxf_exc` directly into 5-bit `cvt_exc`, putting `invalidExc` into bit 2 (`OF`) and `overflow` into bit 1 (`UF`)!
   - `tt_vfp_ex_unit.sv:109` (`vfcvt.x[u].f.v`) and `tt_vfp_lane.sv:688-694` (`vfncvt.x[u].f.w`) map `{exc[2], 3'h0, exc[0]}`, dropping `exc[1]` (`overflow`) instead of OR-ing it into `NV`!
2. **Requirement:** Map EVERY `recFNToIN` 3-bit `intExceptionFlags` output (`tt_vfp_ex_unit.sv:109`, `tt_vfp_lane.sv:635-637`, `tt_vfp_lane.sv:688-694`) to 5-bit IEEE/RISC-V `fflags` as:
   `{exc[2] | exc[1], 3'b000, exc[0]}` (`NV = invalidExc | overflow`, `DZ = 0`, `OF = 0`, `UF = 0`, `NX = inexact`).

## 3. Tininess Detection After Rounding (#23) {#vfp-tininess}

Per RISC-V Unprivileged Specification (F/D/V), tininess MUST be detected **after** rounding (`flControl_tininessAfterRounding`).

1. **Root cause:** Vector HardFloat instances (`tt_vfp_fma.sv`, `tt_vfp_lane.sv`, `tt_vfp_ex_unit.sv`, `tt_vfp_red.sv`, `tt_vfp_encoder_lane.sv`, `tt_fp16_div.sv`, `tt_fp32_div.sv`, and any new `tt_fp64_div.sv`) pass `` `flControl_tininessBeforeRounding ``.
2. **Requirement:** Change EVERY HardFloat `.control(...)` across `generators/boom/src/main/resources/vsrc/vpu/*.sv` to `` `flControl_tininessAfterRounding ``.
3. **Behavior:** `vfmul.vv` on FP32 `0x3f800001` (`1 + 2^-23`) × `0x007fffff` (largest subnormal) under RNE MUST produce `0x00800000` with `fflags = 0x01` (`NX` only, NO `UF`).

## 4. `LMUL > 1` Vector FP Compare `fflags` (`NV`) Accumulation (#28) {#vmf-lmul-nv}

Per RVV 1.0, `vmfeq`/`vmfne` raise `NV` on any active sNaN input, and `vmflt`/`vmfle`/`vmfgt`/`vmfge` raise `NV` on any active sNaN or qNaN input — across **all** registers of an `LMUL > 1` vector register group.

1. **Root cause:** In `tt_vec.sv` (around lines 447-453, 637, 649-651, 733-741), mask-producing FP compares with `LMUL > 1` accumulate the mask bits across iterations in `rddst_data_1a` and emit the result to the load queue only on the final iteration (`mask_only_rts_1a`), carrying only that final iteration's `fflags` and discarding `fflags` from all earlier iterations!
2. **Requirement:** Accumulate (OR) `fflags` across all iterations of multi-iteration mask-producing FP compares in a holding register (cleared when starting a new instruction / on final iteration writeback, never leaking across instructions) and drive the accumulated `fflags` on `mask_only_rts_1a`.
3. **Behavior:** At `e32/m2` (`vl = 16`): `vmfeq.vv` with sNaN only in element `0` (first register) MUST raise `fflags = 0x10` (`NV`); `vmflt.vv` with qNaN only in element `0` MUST raise `fflags = 0x10`; with NaN only in an inactive/tail element MUST raise `0x00`.

## 5. Narrowing FP Conversion `fflags` Element-Mask Gating (#31) {#vfncvt-fflags}

For all narrowing FP conversions (`vfncvt.f.f.w`, `vfncvt.rod.f.f.w`, `vfncvt.x.f.w`, `vfncvt.xu.f.w`, `vfncvt.rtz.x.f.w`, `vfncvt.rtz.xu.f.w`, `vfncvt.f.x.w`, `vfncvt.f.xu.w`), `fflags` MUST be gated by each source element's true active bit (`vstart <= i < vl` and `v0[i]` when `vm = 0`) across **both** narrowing passes (lower half and upper half of the destination register).

1. **Root cause:** Narrowing conversions process the `2*SEW` source group in two passes, one source element per 64-bit lane (`VLEN/64 = 4` elements per pass at `e32` dest, `8` at `e16` dest, `16` at `e8` dest), but `tt_vfp_unit.sv:271-279` shifts the active mask to the upper half only for `ctl_wdeop_s0` (widening), NOT for narrowing ops (`nrwop`), and `tt_vec.sv:971` passes the unadjusted mask to `tt_vfp_unit`. As a result, active elements in pass 0 (e.g. elements `1..3`) are dropped and tail/masked elements in pass 1 (e.g. elements `4..7`) spuriously raise `fflags`.
2. **Requirement:** Pass / align the per-pass element active mask (incorporating `vl`, `vstart`, `vm`/`v0`, LMUL iteration, and narrowing pass half `replay_cnt[0]`) for narrowing conversions in `tt_vec.sv` / `tt_vfp_unit.sv` so each lane's `fflags` is gated by the exact element index it computes in both pass 0 and pass 1.
3. **Behavior (at `e32/m1` destination, FP64→FP32 / FP64→INT32):**
   - `vfncvt.f.f.w` with `vl = 2`, element `1` = f64 denormal (active) → `fflags = 0x03` (`UF | NX`).
   - `vfncvt.f.f.w` with `vl = 1`, elements `4..7` = f64 denormal (tail) → `fflags = 0x00`.
   - `vfncvt.x.f.w` with `vl = 1`, elements `4..7` = qNaN (tail) → `fflags = 0x00`.
   - `vfncvt.f.f.w` with `vl = 8`, `v0 = 0x01`, element `4` = denormal (masked off) → `fflags = 0x00`.
   - `vfncvt.f.f.w` with `vl = 8`, `v0 = 0x10`, element `4` = denormal (active in pass 1) → `fflags = 0x03`.

## 6. `tt_vec_div_unit` Fixes: `frm` Latching (#30), `vstart` Preservation (#34), `SEW=64` `vfrec7`/`vfrsqrt7` (#29), and `SEW=64` `vfdiv`/`vfrdiv`/`vfsqrt` (#35) {#vdiv-unit}

All four issues live in `generators/boom/src/main/resources/vsrc/vpu/tt_vec_div_unit.sv` (plus `tt_vec.sv` wiring and new `tt_fp64_div.sv`):

1. **Latch `i_frm` at dispatch (#30):**
   - **Root cause:** `tt_vec_div_unit.sv:364,380` feeds live decode-stage `i_frm` into the multi-cycle FP dividers instead of latching `i_frm` alongside `stored_sew`/`stored_vl`/masks at instruction start.
   - **Requirement:** Latch `stored_frm <= i_frm` when `tt_vec_div_unit` starts an instruction and drive `.i_rm(stored_frm)` into FP16, FP32, and FP64 dividers and `vfrec7` rounding logic.
   - **Behavior:** `vfdiv.vv` (1.0f / 3.0f) under `frm = RDN` followed immediately by `fsrm` / another instruction MUST produce `0x3eaaaaaa` (not RNE `0x3eaaaaab`); `vfsqrt.v` (`sqrt(3.0f)`) under `frm = RUP` MUST produce `0x3fddb3d8` (not `0x3fddb3d7`).
2. **Respect `vstart` in `tt_vec_div_unit` (#34):**
   - **Root cause:** `tt_vec_div_unit` has no `i_vstart` input; `vl_mask[i] = (i < effective_vl)` overwrites prestart elements (`i < vstart`) of `vd` for `vdiv`, `vdivu`, `vrem`, `vremu`, `vfdiv`, `vfrdiv`, `vfsqrt`, `vfrec7`, `vfrsqrt7`.
   - **Requirement:** Wire `vstart` from `tt_vec.sv` into `tt_vec_div_unit.sv`, latch `stored_vstart`, and qualify element enables (both destination writeback AND `fflags` accumulation!) with `(abs_elem_idx >= stored_vstart) && (abs_elem_idx < stored_vl)` (and mask bit when `vm = 0`). Prestart elements of `vd` MUST remain completely unchanged and MUST NOT raise `fflags` (e.g. a prestart divide-by-zero must not raise `DZ`).
3. **`vfrec7.v` and `vfrsqrt7.v` at `SEW = 64` (#29):**
   - **Root cause:** `tt_vec_div_unit.sv:392-458` only implements `SEW = 16` (`2'b01`) and `SEW = 32` (`2'b10`) for `vfrec7`/`vfrsqrt7`, defaulting to `0` with no flags for `SEW = 64` (`2'b11`).
   - **Requirement:** Implement IEEE-754 binary64 (`SEW = 64`, `expWidth = 11`, `sigWidth = 53`) paths for BOTH `vfrec7.v` and `vfrsqrt7.v` matching the exact RVV 1.0 128-entry lookup tables, subnormal normalization/denormalization, dynamic `frm` rounding for subnormal/overflow edge cases (`vfrec7`), and exact `fflags` (`DZ` on `±0`, `NV` on sNaN / negative inputs for `vfrsqrt7`, `OF|NX` on `vfrec7` tiny subnormal overflow).
   - **Behavior:** `vfrec7.v` e64 on `2.0` (`0x4000000000000000`) MUST produce `0x3fdfe00000000000`; `vfrsqrt7.v` e64 on `4.0` (`0x4010000000000000`) MUST produce `0x3fdfe00000000000`; special values (`±0`, `±Inf`, `-1.0`, `qNaN`, `sNaN`, subnormals) MUST match Spike bit-for-bit including `fflags`.
4. **`vfdiv`, `vfrdiv`, and `vfsqrt` at `SEW = 64` (#35):**
   - **Root cause:** `tt_vec_div_unit.sv` instantiates only `tt_fp16_div` and `tt_fp32_div` and has no `2'b11` (`SEW = 64`) case in its FSM dispatch, causing any `SEW = 64` `vfdiv`/`vfrdiv`/`vfsqrt` to hang forever.
   - **Requirement:** Add `generators/boom/src/main/resources/vsrc/vpu/tt_fp64_div.sv` wrapping HardFloat `divSqrtRecFN_small` with `EXP_WIDTH = 11, SIG_WIDTH = 53` and `flControl_tininessAfterRounding`, register `addResource("/vsrc/vpu/tt_fp64_div.sv")` in `generators/boom/src/main/scala/exu/ovi_wrapper/ovi.scala` (and `vpu.tcl`), and wire the `2'b11` (`SEW = 64`) case in `tt_vec_div_unit.sv` (using `stored_frm`, `stored_vstart`, active mask, and `fflags` accumulation across all elements/LMUL).
   - **Behavior:** `vfdiv.vv`, `vfdiv.vf`, `vfrdiv.vf`, and `vfsqrt.v` at `e64` (across `m1`/`m2`, normal/subnormal/zero/Inf/NaN, and all `frm` rounding modes) MUST complete cleanly and match Spike results and `fflags` bit-for-bit.

## 7. Verification Requirements {#vec-fpu-div-verification}

Add RVV assembly tests in `tests/rvv/fpu_div_tests/*.S` run by `make vec-fpu-div-test`:
1. `fpu_widen_snan_cvt.S` (#11, #12, #23):
   - #11: `vfwadd.vv` / `vfwsub.vv` / `vfwmul.vv` (FP16→FP32 and FP32→FP64) with sNaN (active → `NV=1`, qNaN result; masked/tail → `NV=0`) and qNaN (`NV=0`).
   - #12: `vfcvt.x[u].f.v`, `vfwcvt.x[u].f.v`, `vfncvt.x[u].f.w` on `+Inf`, `-Inf`, `NaN`, out-of-range finite floats (verify `fflags == 0x10` `NV`, NEVER `OF`/`UF`), inexact in-range floats (`0x01`), and exact floats (`0x00`).
   - #23: `vfmul.vv` on `0x3f800001 × 0x007fffff` → result `0x00800000`, `fflags == 0x01` (`NX` only, NO `UF`).
2. `fpu_cmp_ncvt_flags.S` (#28, #31):
   - #28: `vmfeq.vv` (sNaN in reg 0) and `vmflt.vv` (qNaN in reg 0) at `e32/m2` (`vl = 16`) → `fflags == 0x10`; inactive NaN → `0x00`.
   - #31: `vfncvt.f.f.w` and `vfncvt.x.f.w` covering all 5 cases from issue #31 (pass-0 active `vl=2` elem 1, pass-1 tail `vl=1` elems 4..7, pass-1 masked-off `v0=0x01` elem 4, pass-1 active `v0=0x10` elem 4, control `vl=8`).
3. `div_frm_vstart.S` (#30, #34):
   - #30: `vfdiv.vv` (1.0f/3.0f, `frm=RDN` → `0x3eaaaaaa`) and `vfsqrt.v` (sqrt(3.0f), `frm=RUP` → `0x3fddb3d8`) immediately followed by `fsrm` + another FP op.
   - #34: `vdivu.vv` e8 `vstart=1`, `vremu.vv` e32 `vstart=2`, `vfdiv.vv` e32 `vstart=1` (with prestart divide-by-zero to verify `DZ` is not raised), verifying prestart elements of `vd` are untouched.
4. `div_sew64.S` (#29, #35):
   - #29: `vfrec7.v` and `vfrsqrt7.v` at `e64` (`2.0 → 0x3fdfe00000000000`, `4.0 → 0x3fdfe00000000000`, plus `±0`, `±Inf`, `-1.0`, `sNaN`, subnormals, and `fflags`).
   - #35: `vfdiv.vv` (`6.0 / 3.0 = 2.0`), `vfdiv.vf`, `vfrdiv.vf`, and `vfsqrt.v` (`sqrt(9.0) = 3.0`, `sqrt(3.0)` with `RDN`/`RUP`) at `e64` (`m1` and `m2`), verifying exact bit-for-bit results and `fflags` with no hang.
