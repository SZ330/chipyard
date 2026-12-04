/* #25: e8 mask-producing ops must write all mask bits regardless of the vsew
 * of the immediately following vector instruction (vsetvli e16/e32/e64 + op).
 * Destination is pre-filled with the complement of the expected result so a
 * dropped write-enable bit is visible. Failure testnum = 1..12.
 */
#include "../common/rvv_test.h"

/* e8/m8 vl=256 mask-logical op, then vsetvli to \sew + vadd.vv */
        .macro M8_CASE op, srcA, srcB, pre, exp, sew, n
        la      a0, \srcA
        li      a3, 32
        vsetvli t0, a3, e8,m1,ta,ma
        vle8.v  v16, (a0)
        la      a0, \srcB
        vle8.v  v17, (a0)
        la      a0, \pre
        vle8.v  v18, (a0)
        la      a1, obuf
        la      a2, \exp
        li      a3, 256
        li      a4, 4
        vsetvli t0, a3, e8,m8,ta,ma
        \op
        vsetvli t0, a4, \sew,m1,ta,ma
        vadd.vv v24, v25, v26
        li      a3, 32
        vsetvli t0, a3, e8,m1,ta,ma
        vse8.v  v18, (a1)
        CHECK_BUF_EQ_D a1, a2, 4, \n
        .endm

/* e8/m1 vl=32 compare, then vsetvli to \sew + vadd.vv; check low 32 bits */
        .macro M1_CASE op, srcA, srcB, pre, exp, sew, n
        la      a0, \srcA
        li      a3, 32
        vsetvli t0, a3, e8,m1,ta,ma
        vle8.v  v8, (a0)
        la      a0, \srcB
        vle8.v  v9, (a0)
        la      a0, \pre
        vle8.v  v18, (a0)
        la      a1, obuf
        li      a4, 4
        \op
        vsetvli t0, a4, \sew,m1,ta,ma
        vadd.vv v24, v25, v26
        li      a3, 32
        vsetvli t0, a3, e8,m1,ta,ma
        vse8.v  v18, (a1)
        lwu     t5, 0(a1)
        CHECK_EQ t5, \exp, \n
        .endm

RVV_TEST_BEGIN
        M8_CASE "vmxor.mm v18, v16, v17", ones, zeros, zeros, ones, e16, 1
        M8_CASE "vmxor.mm v18, v16, v17", ones, zeros, zeros, ones, e32, 2
        M8_CASE "vmxor.mm v18, v16, v17", ones, zeros, zeros, ones, e64, 3
        M8_CASE "vmand.mm v18, v16, v17", pa5, ones, p5a, pa5, e16, 4
        M8_CASE "vmand.mm v18, v16, v17", pa5, ones, p5a, pa5, e32, 5
        M8_CASE "vmand.mm v18, v16, v17", pa5, ones, p5a, pa5, e64, 6
        /* vmseq.vi: v8==0 everywhere -> 0xFFFFFFFF; prefill zeros */
        M1_CASE "vmseq.vi v18, v8, 0", zeros, zeros, zeros, 0xFFFFFFFF, e16, 7
        M1_CASE "vmseq.vi v18, v8, 0", zeros, zeros, zeros, 0xFFFFFFFF, e32, 8
        M1_CASE "vmseq.vi v18, v8, 0", zeros, zeros, zeros, 0xFFFFFFFF, e64, 9
        /* vmslt.vv: idx(0..31) < 16 -> 0x0000FFFF; prefill all ones */
        M1_CASE "vmslt.vv v18, v8, v9", idx, splat16, ones, 0x0000FFFF, e16, 10
        M1_CASE "vmslt.vv v18, v8, v9", idx, splat16, ones, 0x0000FFFF, e32, 11
        M1_CASE "vmslt.vv v18, v8, v9", idx, splat16, ones, 0x0000FFFF, e64, 12
PASS
RVV_TEST_END

        .data
        .align 4
zeros:   .fill 32, 1, 0x00
ones:    .fill 32, 1, 0xFF
pa5:     .fill 32, 1, 0xA5
p5a:     .fill 32, 1, 0x5A
splat16: .fill 32, 1, 16
idx:
        .set i_, 0
        .rept 32
        .byte i_
        .set i_, i_+1
        .endr
        .align 4
obuf:    .fill 32, 1, 0
