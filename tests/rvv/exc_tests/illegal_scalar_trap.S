/* Scalar illegal instruction traps (mcause 2) precisely, handler skips it,
 * and vector ops still work afterwards. */
#include "../common/rvv_test.h"

RVV_TEST_BEGIN
        SET_TRAP_SKIP 1
        .option norvc
illegal_insn:
        .word   0xffffffff
        CHECK_TRAP 2, illegal_insn, 1
        CHECK_TRAP_COUNT 1, 2
        /* mtval is deliberately not checked: scalar illegal-instruction mtval is outside the spec (SPE-1). Vector illegal-instruction tests must CHECK trap_mtval == 0. */

        li      t0, 4
        vsetvli t1, t0, e32, m1
        CHECK_EQ t1, 4, 4
        vmv.v.i v2, 12
        vmv.x.s t3, v2
        CHECK_EQ t3, 12, 5
        CHECK_TRAP_COUNT 1, 6
        PASS
RVV_TEST_END
