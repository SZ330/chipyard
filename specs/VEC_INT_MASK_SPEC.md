# Vector Integer ALU, Mask & Extension Datapath Specification

Covers `tenstorrent/riscv-ocelot` GitHub issues **#22**, **#25**, **#26**, and **#27** in `generators/boom/src/main/resources/vsrc/vpu/`.

## 1. Full 64-Bit Scalar Destination Writeback for `vcpop.m` and `vfirst.m` (#22) {#vcpop-vfirst-xlen}

Per RVV 1.0, `vcpop.m rd, vs2[, v0.t]` writes the zero-extended XLEN-bit count of active set mask bits to `x[rd]`, and `vfirst.m rd, vs2[, v0.t]` writes the XLEN-bit index of the lowest active set bit — or `-1` (`0xFFFFFFFFFFFFFFFF` on RV64) if no active bit is set — to `x[rd]`.

1. **Root cause:** `generators/boom/src/main/resources/vsrc/vpu/tt_vec.sv` (around line 579 in Wave 1) builds `dstwr_bitmask_1a` with `{8{scalar_dest_1a && i<4}}`, enabling only bytes `0..3` for scalar-destination instructions. Bytes `4..7` of the 64-bit scalar result retain stale data from vector register `v[rd]`.
2. **Requirement:** Enable all `XLEN/8` (`8`) bytes (`i < XLEN/8`, i.e., `i < 8`) when `scalar_dest_1a` is asserted (and ensure the 64-bit scalar result from `tt_vec_iadd.sv` / `tt_vec_idp.sv` sign-extends `-1` to full 64 bits for `vfirst.m` and zero-extends the count to full 64 bits for `vcpop.m`, without corrupting any vector register `v[rd]`).
3. **Behavior:**
   - Pre-fill `v[rd]` with `0x55555555_55555555...`:
     - `vcpop.m rd, vs2` with 0 set bits MUST return `0x0000000000000000` (and exact 64-bit count when `k` bits are set).
     - `vfirst.m rd, vs2` with 0 set bits MUST return `0xFFFFFFFFFFFFFFFF` (`-1`), and exact zero-extended 64-bit index when a bit is set.
     - Vector register `v[rd]` MUST remain unchanged.

## 2. `SEW = 8` Mask-Producing Write-Enable Pipeline Alignment (#25) {#e8-mask-vsew}

At `SEW = 8`, mask-producing instructions (mask-register logical ops `vmand/vmnand/vmandn/vmxor/vmor/vmnor/vmorn/vmxnor.mm`, integer/FP compares `vmseq/vmsne/vmslt[u]/vmsle[u]/vmsgt[u]`, carry-out `vmadc/vmsbc`, mask-set `vmsbf/vmsof/vmsif`) MUST write all `VLEN/8` (`32`) mask bits per 32-bit group regardless of the `vsew` of neighboring queued instructions.

1. **Root cause:** `tt_vec.sv` (around line 548) computes `nums_mask_set_1a` using the live decode-stage `i_csr.v_vsew` instead of the stage-1a registered `vsew_1a`:
   `& ({VLEN/8{1'b1}} >> ({|i_csr.v_vsew[1:0],3'b000} + {1'b0,i_csr.v_vsew[1],2'b00}))`
   When the next queued vector instruction has `SEW = 16/32/64`, the mask write-enable shrinks to 24 or 20 bits and drops the top 8 or 12 bits of the 32-bit mask group.
2. **Requirement:** Replace `i_csr.v_vsew` with the registered `vsew_1a` in the `nums_mask_set_1a` calculation (matching the stage-1a pipeline register used immediately below it) and audit nearby stage-1a/2a mask-enable logic in `tt_vec.sv` so no live `i_csr.v_vsew` leaks into post-0a stages.
3. **Behavior:**
   - `vmxor.mm` at `e8/m8` (`vl = 256`) followed immediately by an `e32` or `e16` `vsetvli` + vector op MUST write all 256 bits (`0xFFFFFFFFFFFFFFFF` in bits `255:192`).
   - `vmseq.vi` at `e8/m1` (`vl = 32`) followed immediately by an `e32`/`e64` `vsetvli` + vector op MUST write all 32 bits (`0xFFFFFFFF` in bits `31:0`).

## 3. `vsext.vf8` and `vzext.vf8` Integer Extensions (#26) {#vext-vf8}

Per RVV 1.0, `vsext.vf8` and `vzext.vf8` sign-extend or zero-extend `EEW = SEW/8` (8-bit at `SEW = 64`) source elements into `SEW`-bit destination elements across all legal `LMUL` (`m1`, `m2`, `m4`, `m8`).

1. **Root causes:**
   - `generators/boom/src/main/resources/vsrc/vpu/tt_vec_iadd.sv` (around lines 754-761) decodes `vzextby8_1a` and `vsextby8_1a` but omits them from `vext_1a` and `vsext_1a`, so they fall into the default `'x` mux arm and write `0`.
   - `tt_vec.sv` (around lines 851-854) decodes only `vf2`/`vf4` for source-register stepping across `LMUL >= 2`, omitting `vf8` (which advances source register every 8 destination iterations, and selects the correct 32-bit/byte slice per iteration).
