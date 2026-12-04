/* mstatus.VS dirty tracking (specs/CSR_DECODE_SPEC.md sec 2, 7.2; issue #17).
 * FS is kept Clean and no FP instruction runs, so mstatus.SD reflects VS only.
 * Testnum map (FAIL writes (testnum<<1)|1):
 *   100s+10op+{0,1,2}, s = start VS (1 Initial, 2 Clean), op: 0 vsetivli,
 *     1 vadd.vv, 2 vle32.v : +0 VS==3 after commit, +1 SD==1, +2 precondition
 *     (VS==s, SD==0 before the op)
 *   310-315 illegal vadd.vv from Clean (misaligned group, mcause 2): 310 trap,
 *     311 mtval, 313 count, 314/315 VS stays 2 / SD==0 afterwards
 *   320-323 faulting vle32.v (mcause 5): 320 trap, 321 count, 322/323 VS/SD
 *   340-344 fault at k==vstart keeps VS Clean; 350-354 fault at k>vstart => VS Dirty
 *   400..  squashed wrong-path vector ops (3 cold forward branches) keep VS==2,
 *     SD==0 (400,401, 410,411, 420,421); 430,431 positive control: a real
 *     vadd.vv afterwards makes VS==3, SD==1
 * Define SPIKE_REF to skip the mtval==0 check and the 322/323 check (spike
 * dirties VS on a faulting vector load).
 */
#include "../exc_tests/exc_common.h"

        /* mstatus := MPP=3, FS=Clean(2), VS=val */
        .macro SET_ST val
        li      t5, 0x5800 | ((\val)<<9)
        csrw    mstatus, t5
        .endm

        .macro CHECK_VS val, sd, tn
        csrr    t4, mstatus
        srli    t5, t4, 9
        andi    t5, t5, 3
        CHECK_EQ t5, \val, \tn
        srli    t5, t4, 63
        CHECK_EQ t5, \sd, (\tn)+1
        .endm

        .macro PRE s, tn
        CHECK_VS \s, 0, \tn
        .endm

        /* Setup vtype/vl/data while VS is anything, then drop to start VS */
        .macro SETUP s
        SET_ST  3
        li      t0, 4
        vsetvli t0, t0, e32, m1, tu, mu
        la      a4, dbuf
        vle32.v v1, (a4)
        csrwi   vstart, 0
        SET_ST  \s
        .endm

        .macro DIRTYCASE s
        SETUP   \s
        CHECK_VS \s, 0, 100*\s+2
        vsetivli t0, 3, e16, m1, tu, mu
        CHECK_VS 3, 1, 100*\s+0

        SETUP   \s
        CHECK_VS \s, 0, 100*\s+12
        vadd.vv v2, v1, v1
        CHECK_VS 3, 1, 100*\s+10

        SETUP   \s
        CHECK_VS \s, 0, 100*\s+22
        vle32.v v3, (a4)
        CHECK_VS 3, 1, 100*\s+20
        .endm

        /* wrong path of a cold forward branch whose condition comes from a
         * long div chain; branch is architecturally taken (a2 == 1). */
        .macro SQUASH tn, wp:vararg
        li      t0, 1
        li      t1, 1000000007
        div     a2, t1, t1
        div     a2, a2, t0
        div     a2, a2, t0
        div     a2, a2, t0
        div     a2, a2, t0
        div     a2, a2, t0
        bnez    a2, 1f
        \wp
        \wp
        \wp
1:      nop
        .endm

RVV_TEST_BEGIN
        SET_TRAP_SKIP 1

        DIRTYCASE 1
        DIRTYCASE 2

        /* ---- trapping ops from Clean must not set Dirty ---- */
        li      t1, 4
        /* vtype must be e32,m2 for the misaligned-group case; set it Dirty-side
         * first, then return to Clean */
        SET_ST  3
        vsetvli t0, t1, e32, m2, tu, mu
        csrwi   vstart, 0
        SET_ST  2
        CLEAR_TRAP
t310:   vadd.vv v3, v2, v4                      /* vd=v3 not aligned to LMUL=2 */
        /* no ILL_CHECK: its csrwi vstart would itself (legitimately) dirty VS */
        CHECK_TRAP 2, t310, 310
        CHECK_MTVAL0 311
        CHECK_TRAP_COUNT 1, 313
        CHECK_VS 2, 0, 314
        SET_ST  3
        vsetvli t0, t1, e32, m1, tu, mu
        li      a6, TOP
        csrwi   vstart, 0
        SET_ST  2
        CLEAR_TRAP
t320:   vle32.v v4, (a6)                        /* unmapped: load access fault */
        CHECK_TRAP 5, t320, 320
        CHECK_TRAP_COUNT 1, 321
#ifndef SPIKE_REF
        /* spike marks VS dirty before a vector load faults (pre-fault
         * dirty_vs_state); the spec requires it to stay Clean on RTL. */
        CHECK_VS 2, 0, 322
#endif

        /* fault at element k == current vstart (2): vstart does not change, so VS
         * must stay Clean (rocket-chip dirties VS on any set_vstart write).
         * 340 trap, 341 count, 342/343 VS/SD, 344 vstart stays 2 */
        SET_ST  3
        csrwi   vstart, 2
        SET_ST  2
        li      a6, TOP-8                       /* elements 0,1 mapped, element 2 at TOP faults */
        CLEAR_TRAP
t340:   vle32.v v4, (a6)
        CHECK_TRAP 5, t340, 340
        CHECK_TRAP_COUNT 1, 341
#ifndef SPIKE_REF
        CHECK_VS 2, 0, 342
#endif
        CHECK_CSR_EQ vstart, 2, 344
        csrwi   vstart, 0

        /* fault at element k=2 > vstart (0): vstart becomes 2, an architectural
         * vector-state change, so VS becomes Dirty. 350 trap, 351 count,
         * 352/353 VS==3/SD==1, 354 vstart==2 */
        SET_ST  2
        li      a6, TOP-8
        CLEAR_TRAP
t350:   vle32.v v4, (a6)
        CHECK_TRAP 5, t350, 350
        CHECK_TRAP_COUNT 1, 351
        CHECK_VS 3, 1, 352
        CHECK_CSR_EQ vstart, 2, 354
        csrwi   vstart, 0

        /* ---- squashed wrong-path vector ops ---- */
        SETUP   2
        SQUASH  400, vadd.vv v2, v1, v1
        CHECK_VS 2, 0, 400
        SETUP   2
        SQUASH  410, vle32.v v3, (a4)
        CHECK_VS 2, 0, 410
        SETUP   2
        SQUASH  420, vmv.v.i v4, 7
        CHECK_VS 2, 0, 420
        /* positive control */
        vadd.vv v2, v1, v1
        CHECK_VS 3, 1, 430
        PASS
RVV_EXC_TEST_END
        .data
        .align  4
dbuf:   .word 1, 2, 3, 4
