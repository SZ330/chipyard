# Vector LSU Addressing, EMUL Decode & Strided Segments Specification

Covers `tenstorrent/riscv-ocelot` GitHub issues **#15**, **#32**, and **#33** in `generators/boom`.

## 1. Full 64-Bit Address Canonicalization & Range Checking (#15) {#vaddr-bits}

Vector loads and stores MUST NOT silently truncate bits `[63:40]` of 64-bit element addresses when passing requests from `OviWrapper` to BOOM's 40-bit (`vaddrBitsExtended`) LSU.

1. **Root cause:** `loadGen.io.load_packet.bits.addr` and `storeGen.io.store_packet.bits.addr` are 64-bit addresses, but `generators/boom/src/main/scala/exu/ovi_wrapper/ovi.scala` truncates them to 40 bits (`addr(39, addrBreak) ## 0.U` for loads, implicit 64->40 truncation for stores). Unlike the scalar AGU (`functional-unit.scala:494-497`), which folds bits `[63:39]` into bit `39` (`ea_sign`), OVI drops bits `[63:40]` completely — so non-canonical Sv39 VAs (e.g. `0x0000_0100_8000_2000`) and out-of-range Bare-mode physical addresses silently alias valid low memory instead of faulting.
2. **Requirement:** Fold bits `[63:vaddrBits]` into bit `vaddrBits` (bit `39`) identically to BOOM's scalar AGU (`functional-unit.scala:494-497`):
   ```scala
   val ea_sign = Mux(addr64(vaddrBits - 1), ~addr64(63, vaddrBits) === 0.U, addr64(63, vaddrBits) =/= 0.U)
   val folded_addr = Cat(ea_sign, addr64(vaddrBits - 1, 0)).asUInt
   ```
   - Apply this folding to BOTH vector load addresses (`loadGen` → `io.vGenIO.req.bits.addr`, preserving low alignment bits/masking only where required by D$ alignment without losing `ea_sign`) AND vector store addresses (`storeGen` → `io.vGenIO.req.bits.addr`).
   - Also check `mtval` reporting: when a non-canonical Sv39 VA or out-of-range Bare PA faults, the DTLB/LSU MUST report the fault (`mcause = 13/15` under Sv39 for non-canonical VA, `mcause = 5/7` under Bare for out-of-range PA), MUST NOT perform any memory read/write at the aliased address, and MUST report `vstart = faulting_elem_idx` and `mtval` matching BOOM's `vaddrBitsExtended`/sign-extended convention (or full 64-bit `elemAddr` / folded address consistent with scalar `ld`/`sd` — specifically: in Bare mode, `0x0000_0100_8000_2000` MUST raise `mcause = 5` on `vle64.v` and `mcause = 7` on `vse64.v`; in Sv39 S-mode, `0x0000_0100_8000_2000` MUST raise `mcause = 13` on `vle64.v` and `mcause = 15` on `vse64.v`; legal canonical negative Sv39 VA `0xFFFF_FFC0_8000_2000` MUST succeed without faulting).
   - Verify no destination register or target memory word is modified on the faulting access.

## 2. Fractional `vlmul` Signed EMUL Decode (#32) {#fractional-emul}

Per RVV 1.0, `EMUL = (EEW / SEW) * LMUL`, where `vlmul[2:0]` is a 3-bit two's-complement signed integer:
- `000` = `0` (`m1`), `001` = `+1` (`m2`), `010` = `+2` (`m4`), `011` = `+3` (`m8`)
- `111` = `-1` (`mf2`), `110` = `-2` (`mf4`), `101` = `-3` (`mf8`)

1. **Root cause:** `generators/boom/src/main/scala/exu/ovi_wrapper/ls_decode.scala:94-96` computes fractional `vlmul` as `-vlmul_mag(1,0)`, which produces `-3` for `mf2` (`111`) and `-1` for `mf8` (`101`) — swapping `mf2` and `mf8`! Consequently, vector loads/stores with `LMUL = 1/2` (`mf2`) and `EEW = 4*SEW` or `8*SEW` (e.g., `vle64.v` at `e16/mf2`, `vle32.v` at `e8/mf2`, `vlse64.v` at `e16/mf2`) compute `EMUL <= 1`, clamp to 1 register, and overwrite the first register instead of advancing across the EMUL register group.
2. **Requirement:** Compute signed `vtype_vlmul` using the true 3-bit signed encoding (`Cat(vlmul_sign, vlmul_mag).asSInt`, or equivalently `io.in.req.vconfig.vtype.vlmul_signed`) in `ls_decode.scala` (and check `loadwalker.scala` / `storewalker.scala` / `ls_decode.scala` for any other places using `vlmul_mag` negation for either loads or stores).
3. **Behavior:**
   - `vle64.v` / `vse64.v` at `e16/mf2` (`EMUL = 2`, `vl = 8` for `VLEN=256`) MUST span 2 vector registers (`v12`, `v13`).
   - `vle32.v` / `vse32.v` at `e8/mf2` (`EMUL = 2`, `vl = 16`) MUST span 2 vector registers.
   - `vle64.v` / `vse64.v` at `e8/mf2` (`EMUL = 4`, `vl = 16`) MUST span 4 vector registers.
   - `vlse64.v` / `vsse64.v` at `e16/mf2` (`EMUL = 2`) MUST span 2 vector registers.
   - `e8/mf4` (`EMUL = 2`) and `e8/mf8` (`EMUL = 1`) controls MUST continue to work properly.

