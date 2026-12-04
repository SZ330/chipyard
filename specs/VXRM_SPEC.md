# RVV 1.0 Fixed-Point Rounding Modes (`vxrm`) & Saturation (`vxsat`) Specification

## 1. Scope and Affected Instructions {#scope}

Per the RISC-V Vector Extension 1.0 specification (Section 12, Vector Fixed-Point Arithmetic Instructions) and `generators/boom/README-TT.md`, the integer VPU currently only works reliably for `vxrm == 0` (`rnu`) and hardcodes `completed_vxsat <= 0` (`tt_vpu_ovi.sv`) / `io.core.set_vxsat := DontCare` (`execution-units/ovi.scala`).

This specification covers:

1. **Averaging add/subtract (uses `vxrm`, does not saturate):**
   - `vaaddu.vv`, `vaaddu.vx`
   - `vaadd.vv`, `vaadd.vx`
   - `vasubu.vv`, `vasubu.vx`
   - `vasub.vv`, `vasub.vx`
2. **Saturating fractional multiply with rounding (uses `vxrm`, sets `vxsat` on overflow):**
   - `vsmul.vv`, `vsmul.vx`
3. **Scaling right shift (uses `vxrm`, does not saturate):**
   - `vssrl.vv`, `vssrl.vx`, `vssrl.vi`
   - `vssra.vv`, `vssra.vx`, `vssra.vi`
4. **Narrowing fixed-point clip (uses `vxrm`, sets `vxsat` on saturation):**
   - `vnclipu.wv`, `vnclipu.wx`, `vnclipu.wi`
   - `vnclip.wv`, `vnclip.wx`, `vnclip.wi`
5. **Single-width saturating add/subtract (does not use `vxrm`, sets `vxsat` on saturation):**
   - `vsaddu.vv`, `vsaddu.vx`, `vsaddu.vi`
   - `vsadd.vv`, `vsadd.vx`, `vsadd.vi`
   - `vssubu.vv`, `vssubu.vx`
   - `vssub.vv`, `vssub.vx`

All instructions above must work across `SEW in {8, 16, 32, 64}` (for `vnclip[u]`, destination `SEW in {8, 16, 32}` and source `2*SEW in {16, 32, 64}`), across all legal `LMUL` values (`1/8, 1/4, 1/2, 1, 2, 4, 8`), both unmasked (`vm=1`) and masked (`vm=0`), and with arbitrary `vl` and `vstart`.

## 2. Rounding Mode Semantics (`vxrm`) {#rounding-semantics}

Given an unrounded integer value `v` right-shifted by `d` bits (where `d = 1` for `vaadd[u]`/`vasub[u]`, `d = SEW - 1` for `vsmul`, and `d = shift_amount` masked to `log2(SEW)` or `log2(2*SEW)` bits for `vssrl`/`vssra`/`vnclip[u]`):

Let:
- `v[d]` be the least-significant retained bit (`bit d`),
- `v[d-1]` be the most-significant discarded bit (`0` when `d == 0`),
- `v[d-2:0]` be the OR-reduction of all lower discarded bits (`0` when `d <= 1`),
- `v[d-1:0]` be the OR-reduction of all discarded bits (`0` when `d == 0`).

The rounding increment `r` added to `(v >> d)` MUST follow RVV 1.0 Table 4 exactly for all four `vxrm` encodings:

| `vxrm` | Mode | Name | Rounding increment `r` |
|---|---|---|---|
| `2'b00` | `rnu` | Round-to-nearest-up | `v[d-1]` |
| `2'b01` | `rne` | Round-to-nearest-even | `v[d-1] & (|v[d-2:0] | v[d])` |
| `2'b10` | `rdn` | Round-down (truncate) | `1'b0` |
| `2'b11` | `rod` | Round-to-odd (jam) | `~v[d] & |v[d-1:0]` |

### 2.1 Special Cases & RTL Invariants

1. **Shift amount `d == 0`** (`vssrl`, `vssra`, `vnclipu`, `vnclip`): No bits are discarded, so `v[d-1] == 0`, `|v[d-2:0] == 0`, `|v[d-1:0] == 0`, and `r == 0` in all four `vxrm` modes.
2. **Shift-out bit extraction across element widths (`tt_vec_iadd.sv`):**
   - For multi-stage right shifts (`src2_rs8` -> `src2_rs16` -> `src2_rs32` -> `src2_rs64`), the discarded-bit vectors (`o_src2_rs16_dm1to0_1a`, `o_src2_rs32_dm1to0_1a`, `o_src2_rs64_dm1to0_1a`) MUST assemble discarded bits from the **low** half of each element (`i*2`, not `i*2+1`) so `v[d-1]` and sticky bits `v[d-2:0]` are exact for every `SEW` (`8, 16, 32, 64`) and every shift amount `0 .. (2*SEW - 1)`.
