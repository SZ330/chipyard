/* OviScoreboard stress (specs/CSR_DECODE_SPEC.md sec 6, issue #4).
 * Bursts of >=48 back-to-back vector ops at e32,m8,vl=32: a slow multi-cycle
 * vdiv/vdivu/vrem/vremu heads each burst while 40+ independent vadd.vv (plus
 * wrong-path vector ops behind mispredicted div-chain branches) are issued
 * behind it, so far more than 32 vector ops are in flight and the 32-entry
 * OviScoreboard must not reuse a live sb_id (cannot_issue_twice_assume) or
 * hang. Results are verified exactly against scalar-computed expectations.
 * Data: v8[i]=100+i, v16[i]=(i&3)+3.
 * Testnum map:
 *   1     vl==32 after vsetvli
 *   2-3   round 1: vdiv   result (v24) / vadd result (v0)
 *   4-5   round 2: vrem
 *   6-7   round 3: vdivu then vremu overwrite
 *   8-9   round 4: loop of 8 x (vdiv + 12 vadd + mispredict)
 *   10-11 round 5: alternating vdiv/vrem/vadd >=64 ops, no filler
 *   13    round 0: slow vdiv flood behind faulting load x4 (13 vl, 14 result, 15 trap count)
 *   16-21 round 6: wrong-path vset* inside burst (16-19 results, 20 vl, 21 vtype)
 *   12    final scalar+vector sanity
 */
#include "../common/rvv_test.h"

        .macro BURST n
        .rept   \n
        vadd.vv v0, v8, v16
        .endr
        .endm

        /* cold forward branch, slow condition, wrong path has vector ops that
         * would corrupt results if not squashed */
        .macro MISP
        li      t0, 1
        li      t1, 1
        .rept   6
        div     t0, t0, t1
        .endr
        bnez    t0, 1f
        vsub.vv v0, v8, v16
        vdiv.vv v24, v16, v8
        vadd.vv v8, v8, v8
        vrem.vv v24, v16, v8
1:
        .endm

        .macro WPSET a, b
        li      t0, 1
        li      t1, 1
        .rept   8
        div     t0, t0, t1
        .endr
        bnez    t0, 1f                  /* always taken, cold => mispredicted */
        \a
        \b
        vadd.vv v0, v8, v8
1:
        .endm

        .macro CSRCHK
        csrr    t2, vl
        li      t3, 32
        beq     t2, t3, 2f
        FAIL    20
2:      csrr    t2, vtype
        li      t3, 0x13
        beq     t2, t3, 2f
        FAIL    21
2:
        .endm

        .macro CHK vreg, exp, tn
        la      a4, vbuf
        vse32.v \vreg, (a4)
        la      a5, \exp
        jal     ra, cmp32
        beqz    a6, 2f
        FAIL    \tn
2:
        .endm

RVV_TEST_BEGIN
        SET_TRAP_SKIP 0

        /* expected arrays */
        la      s2, exp_q
        la      s3, exp_r
        la      s4, exp_a
        la      s8, exp_m
        li      s5, 0
        li      s6, 32
1:      addi    t0, s5, 100
        andi    t1, s5, 3
        addi    t1, t1, 3
        divu    t2, t0, t1
        remu    t3, t0, t1
        add     t4, t0, t1
        mul     s7, t0, t1
        slli    a0, s5, 2
        add     a1, s2, a0
        sw      t2, 0(a1)
        add     a1, s3, a0
        sw      t3, 0(a1)
        add     a1, s4, a0
        sw      t4, 0(a1)
        add     a1, s8, a0
        sw      s7, 0(a1)
        addi    s5, s5, 1
        bne     s5, s6, 1b

        /* ---- round 0: flood of multi-cycle ops younger than a faulting load.
         * 26 slow e64,m8 vdiv are issued speculatively behind a late-faulting
         * scalar load (address from a div chain); after the trap the same ops
         * are re-issued while the first batch is still live in the VPU, so
         * >32 sb_ids are outstanding (baseline: exception never flushes the
         * OviScoreboard => sb_id reuse / pipeline hang). 4 iterations. ---- */
        SET_TRAP_SKIP 1
        li      a0, 16
        vsetvli t0, a0, e64, m8, tu, mu
        CHECK_EQ t0, 16, 13
        vid.v   v8
        li      t0, 100
        vadd.vx v8, v8, t0
        vid.v   v16
        vand.vi v16, v16, 3
        vadd.vi v16, v16, 3
        li      s1, 4
        /* each iteration: faulting load, 26 vdiv younger than it */
10:
        li      t0, 0x90000000          /* unmapped -> access fault */
        li      t1, 1
        .rept   10
        div     t0, t0, t1
        .endr
        ld      t2, 0(t0)
        .rept   26
        vdiv.vv v24, v8, v16
        .endr
        addi    s1, s1, -1
        bnez    s1, 10b
        SET_TRAP_SKIP 0
        CHECK_MEM_W trap_count, 0, 4, 15
        la      a3, vbuf
        vse64.v v24, (a3)
        mv      a5, s2
        li      a7, 16
