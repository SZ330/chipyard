/* Fault-only-first loads, speculative-exception squash, vstart commit rules.
 * Memory map / fault mechanism: see exc_mem_fault.S (TOP=0x90000000 is the
 * first unmapped byte above the 256MB RAM => access fault, mcause 5/7).
 * Testnum map:
 *  1-4   vle32ff k=2: no trap, vl==2, vstart==0, v8={elems<k loaded, >=k untouched}
 *  5-6   vle32ff k=1: vl==1
 *  7-9   vle32ff k=0: traps (mcause 5, mtval TOP, vstart 0), v8 untouched, vl unchanged
 *  10-11 vle32ff, faulting elem masked off: no trap, vl unchanged
 *  12    vle32ff all elements masked off at faulting address: no trap, vl unchanged
 *  20    taken (slow, data-dependent, cold-predictor) branch over illegal vector insn
 *  21    ... over faulting vector load     22 ... over faulting vector store
 *  23    ... over vsaddu(saturating)+vsetvli (vxsat/vl/vtype must not change)
 *  24    loop (backward branch, 6 iterations) with forward skip over illegal+faulting ops
 *  25    older scalar illegal insn then younger vector illegal: exactly 2 traps, 2nd mepc=vector insn
 *  26    older scalar illegal then younger faulting vle: 2 traps, mcause 5
 *  30-31 vstart=2 vle32 / vse32 (valid memory): prestart elems untouched, vstart==0 after
 *  32    vstart=2 then vadd.vv commits: vstart==0 (arith with vstart!=0; skipped for spike)
 *  40    final recovery
 * Every speculation block ends with a valid vector op whose result is checked
 * (no stall, no leaked state).
 */
#include "exc_common.h"

        /* SPEC_PRE lbl: vstart=5, vxsat=0, slow always-taken branch to lbl.
         * Shadow instructions go between SPEC_PRE and \lbl:. */
        .macro SPEC_PRE lbl
        CLEAR_TRAP
        csrwi   vstart, 5
        csrwi   vxsat, 0
        la      t1, flag
        ld      t1, 0(t1)
        div     t3, t1, t1
        div     t3, t3, t1
        div     t3, t3, t1
        bnez    t3, \lbl
        .endm

        /* After \lbl: nothing trapped, vstart/vxsat/vl/vtype unchanged, then
         * a valid vector op still completes with the right result. */
        .macro SPEC_POST tn
        csrr    t5, vstart
        CHECK_EQ t5, 5, \tn
        csrwi   vstart, 0
        NO_TRAP \tn
        CHECK_CSR_EQ vxsat, 0, \tn
        CHECK_CSR_EQ vl, 8, \tn
        csrr    t5, vtype
        CHECK_EQ_R t5, s1, \tn
        vadd.vv v6, v2, v4
        la      a1, obuf
        sd      zero, 0(a1)
        sd      zero, 8(a1)
        sd      zero, 16(a1)
        sd      zero, 24(a1)
        vse32.v v6, (a1)
        la      a2, dsum
        CHECK_BUF_EQ_D a1, a2, 4, \tn
        vmv.v.i v6, 0
        .endm

RVV_TEST_BEGIN
        SET_TRAP_SKIP 1
        li      a3, 8
        VSET4
        vid.v   v9
        li      t0, 0x70
        vadd.vx v9, v9, t0

        /* ================= fault-only-first ================= */
        INIT_TOP_DATA
        SENT_V8
        li      a0, TOP-8
        CLEAR_TRAP
        vle32ff.v v8, (a0)
        NO_TRAP 1
        CHECK_CSR_EQ vl, 2, 2
        CHECK_CSR_EQ vstart, 0, 3
        VSET4
        VSAVE   v8
        CW      0, 0xb2, 4
        CW      1, 0xb3, 4
        CW      2, SENTV, 4
        CW      3, SENTV, 4

        SENT_V8
        li      a0, TOP-4
        CLEAR_TRAP
        vle32ff.v v8, (a0)
        NO_TRAP 5
        CHECK_CSR_EQ vl, 1, 5
        CHECK_CSR_EQ vstart, 0, 5
        VSET4
        VSAVE   v8
        CW      0, 0xb3, 6
        CW      1, SENTV, 6
        CW      2, SENTV, 6
        CW      3, SENTV, 6

        SENT_V8
        li      a0, TOP
        CLEAR_TRAP
