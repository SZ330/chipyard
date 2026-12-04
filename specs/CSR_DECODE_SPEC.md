# CSR, Decode, Speculation & Scoreboard Fixes Specification

Covers `tenstorrent/riscv-ocelot` GitHub issues **#4**, **#13**, **#16**, **#17**, **#19**, and **#20** in `generators/boom`.

## 1. Illegal Instruction When `mstatus.VS == Off` (#13) {#vs-off}

Per RVV 1.0 ("Vector Context Status in `mstatus`"), attempting to execute **any** vector instruction (`vsetvl`, `vsetvli`, `vsetivli`, vector arithmetic, vector loads/stores) when `mstatus.VS == 2'b00` (`Off`) MUST raise a precise illegal-instruction exception (`mcause = 2`, `mepc = instruction PC`, `mtval = 0`).

1. **Root cause:** `rocket-chip`'s `CSRFile` already computes `io_dec.vector_illegal := io.status.vs === 0.U || reg_mstatus.v && reg_vsstatus.vs === 0.U || !reg_misa('v'-'a')` and delivers it to BOOM's `DecodeUnit` as `io.csr_decode.vector_illegal`, but `generators/boom/src/main/scala/exu/decode.scala` omits `cs.is_vec && io.csr_decode.vector_illegal` from `id_illegal_insn`.
2. **Requirement:** Gate `id_illegal_insn` in `decode.scala` with `cs.is_vec && io.csr_decode.vector_illegal`.
3. **Behavior:**
   - When `mstatus.VS == Off`, `vsetivli`, `vsetvli`, `vsetvl`, vector arithmetic (`vadd.vv`, etc.), and vector load/store (`vle32.v`, `vse32.v`, etc.) MUST trap at decode with `mcause = 2` and `mepc = PC`, without modifying `rd`, `vl`, `vtype`, `vstart`, `v0..v31`, or memory.
   - When `mstatus.VS != Off` (`Initial`, `Clean`, or `Dirty`), all legal vector instructions MUST continue to execute normally.

## 2. `mstatus.VS` Dirty Tracking (`set_vs_dirty`) (#17) {#vs-dirty}

Per RVV 1.0, when `mstatus.VS` is `Initial` (`01`) or `Clean` (`10`), committing any instruction that modifies vector state (including `vset*` modifying `vl`/`vtype`, vector arithmetic, vector loads, and vector CSR writes) MUST set `mstatus.VS = Dirty` (`11`) and `mstatus.SD = 1`.

1. **Root cause:** `generators/boom/src/main/scala/exu/core.scala` sets `csr.io.vector.get.set_vs_dirty := DontCare`, which FIRRTL ties to `0`.
2. **Requirement:** Drive `csr.io.vector.get.set_vs_dirty` in `core.scala` at ROB commit whenever a committing architectural uop has `u.is_vec`:
   `(rob.io.commit.arch_valids zip rob.io.commit.uops).map { case (v, u) => v && u.is_vec }.reduce(_ || _)`
   (a pure vector store that does not modify vector registers or CSRs may still set `VS = Dirty` under RVV 1.0 conservative tracking; committing `vset*`, vector arithmetic, and vector loads MUST set `VS = Dirty` and `SD = 1`).
3. **Speculation invariant:** A squashed/trapping vector instruction MUST NOT set `mstatus.VS = Dirty`.

## 3. Non-Speculative `vset{i}vl{i}` CSR Updates & Queue Trap Kill (#16) {#vset-nonspec}

Wrong-path `vsetvl`, `vsetvli`, and `vsetivli` instructions (behind a mispredicted branch or younger than a trapping instruction) MUST NOT modify architectural `vl`, `vtype`, or `vstart`.

1. **Root causes:**
   - `OviReqQueue` (`generators/boom/src/main/scala/exu/execution-units/ovi.scala`) lets `vset*` uops bypass PNR and fire `VecConfigUnit`, which immediately writes `CSRFile` `set_vtype`/`set_vl` before branch resolution or older exceptions.
   - `core.scala` drives `exe_units.vec_exe_unit.io.ovi.exception := csr.io.exception && csr.io.status.xs.orR`, where `status.xs` is hardwired `0`, so traps NEVER flush `OviReqQueue` or `OviScoreboard`.
2. **Requirements:**
   - Drive `exe_units.vec_exe_unit.io.ovi.exception := csr.io.exception` directly in `core.scala` (do NOT mask with `csr.io.status.xs.orR`).
   - Hold `vset*` (`req_queue_uopc_is_config`) in `OviReqQueue` until `req_queue.io.deq.bits.uop.rob_idx === io.core.rob_head_idx` (non-speculative ROB head), matching the existing `vstart_block` pattern, so `VecConfigUnit` never writes `vl`/`vtype` speculatively.
   - Ensure `OviReqQueue` kills entries on `io.core.exception` and branch mispredicts cleanly without hanging subsequent instructions.

## 4. `vsetvl` / `vsetvli` / `vsetivli` Reset `vstart` to Zero (#19) {#vset-vstart}

Per RVV 1.0 (`vstart`), **all** vector instructions — explicitly including `vsetvl`, `vsetvli`, and `vsetivli` — MUST reset `vstart` to `0` upon committing.

