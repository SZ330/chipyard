/* Killed multi-cycle vdiv must not stall the VPU (specs/CSR_DECODE_SPEC.md sec 3 req 3 / sec 6).
 * Previously killed e64 m8 vdiv.vv still ran to completion in the blocking VPU divider (~2400 cycles each),
 * so >=3 of them starved the ROB and tripped the "Pipeline has hung" watchdog.
 * Part 1: 26 vdivs younger than a faulting load (trap handler skips it), repeated 4 times.
 * Part 2: 8 wrong-path vdivs behind a mispredicted div-chain branch, repeated 4 times. */
#include "../common/rvv_test.h"
RVV_TEST_BEGIN
        SET_TRAP_SKIP 1
        li      a0, 16
        vsetvli t0, a0, e64, m8, tu, mu
        vid.v   v8
        vid.v   v16
        vand.vi v16, v16, 3
        vadd.vi v16, v16, 3
        li      s1, 4
1:
        li      t0, 0x90000000
        li      t1, 1
        .rept   10
        div     t0, t0, t1
        .endr
        ld      t2, 0(t0)
        .rept   26
        vdiv.vv v24, v8, v16
        .endr
        addi    s1, s1, -1
        bnez    s1, 1b
        li      s1, 4
3:
        li      t0, 1
        li      t1, 1
        .rept   10
        div     t0, t0, t1
        .endr
        bnez    t0, 2f
        .rept   8
        vdiv.vv v24, v8, v16
        .endr
2:
        addi    s1, s1, -1
        bnez    s1, 3b
        vmv.v.i v8, 1
        PASS
RVV_TEST_END