9:      ld      t4, 0(a3)
        lwu     t3, 0(a5)
        beq     t4, t3, 7f
        FAIL    14
7:      addi    a3, a3, 8
        addi    a5, a5, 4
        addi    a7, a7, -1
        bnez    a7, 9b

        li      a0, 32
        vsetvli t0, a0, e32, m8, tu, mu
        CHECK_EQ t0, 32, 1
        vid.v   v8
        li      t0, 100
        vadd.vx v8, v8, t0
        vid.v   v16
        vand.vi v16, v16, 3
        vadd.vi v16, v16, 3

        /* ---- round 1 ---- */
        vdiv.vv v24, v8, v16
        BURST   20
        MISP
        BURST   20
        MISP
        BURST   10
        CHK     v24, exp_q, 2
        CHK     v0, exp_a, 3

        /* ---- round 2 ---- */
        vrem.vv v24, v8, v16
        BURST   16
        MISP
        BURST   16
        MISP
        BURST   16
        CHK     v24, exp_r, 4
        CHK     v0, exp_a, 5

        /* ---- round 3: two slow ops, second overwrites first ---- */
        vdivu.vv v24, v8, v16
        BURST   12
        vremu.vv v24, v8, v16
        BURST   12
        MISP
        BURST   24
        CHK     v24, exp_r, 6
        CHK     v0, exp_a, 7

        /* ---- round 4: loop ---- */
        li      s1, 8
3:      vdiv.vv v24, v8, v16
        BURST   12
        MISP
        addi    s1, s1, -1
        bnez    s1, 3b
        CHK     v24, exp_q, 8
        CHK     v0, exp_a, 9

        /* ---- round 6: wrong-path vset* inside a long burst. A slow vdiv
         * heads >=48 ops; behind a mispredicted (cold, always taken,
         * div-chain) branch sit vsetivli/vsetvli/vsetvl to a very different
         * vl/vtype. They must not touch vl/vtype (spec sec 3): the correct-path
         * vadds and the final vse32 must still cover all 32 elements. ---- */
        li      a1, 3
        li      a2, 0
        vdiv.vv v24, v8, v16
        BURST   12
        WPSET   "vsetivli x0, 1, e8, m1, tu, mu", "vsetvli t3, a1, e64, m1, tu, mu"
        BURST   12
        WPSET   "vsetvli x0, a1, e16, m2, tu, mu", "vsetvl t3, a1, a2"
        BURST   12
        WPSET   "vsetivli t3, 2, e64, m1, tu, mu", "vsetivli x0, 1, e8, m1, tu, mu"
        BURST   16
        CSRCHK
        CHK     v24, exp_q, 16
        CHK     v0, exp_a, 17
        /* second instance: vrem head, vset* wrong paths again */
        vrem.vv v24, v8, v16
        BURST   20
        WPSET   "vsetvli x0, a1, e8, m1, tu, mu", "vsetivli t3, 1, e32, m1, tu, mu"
        BURST   30
        CSRCHK
        CHK     v24, exp_r, 18
        CHK     v0, exp_a, 19

        /* ---- round 5: slow ops back to back, no filler ---- */
        .rept   8
        vdiv.vv v24, v8, v16
        vrem.vv v16, v8, v16            /* WAR/RAW on v16: keep result checkable below */
        vadd.vv v0, v8, v8
        vrem.vv v24, v8, v8
        .endr
        /* v16 changed by the rem above; verify v0 = 2*v8 and v24 = 0 */
        la      a4, vbuf
        vse32.v v0, (a4)
        la      a5, exp_2x
        jal     ra, cmp32
        beqz    a6, 4f
        FAIL    10
4:
        la      a4, vbuf
        vse32.v v24, (a4)
        la      a5, exp_zero
        jal     ra, cmp32
        beqz    a6, 5f
        FAIL    11
5:
        /* ---- 12: final sanity ---- */
        li      a0, 4
        vsetvli t0, a0, e32, m1, tu, mu
        vmv.v.i v1, 9
        vadd.vv v2, v1, v1
        la      a3, vbuf
        vse32.v v2, (a3)
        lwu     t4, 12(a3)
        CHECK_EQ t4, 18, 12
        PASS

/* a4 = actual buffer, a5 = expected; returns a6 = 0 if 32 words equal */
cmp32:
        li      a6, 0
        li      a7, 32
6:      lwu     t4, 0(a4)
        lwu     t3, 0(a5)
        bne     t4, t3, 7f
        addi    a4, a4, 4
        addi    a5, a5, 4
        addi    a7, a7, -1
        bnez    a7, 6b
        ret
7:      li      a6, 1
        ret

RVV_TEST_END
        .data
        .align  4
vbuf:   .fill 64, 4, 0
exp_q:  .fill 32, 4, 0
exp_r:  .fill 32, 4, 0
exp_a:  .fill 32, 4, 0
exp_m:  .fill 32, 4, 0
exp_zero: .fill 32, 4, 0
exp_2x:
        .set i_, 0
        .rept 32
        .word 2*(100+i_)
        .set i_, i_+1
        .endr
