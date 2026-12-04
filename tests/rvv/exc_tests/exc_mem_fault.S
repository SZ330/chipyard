/* Vector load/store access faults at element k=0 and k>0, masked-off faulting
 * elements, and handler fix-up + mret (re-execute with vstart=k).
 *
 * Fault mechanism (no PMP): SmallBobcatConfig maps RAM at 0x80000000..0x8fffffff
 * (256MB, dts memory@80000000 reg <0x80000000 0x10000000>) and no device above
 * 0x90000000 or in [0x10010000,0x80000000) near 0x7ff00000, so accesses there
 * raise load/store ACCESS FAULT (mcause 5/7) even in M-mode.
 *   TOP = 0x90000000 : first unmapped byte above RAM (unit-stride/strided ops
 *         start in RAM and run off the end at element k)
 *   LOW = 0x7ff00000 : unmapped; indexed ops use LOW as base with per-element
 *         offsets so valid and invalid elements can interleave.
 * Spike reference: spike -m0x80000000:0x10000000 gives the same map.
 * Fix-up hook (exc_common.h): trap_fix_target; handler does a0 += target-mtval
 * and mret's without advancing mepc.  Faulting insns therefore all use a0 as base.
 *
 * Elements < k are only required to be "either old or new" after a non-fixed
 * trap (spec 3.2 'may have completed'); after fix + resume the final contents
 * must be exact.  Elements >= k must be unmodified.
 * Testnum map:
 *  1-3   unit load k=2 (trap fields; elems<k; elems>=k sentinel)
 *  4-5   unit load k=0 (a0=TOP)               7-9  k=1 lowest of many faults
 *  10-11 masked-off faulting elem: no trap    12-13 mask 1000: k=3 mtval TOP+4
 *  14-16 unit store k=2                       17   unit store k=0
 *  18-20 indexed store k=2, element 3 valid elsewhere must stay untouched
 *  21-24 FIX unit load k=2   25-26 FIX unit load k=0   27-29 FIX unit store k=2
 *  30-32 FIX indexed store k=2   33-35 FIX strided load k=2
 *  36    strided store k=2   37 masked-off store no trap   38 final recovery
 */
#include "exc_common.h"

RVV_TEST_BEGIN
        SET_TRAP_SKIP 1
        li      a3, 8
        VSET4
        vid.v   v9
        li      t0, 0x70
        vadd.vx v9, v9, t0              /* v9 = {0x70..0x73}: store data */

        /* ---- 1-3: unit-stride load, k=2 ---- */
        INIT_TOP_DATA
        SENT_V8
        li      a0, TOP-8
        CLEAR_TRAP
mA:     vle32.v v8, (a0)
        TRAPCHK 5, mA, TOP, 2, 1
        VSAVE   v8
        CW2     0, 0xb2, SENTV, 2
        CW2     1, 0xb3, SENTV, 2
        CW      2, SENTV, 3
        CW      3, SENTV, 3

        /* ---- 4-5: k=0 ---- */
        SENT_V8
        li      a0, TOP
        CLEAR_TRAP
mB1:    vle32.v v8, (a0)
        TRAPCHK 5, mB1, TOP, 0, 4
        VSAVE   v8
        CW      0, SENTV, 5
        CW      1, SENTV, 5
        CW      2, SENTV, 5
        CW      3, SENTV, 5

        /* ---- 7-9: several elements fault; lowest (k=1) reported ---- */
        SENT_V8
        li      a0, TOP-4
        CLEAR_TRAP
mB2:    vle32.v v8, (a0)
        TRAPCHK 5, mB2, TOP, 1, 7
        VSAVE   v8
        CW2     0, 0xb3, SENTV, 8
        CW      1, SENTV, 9
        CW      2, SENTV, 9
        CW      3, SENTV, 9

        /* ---- 10-11: masked-off faulting element does not trap ---- */
        SENT_V8
        li      t0, 7
        vmv.s.x v0, t0                  /* mask 0111: element 3 (faulting) off */
        li      a0, TOP-12
        CLEAR_TRAP
        vle32.v v8, (a0), v0.t
        NO_TRAP 10
        VSAVE   v8
        CW      0, 0xb1, 11
        CW      1, 0xb2, 11
        CW      2, 0xb3, 11
        CW      3, SENTV, 11
        CHECK_CSR_EQ vstart, 0, 11

        /* ---- 12-13: elements 0..2 inactive, element 3 active+faulting ---- */
        SENT_V8
        li      t0, 8
        vmv.s.x v0, t0
        li      a0, TOP-8
        CLEAR_TRAP