3. **Averaging `vaadd[u]` / `vasub[u]`:**
   - Exact `(SEW+1)`-bit sum/difference is computed without overflow/wrap before right-shifting by `d = 1` and adding `r` according to `vxrm`.
   - For `vasubu` (unsigned averaging subtract), the `(SEW+1)`-bit difference `vs2 - vs1` is two's-complement signed-extended by the borrow bit so `((vs2 - vs1) >> 1) + r` wraps modulo `2^SEW` as required by RVV 1.0 (never clamping to 0).
   - Rounding increment `r` for `vaadd` / `vasub` must never corrupt the sign bit when summing two maximum-positive or maximum-negative inputs.
4. **`vsmul` (`SEW = 8, 16, 32, 64`):**
   - Product is signed `SEW x SEW -> 2*SEW`, shifted right by `d = SEW - 1`, rounded per `vxrm`, and saturated only on the unique overflow case `(-2^(SEW-1)) * (-2^(SEW-1))` -> `2^(SEW-1) - 1` (setting `vxsat = 1`).
5. **`vnclipu` / `vnclip`:**
   - Rounding is applied to the `(2*SEW)`-bit right-shifted value **before** checking saturation against the destination `SEW`-bit range (`[0, 2^SEW - 1]` for `vnclipu`, `[-2^(SEW-1), 2^(SEW-1) - 1]` for `vnclip`).
   - If rounding increments `2^SEW - 1` (`vnclipu`) or `2^(SEW-1) - 1` (`vnclip`) out of range, the element MUST saturate to the max representable value and set `vxsat = 1` (not wrap to `0` or `-2^(SEW-1)`).
6. **CSR-to-VPU ordering:**
   - A CSR write to `vxrm` (`0x00A`) or `vcsr` (`0x00F`) MUST be observed by all subsequent vector instructions in program order, and MUST NOT affect older in-flight vector instructions.

## 3. Saturation & `vxsat` CSR Propagation {#vxsat-propagation}

1. **Per-element masking:** Only **active** elements (`vstart <= i < vl`, and `v0[i] == 1` when `vm == 0`) that actually saturate may assert saturation for an instruction. Masked-off, pre-`vstart`, and tail (`i >= vl`) elements MUST NOT set `vxsat`.
2. **Multi-micro-op / `LMUL > 1` accumulation:** For instructions spanning multiple iterations (`LMUL > 1` or narrowing ops), saturation flags across all active iterations of the instruction are OR-accumulated in `tt_scoreboard_ovi` per `sb_id` (mirroring `fflags` accumulation).
3. **End-to-end OVI & BOOM CSR path:**
   - `tt_vec.o_sat_csr` (or qualified per-stage saturation signal) -> `tt_scoreboard_ovi` -> `tt_vpu_ovi.completed_vxsat`
   - `OviWrapper` -> `OviWrapperWrapper.io.core.set_vxsat` -> `core.scala` -> `CSRFile.io.vector.get.set_vxsat`
4. **Sticky & speculative safety:**
   - `vxsat` in `CSRFile` (and bit 0 of `vcsr`) is sticky: saturating instructions set it to `1`; non-saturating instructions leave it unchanged; only explicit CSR writes (`csrw vxsat` / `csrw vcsr`) clear it.
   - A speculative vector instruction killed by a branch misprediction or an older exception MUST NOT set `vxsat`.

## 4. Verification Requirements {#verification}

1. **Standalone VPU Unit Tests (`tests/vpu_unit/`):**
   - Verilator testbench directly driving `tt_vec_idp` / `tt_vec` across all 4 `vxrm` modes (`0..3`), `SEW = 8, 16, 32, 64`, boundary values (tie-to-even, tie-to-odd, negative numbers, `d = 0`, `d = SEW-1`, max/min saturation, `vnclip` round-into-saturation), comparing against an exact C++ RVV 1.0 reference model.
2. **Full SoC RVV Tests (`tests/rvv/vxrm_tests/`):**
   - Bare-metal RISC-V assembly tests compiled with `riscv64-unknown-elf-gcc -march=rv64imafdcv` and run on `SmallBobcatConfig` Verilator covering:
     - `vaaddu`, `vaadd`, `vasubu`, `vasub`, `vsmul`, `vssrl`, `vssra`, `vnclipu`, `vnclip` under all 4 `vxrm` modes (`csrw vxrm` and `csrw vcsr`).
     - `vxsat` set on saturation for `vsaddu`/`vsadd`/`vssubu`/`vssub`/`vsmul`/`vnclipu`/`vnclip`, sticky preservation across non-saturating ops, and **not** set when saturation occurs only in masked-off or tail elements.
     - Back-to-back `csrw vxrm` switching between consecutive vector instructions to verify pipeline CSR ordering.
   - All existing baseline tests in `tests/rvv/bringup_tests/` MUST continue to pass.