1. **Root cause:** `core.scala` currently resets `vstart` at ROB commit only for `uopc === uopVEC`, omitting `uopVSET` / `set_vtype.valid`.
2. **Requirement:** When a non-trapping `vsetvl`, `vsetvli`, or `vsetivli` commits (and `vstart != 0`), reset `csr.io.vector.get.set_vstart` to `0` (while preserving trap `rob.io.com_vstart.valid` priority).
3. **Speculation invariant:** A squashed wrong-path `vset*` MUST NOT clear `vstart`.

## 5. Reserved `zimm` Bits in `vsetvli` / `vsetivli` (#20) {#vset-zimm}

Per RVV 1.0 (`vtype`), bits `vtype[XLEN-2:8]` are reserved; any non-zero value in those bits is unsupported and MUST set `vtype = {1'b1, {(XLEN-1){1'b0}}}` (`vill = 1`, all other bits `0`), `vl = 0`, and write `rd = 0`.

1. **Root cause:** `VecConfigUnit` (`generators/boom/src/main/scala/exu/execution-units/ovi.scala`) builds `vtype_imm` using only `imm_packed(15,8)` (`zimm[7:0]`), silently discarding `zimm[10:8]` for `vsetvli` (`inst[30:28]`) and `zimm[9:8]` for `vsetivli` (`inst[29:28]`).
2. **Requirement:** Construct `vtype_imm` preserving the full immediate width:
   - For `vsetvli` (`inst[31] == 0`): 11-bit `zimm[10:0]` (`imm_packed(18,8)`).
   - For `vsetivli` (`inst[31] == 1`, `inst[30] == 1`): 10-bit `zimm[9:0]` (`0.U(1.W) ## imm_packed(17,8)`).
   - Equivalent expression: `(!io.req.bits.uop.imm_packed(19) && io.req.bits.uop.imm_packed(18)) ## io.req.bits.uop.imm_packed(17,8)` zero-extended to `xLen` so `VType.fromUInt` detects any non-zero reserved bit and sets `vill = 1`, `vl = 0`, matching `vsetvl`.

## 6. `OviScoreboard` Wrap-Bit & Slot-Validity Fix (#4) {#ovi-sb-wrap}

`OviScoreboard` (`generators/boom/src/main/scala/exu/ovi_wrapper/ovi_sb.scala`) MUST NEVER allocate or issue an `sb_id` that is already occupied in the VPU (preventing `tt_vpu_ovi_assert.sv:76 cannot_issue_twice_assume`).

1. **Root cause:**
   - `head` and `tail` are `(log2Ceil(SB_SIZE) + 1)`-bit pointers whose MSB is the wrap bit, but `ovi_sb.scala` advances them with `wrapInc(tail, SB_SIZE)` / `wrapInc(head, SB_SIZE)`, wrapping at `SB_SIZE` (`32`) instead of `2 * SB_SIZE` (`64`). Thus the wrap bit is permanently `0` and `full` is permanently `false`.
   - `io.insert.ready := !full` does not verify `sb_state(tail_ptr) === SBState.INVALID`. When `>= SB_SIZE` vector instructions are in flight (or `head` stalls behind a long-latency op), `io.insert.fire` fires while `sb_state(tail_ptr) != INVALID`, re-issuing the same `issue_sb_id` repeatedly.
2. **Requirements:**
   - Wrap `head` and `tail` modulo `2 * SB_SIZE` (`tail := tail + 1.U`, `head := head + 1.U`, since `SB_SIZE` is a power of 2 and the pointers are `log2Ceil(SB_SIZE) + 1` bits wide).
   - Gate `io.insert.ready := !full && (sb_state(tail_ptr) === SBState.INVALID)`.
   - Verify with a burst stress test of `>= 48` back-to-back vector instructions (including long-latency ops mixed with short ops and branch mispredicts) that no scoreboard assertion or `cannot_issue_twice_assume` fires.

## 7. Verification Requirements {#csr-decode-verification}

Add RVV assembly tests in `tests/rvv/csr_decode_tests/*.S` run by `make csr-decode-test`:
1. `vs_off_trap.S` (#13): with `mstatus.VS = Off`, verify `vsetivli`, `vsetvli`, `vadd.vv`, `vle32.v`, `vse32.v` each trap with `mcause = 2`, `mtval = 0`, exact `mepc`, and no state modification; verify they succeed when `VS != Off`.
2. `vs_dirty.S` (#17): from `VS = Initial` and `VS = Clean`, verify committing `vsetivli`, `vadd.vv`, and `vle32.v` each set `mstatus.VS = Dirty (3)` and `mstatus.SD = 1`; verify a squashed/trapping vector op does NOT set `VS = Dirty`.
3. `vset_nonspec.S` (#16): verify wrong-path `vsetivli` / `vsetvli` behind a mispredicted branch (using a long integer `div` dependency chain to keep the branch unresolved) AND younger than a faulting scalar load (`mcause = 5`) do NOT alter `vl`, `vtype`, or `vstart`.
4. `vset_vstart_zimm.S` (#19, #20): verify `vsetivli`/`vsetvli`/`vsetvl` reset non-zero `vstart` to `0` (and wrong-path `vset*` does not); verify `vsetvli` with `zimm = 0x110` / `0x598` and `vsetivli` with `zimm = 0x110` set `vtype = 0x8000000000000000`, `vl = 0`, `rd = 0` matching `vsetvl`.
5. `sb_stress.S` (#4): issue `>= 48` back-to-back vector ops (mixing multi-cycle `vdiv`/`vrem` with `vadd` and speculative branches) and verify exact results with zero assertion failures.