ff0:    vle32ff.v v8, (a0)
        TRAPCHK 5, ff0, TOP, 0, 7
        CHECK_CSR_EQ vl, 4, 9
        VSAVE   v8
        CW      0, SENTV, 8
        CW      1, SENTV, 8
        CW      2, SENTV, 8
        CW      3, SENTV, 8

        SENT_V8
        li      t0, 7
        vmv.s.x v0, t0                  /* elem 3 (faulting) masked off */
        li      a0, TOP-12
        CLEAR_TRAP
        vle32ff.v v8, (a0), v0.t
        NO_TRAP 10
        CHECK_CSR_EQ vl, 4, 10
        VSAVE   v8
        CW      0, 0xb1, 11
        CW      1, 0xb2, 11
        CW      2, 0xb3, 11
        CW      3, SENTV, 11

        SENT_V8
        vmv.s.x v0, zero                /* nothing active */
        li      a0, TOP
        CLEAR_TRAP
        vle32ff.v v8, (a0), v0.t
        NO_TRAP 12
        CHECK_CSR_EQ vl, 4, 12
        VSAVE   v8
        CW      0, SENTV, 12
        CW      3, SENTV, 12

        /* ================= speculation / squash ================= */
        li      a3, 8
        vsetvli t1, a3, e32, m2, tu, mu
        csrr    s1, vtype
        la      t1, da
        vle32.v v2, (t1)
        la      t1, db
        vle32.v v4, (t1)
        vmv.v.i v6, 0
        li      a0, TOP                 /* unmapped base for faulting shadow ops */
        li      s2, -1                  /* saturating operands for vsaddu */
        vmv.v.x v10, s2
        vmv.v.x v12, s2

        .rept   2                       /* twice: second pass may have trained state */
        SPEC_PRE 1f
        vadd.vv v1, v2, v4              /* unaligned group: illegal if committed */
        vadd.vv v1, v2, v4
1:   SPEC_POST 20

        SPEC_PRE 1f
        vle32.v v14, (a0)               /* access fault if committed */
        vle32.v v14, (a0)
1:   SPEC_POST 21

        SPEC_PRE 1f
        vse32.v v6, (a0)
        vse32.v v6, (a0)
1:   SPEC_POST 22

        SPEC_PRE 1f
        vsaddu.vv v14, v10, v12         /* would set vxsat? (0xffffffff+0xffffffff) */
        vsetvli t1, zero, e8, m1, ta, ma
        vadd.vv v1, v2, v4
1:   SPEC_POST 23
        .endr

        /* 24: loop, backward branch + forward skip over illegal/faulting ops */
        li      s2, 6
loop24:
        SPEC_PRE 1f
        vadd.vv v1, v2, v4
        vle32.v v14, (a0)
        vse32.v v6, (a0)
1:   SPEC_POST 24
        addi    s2, s2, -1
        bnez    s2, loop24

        /* 25-26: older scalar illegal + younger vector illegal/faulting */
        CLEAR_TRAP
        .word   0xffffffff
v25:    vadd.vv v1, v2, v4
        CHECK_TRAP 2, v25, 25
        CHECK_TRAP_COUNT 2, 25
        csrwi   vstart, 0
        CLEAR_TRAP
        .word   0xffffffff
v26:    vle32.v v14, (a0)
        CHECK_TRAP 5, v26, 26
        CHECK_MTVAL TOP, 26
        CHECK_TRAP_COUNT 2, 26
        CHECK_TRAP_VSTART 0, 26
        csrwi   vstart, 0
        vsetvli t1, a3, e32, m2, tu, mu

        /* ================= vstart rules ================= */
        VSET4
        SENT_V8
        la      a1, dv
        CLEAR_TRAP
        csrwi   vstart, 2
        vle32.v v8, (a1)
        NO_TRAP 30
        CHECK_CSR_EQ vstart, 0, 30
        VSAVE   v8
        CW      0, SENTV, 30
        CW      1, SENTV, 30
        CW      2, 3, 30
        CW      3, 4, 30

        la      a2, obuf2
        CLEAR_TRAP
        csrwi   vstart, 2
        vse32.v v9, (a2)
        NO_TRAP 31
        CHECK_CSR_EQ vstart, 0, 31
        lwu     t5, 0(a2)
        CHECK_EQ t5, SMEM, 31
        lwu     t5, 4(a2)
        CHECK_EQ t5, SMEM, 31
        lwu     t5, 8(a2)
        CHECK_EQ t5, 0x72, 31
        lwu     t5, 12(a2)
        CHECK_EQ t5, 0x73, 31

#ifndef SPIKE_REF
        li      a3, 8
        vsetvli t1, a3, e32, m2, tu, mu
        CLEAR_TRAP
        csrwi   vstart, 2
        vadd.vv v6, v2, v4              /* committed vector insn resets vstart */
        NO_TRAP 32
        CHECK_CSR_EQ vstart, 0, 32
#endif

        RECOVM  40
        PASS
RVV_EXC_TEST_END

        .data
        .align  4
flag:   .dword 1
da:     .word 1,2,3,4,5,6,7,8
db:     .word 100,200,300,400,500,600,700,800
dsum:   .word 101,202,303,404,505,606,707,808
dv:     .word 1,2,3,4,5,6,7,8
lbuf:   .word 0xe0, 0xe1, 0xe2, 0xe3
        .align  4
obuf:   .fill 16, 4, 0
obuf2:  .fill 4, 4, 0xa5a5a5a5
