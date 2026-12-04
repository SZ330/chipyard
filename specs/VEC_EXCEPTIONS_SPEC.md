# RVV 1.0 Precise Vector Exceptions Specification

## 1. Architecture and OVI Exception Contract {#ovi-contract}

Per the RISC-V Vector Extension 1.0 specification and `generators/boom/README-TT.md`, Ocelot currently lacks precise vector exception support:
- `OviWrapper` hardcodes `vill = 0` when forming `vpu.io.issue_vcsr` (`ovi_wrapper/ovi.scala:506`).
- `tt_vpu_ovi.sv` hardcodes `completed_illegal <= 0` and `completed_vstart <= 0` (`tt_vpu_ovi.sv:1216-1217`).
- `tt_id.sv` only flags `illegal_op = (instrn_id == 32'h0)`.
- `ls_decode.scala` documents illegal vector load/store checks in comments (`TODO: add to outputs`) without asserting them.
- `OviWrapper` / `OviWrapperWrapper` / BOOM `ROB` / `LSU` do not propagate vector illegal-instruction or vector memory faults into `rob.io.com_xcpt` or update `vstart` on trap.

The OVI and BOOM integration MUST establish the following end-to-end exception contract:

1. **CSR propagation into VPU:** `OviWrapper` MUST pass the real `io.vconfig.vtype.vill` bit into `vpu.io.issue_vcsr[39]` (replacing hardcoded `0.U(1.W)`).
2. **VPU completion signaling:**
   - When an issued vector instruction is illegal, `tt_vpu_ovi` MUST complete it with `completed_valid = 1`, `completed_sb_id = <id>`, `completed_illegal = 1`, `completed_vxsat = 0`, `completed_fflags = 0`, without modifying any vector register (`v0..v31`) or asserting `memop_sync_start`.
   - `OviWrapper` MUST handle a vector load/store that completes with `completed_illegal = 1` cleanly without hanging `vLSIQueue`, `sbIdQueue`, `outstanding_ctr`, `loadGen`, or `storeGen`.