## 3. Strided Segment Accesses with Negative Packed Stride (#33) {#neg-stride-seg}

Constant-stride segment loads (`vlsseg<nf>e<eew>.v`) and stores (`vssseg<nf>e<eew>.v`) with negative strides (including packed/"good" negative strides such as `-nf * EEW_bytes`) MUST compute element and field offsets in signed arithmetic without unsigned underflow.

1. **Root cause:** `generators/boom/src/main/scala/exu/ovi_wrapper/lsgen/loadpacker.scala:252` and `storepacker.scala:137` compute the negative-stride packet address offset using unsigned `UInt` subtraction:
   `-(((EEW_CTR & ~((1.U << seg_mask_width) - 1.U)) - split_ctr(EEW_CTR).seg_id) << eew_enc).asSInt`
   Inside a segment where `(EEW_CTR & ~mask) < seg_id`, the `UInt` subtraction wraps modulo `2^N`, sending the second packet of a segment to `base + offset - 2^20` instead of `base + offset` (crashing TileLink or corrupting unrelated memory).
2. **Requirement:** Perform the segment-base minus field-offset calculation in signed `SInt` arithmetic (with sufficient bit width so no wrap/truncation occurs) in BOTH `loadpacker.scala` AND `storepacker.scala` so that for segment `s` (`0 <= s < vl`) and field `f` (`0 <= f < nf`), the element address is strictly `base + s * stride + f * (EEW / 8)`.
3. **Behavior:**
   - `vlsseg4e32.v v4, (buf), -16` with `vl = 1` MUST load fields `0..3` from `buf + 0, 4, 8, 12` (second packet at `buf + 8`, NOT `buf + 8 - 2^20`).
   - `vlsseg4e32.v` and `vssseg4e32.v` with `vl = 4` and negative stride `-16` (and `-32`) MUST read/write segments at `buf`, `buf - 16`, `buf - 32`, `buf - 48` with fields at `+0, +4, +8, +12` within each segment.
   - Also verify `nf = 2, 3, 4, 8` and positive strides still work cleanly.

## 4. Verification Requirements {#vec-lsu-verification}

Add RVV assembly tests in `tests/rvv/lsu_tests/*.S` run by `make vec-lsu-test`:
1. `lsu_vaddr_canon.S` (#15):
   - Bare M-mode: `vle64.v` and `vse64.v` to `0x0000_0100_8000_2000` (above PA range) MUST raise `mcause = 5` (load) / `mcause = 7` (store), leave PA `0x8000_2000` untouched, and set `vstart = 0`.
   - Sv39 S-mode (using a 1 GiB identity leaf at VPN2=2 and negative-canonical leaf at VPN2=0x102): `vle64.v` and `vse64.v` to non-canonical `0x0000_0100_8000_2000` MUST raise `mcause = 13` / `mcause = 15` and leave PA `0x8000_2000` untouched; control accesses to canonical `0x8000_2000` and `0xFFFF_FFC0_8000_2000` MUST succeed.
2. `lsu_mf2_emul.S` (#32): verify `vle64.v` / `vse64.v` at `e16/mf2` (`EMUL=2`), `vle32.v` / `vse32.v` at `e8/mf2` (`EMUL=2`), `vle64.v` / `vse64.v` at `e8/mf2` (`EMUL=4`), `vlse64.v` at `e16/mf2`, and `e8/mf4` / `e8/mf8` controls.
3. `lsu_seg_neg_stride.S` (#33): verify `vlsseg4e32.v` and `vssseg4e32.v` with `vl = 1` and `vl = 4`, negative strides `-16` and `-32`, plus `vlsseg2e64.v` / `vssseg2e64.v` with negative stride `-16`, and positive-stride controls.