mD:     vle32.v v8, (a0), v0.t
        TRAPCHK 5, mD, TOP+4, 3, 12
        VSAVE   v8
        CW      0, SENTV, 13
        CW      1, SENTV, 13
        CW      2, SENTV, 13
        CW      3, SENTV, 13
        VSET4

        /* ---- 14-16: unit-stride store k=2 ---- */
        INIT_TOP_SENT
        li      a0, TOP-8
        CLEAR_TRAP
mE:     vse32.v v9, (a0)
        TRAPCHK 7, mE, TOP, 2, 14
        csrwi   vstart, 0
        MWE     TOP-8, 0x70, SMEM, 15
        MWE     TOP-4, 0x71, SMEM, 15
        MWE     TOP-16, SMEM, SMEM, 16
        MWE     TOP-12, SMEM, SMEM, 16

        /* ---- 17: store k=0 ---- */
        li      a0, TOP
        CLEAR_TRAP
mE2:    vse32.v v9, (a0)
        TRAPCHK 7, mE2, TOP, 0, 17
        csrwi   vstart, 0

        /* ---- 18-20: indexed store, k=2 faults, element 3 targets valid RAM ---- */
        la      t0, sbufG
        li      t1, LOW
        sub     t0, t0, t1
        la      t2, idxbuf
        sw      t0, 0(t2)
        addi    t0, t0, 4
        sw      t0, 4(t2)
        li      t0, 0x100
        sw      t0, 8(t2)
        la      t0, sbufG
        li      t1, LOW
        sub     t0, t0, t1
        addi    t0, t0, 12
        sw      t0, 12(t2)
        vle32.v v16, (t2)
        li      a0, LOW
        CLEAR_TRAP
mG:     vsoxei32.v v9, (a0), v16
        TRAPCHK 7, mG, LOW+0x100, 2, 18
        csrwi   vstart, 0
        la      t0, sbufG
        lwu     t5, 8(t0)
        CHECK_EQ t5, SMEM, 19
        lwu     t5, 12(t0)
        CHECK_EQ t5, SMEM, 19
        MWE_R   t0, 0, 0x70, SMEM, 20
        MWE_R   t0, 4, 0x71, SMEM, 20
        VSET4

        /* ---- 21-24: FIX unit-stride load, k=2 ---- */
        INIT_TOP_DATA
        SENT_V8
        la      t0, lbuf
        CLEAR_TRAP
        SET_FIX t0
        li      a0, TOP-8
mH1:    vle32.v v8, (a0)
        TRAPCHK 5, mH1, TOP, 2, 21
        VSAVE   v8
        CW      0, 0xb2, 22
        CW      1, 0xb3, 22
        CW      2, 0xe0, 22
        CW      3, 0xe1, 22
        CHECK_CSR_EQ vstart, 0, 23
        CHECK_CSR_EQ vl, 4, 23
        RECOVM  24

        /* ---- 25-26: FIX load k=0 ---- */
        SENT_V8
        la      t0, lbuf
        CLEAR_TRAP
        SET_FIX t0
        li      a0, TOP
mH3:    vle32.v v8, (a0)
        TRAPCHK 5, mH3, TOP, 0, 25
        VSAVE   v8
        CW      0, 0xe0, 26
        CW      1, 0xe1, 26
        CW      2, 0xe2, 26
        CW      3, 0xe3, 26
        CHECK_CSR_EQ vstart, 0, 26

        /* ---- 27-29: FIX unit-stride store k=2 ---- */
        INIT_TOP_SENT
        la      t0, sbufH2
        CLEAR_TRAP
        SET_FIX t0
        li      a0, TOP-8