3. **BOOM ROB exception reporting:**
   - Vector illegal-instruction exceptions MUST be recorded in the ROB entry for the faulting `rob_idx` with `cause = Causes.illegal_instruction` (`2`) and `mtval = 0` (BOOM's `tval_valid` convention: `tval` is only written for address-misaligned/access/page faults), and taken precisely when that instruction reaches ROB head. Exception tests MUST assert `mtval == 0` for vector illegal-instruction traps. `mtval` for **scalar** illegal-instruction traps is outside this specification and tests MUST NOT assert its value.
   - Vector memory exceptions (load/store address misaligned, load/store access fault, load/store page fault) MUST be recorded in the ROB entry for the faulting `rob_idx` with the standard RISC-V `mcause` (`4, 5, 6, 7, 13, 15`), `mtval = faulting_element_address`, and the faulting element index `vstart_exc`. Because Ocelot generates and checks vector memory addresses on the BOOM side (`loadGen`/`storeGen`/LSU), not in the VPU, the faulting element index and address MUST be carried LSU/`loadGen`/`storeGen` -> `OviWrapper` -> ROB; `tt_vpu_ovi.completed_vstart` MAY remain `0` and is not part of this path.
4. **CSR updates on vector trap:**
   - `mepc` (or `sepc` if delegated) MUST hold the PC of the trapping vector instruction.
   - On an **illegal-instruction** vector trap, `vstart` MUST remain unchanged (not reset to 0 by the faulting instruction) and `vxsat`/`fflags` MUST NOT be modified.
   - On a **vector memory fault** at active element index `k`, `CSRFile`'s `vstart` MUST be updated to `k` on trap commit (overriding the normal post-issue reset to 0).
   - On normal (non-trapping) completion of any non-`vset*vl*` vector instruction, `vstart` MUST be reset to `0` at commit (not speculatively before commit!).

## 2. Illegal Vector Instruction Conditions {#illegal-instructions}

An illegal-instruction exception (`mcause = 2`) MUST be raised precisely for any vector instruction (other than `vsetvli` / `vsetivli` / `vsetvl`) satisfying any of the following RVV 1.0 conditions:

1. **Invalid `vtype` (`vill == 1`):** Any vector arithmetic, mask, permutation, load, or store instruction (except whole-register moves `vmv<nr>r.v` and whole-register loads/stores `vl<nf>r.v` / `vs<nf>r.v`, which ignore `vtype` per RVV 1.0) executed when `vtype.vill == 1`.
2. **Vector extension disabled (`mstatus.VS == Off`):** Executing any vector instruction (including `vset*vl*` and vector CSR accesses) when `mstatus.VS == 2'b00` (if `VS` field is active in `CSRFile`).
3. **Reserved encodings & unsupported element widths:**
   - Vector load/store with `mew` (`inst[28]`) `== 1`.
   - Only `width` (`inst[14:12]`) values `{000, 101, 110, 111}` (`EEW in {8, 16, 32, 64}`) on opcodes `LOAD-FP` (`0x07`) / `STORE-FP` (`0x27`) encode vector loads/stores. Widths `001`, `010`, `011` are scalar FP loads/stores (`flh`/`flw`/`fld` and stores) and width `100` is scalar `flq`/`fsq`; these are **not** vector instructions and are outside this specification (unsupported ones such as `flq`/`fsq` trap through BOOM's existing scalar decode). The vector decode path MUST NOT claim or trap them.
   - Vector load/store with reserved `mop` (`inst[27:26]`) or reserved `lumop`/`sumop` (`inst[24:20]`) for unit-stride ops (only `00000` normal, `01000` whole-reg, `01011` mask, `10000` fault-only-first load are legal).
   - Whole-register load/store with `nf` not in `{0, 1, 3, 7}` (i.e. `NFIELDS` not in `{1, 2, 4, 8}`).
   - Narrowing/widening arithmetic instructions when `2*SEW > ELEN` (i.e. `SEW == 64` for `ELEN = 64`).
4. **Effective LMUL (`EMUL`) out of range:**
   - For vector loads/stores (except whole-register and mask loads/stores): `EMUL = (EEW / SEW) * LMUL` MUST satisfy `1/8 <= EMUL <= 8`.
   - For widening/narrowing arithmetic: `2 * LMUL` MUST be `<= 8` (i.e. `LMUL = 8` is illegal for widening/narrowing ops).
   - For segment loads/stores: `EMUL * NFIELDS <= 8`.
5. **Register group alignment & out-of-range registers:**
   - For any operand or destination with effective register group multiplier `M in {2, 4, 8}`, its register specifier MUST be a multiple of `M` (`reg % M == 0`).
   - For segment loads/stores: `vd + NFIELDS * max(1, EMUL) <= 32` (no wraparound past `v31`).
6. **Prohibited destination/source overlap:**
   - Masked instructions (`vm == 0`) where destination register group overlaps `v0` (except instructions whose destination is a mask register such as compares/carry-out, per RVV 1.0 §5.3).
   - Widening/narrowing ops violating RVV 1.0 §5.2 overlap rules (e.g., widening destination overlapping source unless highest-numbered part of destination overlaps lowest-numbered part for `LMUL >= 1`, or narrowing destination overlapping high part of wide source).
   - Indexed loads where destination register group overlaps index register group `vs2` (unless `EEW_data == EEW_index` and `nf == 1` per RVV 1.0 §7.6).
7. **Non-zero `vstart` on instructions that do not allow it:**
   - Reductions, `vcompress`, `viota`, `vcpop`, `vfirst`, `vmsbf`/`vmsif`/`vmsof` with `vstart != 0` MUST raise illegal instruction per RVV 1.0 §3.7.

## 3. Vector Load/Store Memory Exceptions and `vstart` Precision {#memory-exceptions}

1. **Element-ordered fault detection:**
   - For vector loads and stores, memory operations are tracked with their architectural element index `elem_idx` (`vstart <= elem_idx < vl`).
   - Masked-off elements (`vm == 0 && v0[elem_idx] == 0`), elements `< vstart`, and tail elements `>= vl` MUST NOT raise memory exceptions (they are inactive).
   - If multiple elements of the same vector memory instruction fault (e.g. out-of-order LSU checks), the reported exception MUST correspond to the **lowest** active faulting element index `k` (`min(elem_idx)` among faulting active elements).
2. **State visibility on fault at element `k`:**
   - Elements `< k` may have completed (for stores, committed to memory; for loads, written to destination vector registers).
   - Elements `>= k` MUST NOT modify memory (for stores) or corrupt destination registers past `k` (for loads, writes for elements `>= k` must be suppressed or rolled back before trap).
   - On trap commit, `CSRFile` sets `vstart = k`, `mcause` = load/store misaligned/access/page fault, `mtval` = faulting virtual/physical address of element `k`, and `mepc` = PC of the vector memory instruction.
3. **Trap-handler resumption:**
   - When the trap handler fixes the cause (or adjusts pointers/mappings) and executes `mret`, re-executing the vector memory instruction with `vstart = k` resumes cleanly from element `k` through `vl - 1`, preserves elements `0 .. k-1`, and resets `vstart` to `0` upon successful completion.
4. **Unit-stride fault-only-first loads (`vle<eew>ff.v`):**
   - If element `0` (when `vstart == 0` and active) faults, take the normal exception with `vstart = 0`.
   - If element `k > 0` faults, do **not** trap; instead shrink `vl` to `k` (`CSRFile.set_vl`), reset `vstart = 0`, and complete normally without modifying elements `>= k` (per RVV 1.0 §7.7).

## 4. Speculation, Squash, and Precise Commit {#speculation-and-commit}

1. **In-order trap commitment:** A vector instruction that faults while speculative (behind an unresolved branch or an older faulting instruction) MUST NOT take a trap or mutate `vstart`, `vl`, `vtype`, `vxsat`, or `fflags` until it becomes the oldest uncommitted instruction at ROB head.
2. **Clean squash recovery:** When an older branch mispredicts or an older instruction traps:
   - All younger vector instructions in `OviReqQueue`, `OviScoreboard`, `vLSIQueue`, `decoder_buffer`, `loadGen`/`storeGen` (`loadGen.io.kill` / `storeGen.io.kill`), and `tt_vpu_ovi` (`dispatch_kill`) MUST be cleanly flushed without leaking scoreboard entries, credits, or `outstanding_ctr` counts.
   - `vstart` MUST NOT be prematurely cleared on speculative issue; clearing `vstart` to `0` MUST happen only when a non-trapping vector instruction commits (or be restored on squash).
3. **No deadlock after trap:** Returning from a trap handler via `mret` and executing subsequent scalar and vector instructions MUST proceed without hanging issue credits, scoreboard slots, or the OVI memory sync handshake.

## 5. Verification Requirements {#verification}

1. **Full SoC RVV Exception Tests (`tests/rvv/exc_tests/`):**
   Bare-metal RISC-V assembly tests with an M-mode trap handler (`mtvec`) compiled with `riscv64-unknown-elf-gcc -march=rv64imafdcv` and run on `SmallBobcatConfig` Verilator covering:
   - **Illegal instructions:**
     - `vill == 1` (e.g., `vsetvli` with reserved SEW/LMUL followed by `vadd.vv` -> `mcause == 2`, `mepc` points to `vadd.vv`, `vstart` unchanged).
     - Unaligned register group (`LMUL = 2`, `vadd.vv v1, v2, v4` -> `mcause == 2`).
     - Mask overlap (`vm = 0`, `vadd.vv v0, v2, v4, v0.t` -> `mcause == 2`).
     - Illegal vector load/store (`mew = 1`, invalid `EMUL`, segment `EMUL * nf > 8` -> `mcause == 2`, pipeline does not hang afterward).
     - Non-zero `vstart` on reduction (`vredsum.vs` with `vstart = 1` -> `mcause == 2`).
     - Recovery: trap handler advances `mepc += 4`, executes `mret`, and subsequent valid vector ops execute and pass.
   - **Vector memory exceptions & `vstart` resumption:**
     - Vector load and vector store faulting at element `k = 0` and at mid-vector element `k > 0` (e.g., invalid/unmapped physical address via PMP or unmapped address region causing access fault, or misaligned if enforced): verify `mcause`, `mepc`, `mtval`, `vstart == k`, and that elements `>= k` were not overwritten.
     - Verify masked-off faulting element (`v0[k] == 0`) does **not** trap.
     - Verify trap handler fixes the condition (e.g., updates PMP/mapping) and executes `mret`, resuming from `vstart = k` to completion with exact final vector/memory contents and `vstart == 0` afterward.
     - Verify `vle32ff.v` faulting at element `k > 0` shrinks `vl = k` without trapping.
   - **Speculative exception squash:**
     - Taken branch jumping over an illegal vector instruction (or faulting vector load) MUST NOT trap, MUST NOT alter `vstart`/`vxsat`, and MUST NOT stall subsequent vector instructions.
2. **Baseline regression:** All existing tests in `tests/rvv/bringup_tests/` MUST continue to pass with zero regressions.
