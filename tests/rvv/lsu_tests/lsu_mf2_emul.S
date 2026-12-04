/* #32: fractional LMUL (mf2) with EEW >= 4*SEW must give EMUL = EEW/SEW * LMUL
 * (>= 2) and span the whole register group.  VLEN = 256.
 *
 * Every case: destination group v8..v15 is first filled with SENT (e64,m8), the
 * instruction under test runs with exact vl (checked via vsetvli result), then
 * the group is dumped (e64,m8 vse64 -- independent of the decode under test)
 * and compared dword-by-dword with the expected image: loaded dwords == source,
 * everything else still SENT (so both under- and over-running EMUL are caught).
 * Stores: group preloaded from src (e64,m8), out buffer SENT-filled, the store
 * under test is executed, out buffer compared with expected image.
 *
 * Testnum = 10*case + step.
 */
#include "../common/rvv_test.h"

        .equ    SENT64, 0x5a5a5a5a5a5a5a5a

        /* a4 <- src base for cases; fill 32 dwords at \reg with SENT */
        .macro FILL32 reg
        mv      t3, \reg
        li      t4, 32
        li      t2, SENT64
1:      sd      t2, 0(t3)
        addi    t3, t3, 8
        addi    t4, t4, -1
        bnez    t4, 1b
        .endm

        /* exp[0..31] = SENT; then \n dwords: exp[i*\ds] = src[i] (store) */
        .macro BUILD_EXP_STORE n, ds
        la      a5, expb
        FILL32  a5
        la      a4, srcb
        li      t4, \n
        mv      t3, a5
2:      ld      t2, 0(a4)
        sd      t2, 0(t3)
        addi    a4, a4, 8
        addi    t3, t3, 8*\ds
        addi    t4, t4, -1
        bnez    t4, 2b
        .endm

        /* exp[i] = src[i*\ds] for i<\n, SENT after (load) */
        .macro BUILD_EXP_LOAD n, ds
        la      a5, expb
        FILL32  a5
        la      a4, srcb
        li      t4, \n
        mv      t3, a5
2:      ld      t2, 0(a4)
        sd      t2, 0(t3)
        addi    a4, a4, 8*\ds
        addi    t3, t3, 8
        addi    t4, t4, -1
        bnez    t4, 2b
        .endm

        /* compare 32 dwords at \act vs expb; fail tn on mismatch */
        .macro CMP32 act, tn
        la      a5, expb
        mv      t3, \act
        li      t4, 32
3:      ld      t2, 0(t3)
        ld      t1, 0(a5)
        beq     t2, t1, 4f
        FAIL    \tn
4:      addi    t3, t3, 8
        addi    a5, a5, 8
        addi    t4, t4, -1
        bnez    t4, 3b
        .endm

        .macro FILL_GROUP
        vsetvli t0, x0, e64, m8, ta, ma
        li      t1, SENT64
        vmv.v.x v8, t1
        .endm

        .macro DUMP_GROUP
        vsetvli t0, x0, e64, m8, ta, ma
        la      a5, gbuf
        vse64.v v8, (a5)
        .endm

        .macro LOAD_GROUP_FROM_SRC
        vsetvli t0, x0, e64, m8, ta, ma
        la      a5, srcb
        vle64.v v8, (a5)
        .endm

        /* load case: vtype in \vt, exact vl \vl, instruction \insn, nd dwords loaded with src stride ds */
        .macro LCASE vt, vl, insn, n, ds, tn
        FILL_GROUP
        li      t1, \vl
        vsetvli t0, t1, \vt, tu, mu
        CHECK_EQ t0, \vl, \tn
        la      a0, srcb
        li      a2, 16
        \insn
        DUMP_GROUP
        BUILD_EXP_LOAD \n, \ds
        la      a0, gbuf
        CMP32   a0, \tn+1
        .endm

        .macro SCASE vt, vl, insn, n, ds, tn
        LOAD_GROUP_FROM_SRC
        la      a0, outb
        FILL32  a0
        li      t1, \vl
        vsetvli t0, t1, \vt, tu, mu
        CHECK_EQ t0, \vl, \tn
        la      a0, outb
        li      a2, 16
        \insn
        BUILD_EXP_STORE \n, \ds
        la      a0, outb
        CMP32   a0, \tn+1
        .endm

RVV_TEST_BEGIN
        la      a0, srcb                 /* src dword i = 0x100*(i+1)+... distinct */
        li      t0, 0x1111000011110001
        li      t1, 0x0101010101010101
        li      t2, 32
5:      sd      t0, 0(a0)
        add     t0, t0, t1
        addi    a0, a0, 8
        addi    t2, t2, -1
        bnez    t2, 5b

        /* 1: vle64/vse64 e16/mf2 (EMUL=2, vl=8) -> 8 dwords, 2 regs */
        LCASE   "e16, mf2", 8, "vle64.v v8, (a0)", 8, 1, 10
        SCASE   "e16, mf2", 8, "vse64.v v8, (a0)", 8, 1, 12
        /* 2: vle32/vse32 e8/mf2 (EMUL=2, vl=16) -> 64B = 8 dwords */
        LCASE   "e8, mf2", 16, "vle32.v v8, (a0)", 8, 1, 20
        SCASE   "e8, mf2", 16, "vse32.v v8, (a0)", 8, 1, 22
        /* 3: vle64/vse64 e8/mf2 (EMUL=4, vl=16) -> 16 dwords, 4 regs */
        LCASE   "e8, mf2", 16, "vle64.v v8, (a0)", 16, 1, 30
        SCASE   "e8, mf2", 16, "vse64.v v8, (a0)", 16, 1, 32
        /* 4: vlse64/vsse64 e16/mf2 (EMUL=2, vl=8), stride 16 */
        LCASE   "e16, mf2", 8, "vlse64.v v8, (a0), a2", 8, 2, 40
        SCASE   "e16, mf2", 8, "vsse64.v v8, (a0), a2", 8, 2, 42
        /* 5: controls e8/mf4 (EMUL=2, vl=8) and e8/mf8 (EMUL=1, vl=4) */
        LCASE   "e8, mf4", 8, "vle64.v v8, (a0)", 8, 1, 50
        SCASE   "e8, mf4", 8, "vse64.v v8, (a0)", 8, 1, 52
        LCASE   "e8, mf8", 4, "vle64.v v8, (a0)", 4, 1, 60
        SCASE   "e8, mf8", 4, "vse64.v v8, (a0)", 4, 1, 62
        /* 6: e32/mf2 EEW=32 (EMUL=1)... and e16/mf2 vle32 (EMUL=1) sanity */
        LCASE   "e16, mf2", 8, "vle32.v v8, (a0)", 4, 1, 70
        PASS

RVV_TEST_END

        .data
        .align  6
srcb:   .fill   32, 8, 0
gbuf:   .fill   32, 8, 0
outb:   .fill   32, 8, 0
expb:   .fill   32, 8, 0