mH2:    vse32.v v9, (a0)
        TRAPCHK 7, mH2, TOP, 2, 27
        MWQ     TOP-8, 0x70, 28
        MWQ     TOP-4, 0x71, 28
        MWQ     TOP-16, SMEM, 28
        MWQ     TOP-12, SMEM, 28
        la      t0, sbufH2
        lwu     t5, 0(t0)
        CHECK_EQ t5, 0x72, 28
        lwu     t5, 4(t0)
        CHECK_EQ t5, 0x73, 28
        lwu     t5, 8(t0)
        CHECK_EQ t5, SMEM, 28
        CHECK_CSR_EQ vstart, 0, 29

        /* ---- 30-32: FIX indexed store k=2 (idx = [valid, valid, 0x100, 0x104]) ---- */
        la      t0, sbufH4
        li      t1, LOW
        sub     t0, t0, t1
        la      t2, idxbuf
        sw      t0, 0(t2)
        addi    t0, t0, 4
        sw      t0, 4(t2)
        li      t0, 0x100
        sw      t0, 8(t2)
        li      t0, 0x104
        sw      t0, 12(t2)
        vle32.v v16, (t2)
        la      t0, sbufH4
        addi    t0, t0, 8
        CLEAR_TRAP
        SET_FIX t0
        li      a0, LOW
mH4:    vsoxei32.v v9, (a0), v16
        TRAPCHK 7, mH4, LOW+0x100, 2, 30
        la      t0, sbufH4
        lwu     t5, 0(t0)
        CHECK_EQ t5, 0x70, 31
        lwu     t5, 4(t0)
        CHECK_EQ t5, 0x71, 31
        lwu     t5, 8(t0)
        CHECK_EQ t5, 0x72, 31
        lwu     t5, 12(t0)
        CHECK_EQ t5, 0x73, 31
        CHECK_CSR_EQ vstart, 0, 32

        /* ---- 33-35: FIX strided load k=2 (stride 8) ---- */
        INIT_TOP_DATA
        SENT_V8
        la      t0, lbuf
        CLEAR_TRAP
        SET_FIX t0
        li      a0, TOP-16
mH5:    vlse32.v v8, (a0), a3
        TRAPCHK 5, mH5, TOP, 2, 33
        VSAVE   v8
        CW      0, 0xb0, 34
        CW      1, 0xb2, 34
        CW      2, 0xe0, 34
        CW      3, 0xe2, 34
        CHECK_CSR_EQ vstart, 0, 35

        /* ---- 36: strided store k=2 ---- */
        INIT_TOP_SENT
        li      a0, TOP-16
        CLEAR_TRAP
mS:     vsse32.v v9, (a0), a3
        TRAPCHK 7, mS, TOP, 2, 36
        csrwi   vstart, 0
        MWE     TOP-16, 0x70, SMEM, 36
        MWE     TOP-8, 0x71, SMEM, 36
        MWE     TOP-12, SMEM, SMEM, 36
        MWE     TOP-4, SMEM, SMEM, 36

        /* ---- 37: store with faulting elems masked off: no trap ---- */
        INIT_TOP_SENT
        li      t0, 3
        vmv.s.x v0, t0
        li      a0, TOP-8
        CLEAR_TRAP
        vse32.v v9, (a0), v0.t
        NO_TRAP 37
        MWQ     TOP-8, 0x70, 37
        MWQ     TOP-4, 0x71, 37
        CHECK_CSR_EQ vstart, 0, 37

        RECOVM 38
        PASS
RVV_EXC_TEST_END

        .data
        .align  4
lbuf:   .word 0xe0, 0xe1, 0xe2, 0xe3
sbufG:  .fill 4, 4, 0xa5a5a5a5
sbufH2: .fill 4, 4, 0xa5a5a5a5
sbufH4: .fill 4, 4, 0xa5a5a5a5
idxbuf: .fill 4, 4, 0
obuf:   .fill 16, 4, 0