2. **Requirements:**
   - Include `vzextby8_1a | vsextby8_1a` in `vext_1a` and `vsextby8_1a` in `vsext_1a` in `tt_vec_iadd.sv`.
   - Update source-register stepping and sub-register element slicing in `tt_vec.sv` / `tt_vec_iadd.sv` so `vsext.vf8` and `vzext.vf8` work for `SEW = 64` at `LMUL = m1`, `m2`, `m4`, and `m8` (including masked `v0.t` and tail elements).
3. **Behavior:**
   - `vsext.vf8` at `e64` on byte `0x8c` MUST produce `0xFFFFFFFFFFFFFF8C`; on `0x7f` MUST produce `0x000000000000007F`.
   - `vzext.vf8` at `e64` on byte `0x8c` MUST produce `0x000000000000008C`.
   - At `e64/m2` (`vl = 8`), `e64/m4` (`vl = 16`), and `e64/m8` (`vl = 32`), all elements MUST read from the right consecutive source bytes in `vs2`.

## 4. Zero-Extended 5-Bit Immediate for `.vi` / `.wi` Vector Shifts (#27) {#vshift-uimm}

Per RVV 1.0, all shift-by-immediate vector instructions (`vsll.vi`, `vsrl.vi`, `vsra.vi`, `vssrl.vi`, `vssra.vi`, `vnsrl.wi`, `vnsra.wi`, `vnclip.wi`, `vnclipu.wi`) interpret `imm[4:0]` as an **unsigned** zero-extended 5-bit shift amount (`0..31`).

1. **Root cause:** `tt_vec.sv` (around lines 401-403) builds `itov_src_0a` by sign-extending `reg_p0[4:0]` (`{{XLEN-5{reg_p0[4]}}, reg_p0[4:0]}`), while `usgn_itov_src_0a` (zero-extended) is only selected for slides and gathers. For 6-bit shift amounts (`SEW = 64` single-width `.vi` shifts and `SEW = 32` narrowing `.wi` shifts), immediates `16..31` sign-extend to `48..63`!
2. **Requirement:** Select the zero-extended immediate (`usgn_itov_src_0a`) for ALL vector shift-by-immediate instructions (`vsll.vi`, `vsrl.vi`, `vsra.vi`, `vssrl.vi`, `vssra.vi`, `vnsrl.wi`, `vnsra.wi`, `vnclip.wi`, `vnclipu.wi`) without breaking signed-immediate arithmetic/compare instructions (`vadd.vi`, `vrsub.vi`, `vand.vi`, `vor.vi`, `vxor.vi`, `vmseq/ne/le/gt.vi`, `vsadd[u].vi`, `vadc.vim`, `vmerge.vim`, `vmv.v.i`).
3. **Behavior:**
   - `vsll.vi` e64, `uimm = 16` on `0x123456789abcdef0` MUST produce `0x56789abcdef00000` (NOT `0xdef0000000000000`).
   - `vsrl.vi` e64, `uimm = 16` on `0xf23456789abcdef0` MUST produce `0x0000f23456789abc` (NOT `0x000000000000f234`).
   - `vsra.vi` e64, `uimm = 16` on `0xf23456789abcdef0` MUST produce `0xfffff23456789abc`.
   - `vnsrl.wi`, `vnsra.wi`, `vnclip.wi`, `vnclipu.wi` at `e32` with `uimm = 16..31` AND `vssrl.vi`, `vssra.vi` at `e64` with `uimm = 16..31` MUST shift by `16..31` (NOT `48..63`).

## 5. Verification Requirements {#vec-int-mask-verification}

Add RVV assembly tests in `tests/rvv/int_mask_tests/*.S` run by `make vec-int-mask-test`:
1. `int_vcpop_vfirst.S` (#22): pre-fill `v[rd]` with non-zero pattern; test `vcpop.m` (0, 1, many bits, masked/unmasked) and `vfirst.m` (no bit set -> `-1 = 0xFFFFFFFFFFFFFFFF`, bit 0, bit 31, bit 255, masked) verifying full 64-bit `rd` and unchanged `v[rd]`.
2. `int_e8_mask.S` (#25): back-to-back `e8/m8` (`vl=256`) `vmxor.mm` / `vmand.mm` and `e8/m1` (`vl=32`) `vmseq.vi` / `vmslt.vv` immediately followed by `vsetvli` + `e16`/`e32`/`e64` vector ops, verifying all 32 bits of every mask group are written accurately.
3. `int_vext_vf8.S` (#26): test `vsext.vf8` and `vzext.vf8` at `e64` across `m1`, `m2`, `m4`, `m8` with positive and negative bytes (`0x8c`, `0x7f`, `0x00`, `0xff`), plus `v0.t` masking and `vf2`/`vf4` controls.
4. `int_vshift_uimm.S` (#27): test `vsll.vi`, `vsrl.vi`, `vsra.vi`, `vssrl.vi`, `vssra.vi` at `e64` with `uimm = 16, 20, 31` (and `4`), plus `vnsrl.wi`, `vnsra.wi`, `vnclip.wi`, `vnclipu.wi` at `e32` with `uimm = 16, 24, 31`, plus signed-immediate `vadd.vi` / `vmseq.vi` controls with `-16` (`0x10`) to ensure signed immediates stay sign-extended.
