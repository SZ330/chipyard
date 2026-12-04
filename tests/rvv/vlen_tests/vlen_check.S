/* VLEN-agnostic RVV full-width verification test (VLEN = 256 / 512 / 1024 / 2048).
 * Dynamically reads vlenb and tests:
 *   1. vlenb CSR + vsetvli VLMAX across e8/e16/e32/e64 (m1) and e8 (m2)
 *   2. Full-width e8 m2 vle8.v -> vadd.vi -> vse8.v across all 2*vlenb bytes
 *   3. Full-width e32 m1 mask-producing vmseq.vi + vcpop.m + masked vle32/vadd/vse32
 *   4. Full-width e64 m1 vdivu.vv across all VLEN/64 lanes
 *   5. Full-width e16 m1 FP16 vfmacc.vv (1.5 * 2.0 + 1.0 = 4.0) across all VLEN/16 lanes
 */
#include "../common/rvv_test.h"

        RVV_TEST_BEGIN

        /* 1. Read vlenb and check power-of-two >= 16 */
        csrr    s0, vlenb               /* s0 = VLEN / 8 (16, 32, 64, 128, or 256) */
        li      t0, 16
        bltu    s0, t0, fail_1
        addi    t0, s0, -1
        and     t0, s0, t0
        bnez    t0, fail_1

#ifdef EXPECTED_VLENB
        CHECK_EQ s0, EXPECTED_VLENB, 2
#endif

        /* Check vsetvli VLMAX at e8/e16/e32/e64 m1 and e8 m2 */
        vsetvli t1, x0, e8, m1, ta, ma
        CHECK_EQ_R t1, s0, 3

        srli    t2, s0, 1
        vsetvli t1, x0, e16, m1, ta, ma
        CHECK_EQ_R t1, t2, 4

        srli    t2, s0, 2
        vsetvli t1, x0, e32, m1, ta, ma
        CHECK_EQ_R t1, t2, 5

        srli    t2, s0, 3
        vsetvli t1, x0, e64, m1, ta, ma
        CHECK_EQ_R t1, t2, 6

        slli    t2, s0, 1
        vsetvli t1, x0, e8, m2, ta, ma
        CHECK_EQ_R t1, t2, 7

        /* 2. Full-width e8 m2 load -> vadd.vi (+3) -> store across 2*vlenb bytes */
        slli    s1, s0, 1               /* s1 = 2 * vlenb */
        la      t0, buf_a
        li      t1, 0
1:
        addi    t2, t1, 5
        andi    t2, t2, 0xff
        add     t3, t0, t1
        sb      t2, 0(t3)
        addi    t1, t1, 1
        bltu    t1, s1, 1b

        vsetvli t1, s1, e8, m2, ta, ma
        CHECK_EQ_R t1, s1, 8
        la      t0, buf_a
        vle8.v  v2, (t0)
        vadd.vi v4, v2, 3
        la      t0, buf_b
        vse8.v  v4, (t0)

        li      t1, 0
2:
        add     t3, t0, t1
        lbu     t4, 0(t3)
        addi    t2, t1, 8
        andi    t2, t2, 0xff
        CHECK_EQ_R t4, t2, 9
        addi    t1, t1, 1
        bltu    t1, s1, 2b

        /* 3. Full-width e32 m1 mask creation (vmseq) + vcpop.m + masked vadd.vi */
        srli    s2, s0, 2               /* s2 = VLEN/32 words */
        la      t0, buf_a
        li      t1, 0
3:
        andi    t2, t1, 1               /* alternating 0, 1, 0, 1 ... */
        slli    t3, t1, 2
        add     t3, t0, t3
        sw      t2, 0(t3)
        addi    t1, t1, 1
        bltu    t1, s2, 3b

        vsetvli t1, s2, e32, m1, ta, ma
        la      t0, buf_a
        vle32.v v2, (t0)
        vmseq.vi v0, v2, 1              /* mask = odd indices (count = s2/2) */
        vcpop.m t3, v0
        srli    t4, s2, 1
        CHECK_EQ_R t3, t4, 10

        /* Masked add: odd elements become 1+7=8, even stay 0 */
        vmv.v.v v6, v2
        vadd.vi v6, v2, 7, v0.t
        la      t0, buf_b
        vse32.v v6, (t0)

        li      t1, 0
4:
        slli    t3, t1, 2
        add     t3, t0, t3
        lwu     t4, 0(t3)
        andi    t2, t1, 1
        beqz    t2, 40f
        li      t2, 8
40:
        CHECK_EQ_R t4, t2, 11
        addi    t1, t1, 1
        bltu    t1, s2, 4b

        /* 4. Full-width e64 m1 vdivu.vv across all VLEN/64 lanes */
        srli    s3, s0, 3               /* s3 = VLEN/64 lanes */
        la      t0, buf_a
        la      t1, buf_b
        li      t2, 0
5:
        addi    t3, t2, 2               /* divisor = i + 2 */
        addi    t4, t2, 10              /* quotient = i + 10 */
        mul     a0, t3, t4              /* dividend = (i+2)*(i+10) */
        slli    a1, t2, 3
        add     a2, t0, a1
        sd      a0, 0(a2)
        add     a2, t1, a1
        sd      t3, 0(a2)
        addi    t2, t2, 1
        bltu    t2, s3, 5b

        vsetvli t2, s3, e64, m1, ta, ma
        la      t0, buf_a
        la      t1, buf_b
        vle64.v v2, (t0)
        vle64.v v4, (t1)
        vdivu.vv v6, v2, v4
        la      t0, buf_c
        vse64.v v6, (t0)

        li      t2, 0
6:
        slli    a1, t2, 3
        add     a2, t0, a1
        ld      a0, 0(a2)
        addi    t4, t2, 10
        CHECK_EQ_R a0, t4, 12
        addi    t2, t2, 1
        bltu    t2, s3, 6b

        /* 5. Full-width e16 m1 FP16 vfmacc.vv: 1.5 * 2.0 + 1.0 = 4.0 (0x4400) */
        srli    s4, s0, 1               /* s4 = VLEN/16 FP16 elements */
        vsetvli t2, s4, e16, m1, ta, ma
        li      t0, 0x3e00              /* 1.5 in FP16 */
        vmv.v.x v2, t0
        li      t0, 0x4000              /* 2.0 in FP16 */
        vmv.v.x v4, t0
        li      t0, 0x3c00              /* 1.0 in FP16 */
        vmv.v.x v6, t0
        vfmacc.vv v6, v2, v4            /* v6 = v2*v4 + v6 = 4.0 (0x4400) */
        la      t0, buf_c
        vse16.v v6, (t0)

        li      t2, 0
7:
        slli    a1, t2, 1
        add     a2, t0, a1
        lhu     a0, 0(a2)
        CHECK_EQ a0, 0x4400, 13
        addi    t2, t2, 1
        bltu    t2, s4, 7b

        PASS

fail_1:
        FAIL    1

        RVV_TEST_END

        .section .data
        .align 6
buf_a:
        .zero 1024
        .align 6
buf_b:
        .zero 1024
        .align 6
buf_c:
        .zero 1024
