/* Extra helpers for the exception tests (exc_tests/*.S).  Header only: must
 * stay .h because exc_tests/*.S are globbed as tests.
 * Defines RVV_EXC_TEST_END (replaces RVV_TEST_END): same trap handler as
 * rvv_test.h plus a "fix" hook:
 *   trap_fix_target != 0  =>  handler does  a0 += trap_fix_target - mtval,
 *   clears trap_fix_target (one shot) and mret's WITHOUT advancing mepc, so the
 *   faulting instruction re-executes (with vstart=k) using the corrected base
 *   register a0 (element k now lands on trap_fix_target).
 * Otherwise trap_skip applies as in rvv_test.h.
 * Define SPIKE_REF (-DSPIKE_REF) to skip checks spike cannot satisfy
 * (mtval==0 on vector illegal insns).
 */
#include "../common/rvv_test.h"

/* Reset the trap record to poison values (so stale values never pass). */
        .macro CLEAR_TRAP
        la      t5, trap_mcause
        li      t6, -1
        sd      t6, 0(t5)
        sd      zero, 8(t5)
        li      t6, 0x5555
        sd      t6, 16(t5)              /* mtval poison: nonzero */
        li      t6, 0x77
        sd      t6, 24(t5)              /* vstart poison */
        sd      zero, 32(t5)            /* count */
        .endm

        .macro CHECK_MTVAL imm, testnum
        la      t5, trap_mtval
        ld      t5, 0(t5)
        CHECK_EQ t5, \imm, \testnum
        .endm

        .macro CHECK_MTVAL_R reg, testnum
        la      t5, trap_mtval
        ld      t5, 0(t5)
        CHECK_EQ_R t5, \reg, \testnum
        .endm

        .macro CHECK_TRAP_VSTART imm, testnum
        la      t5, trap_vstart
        ld      t5, 0(t5)
        CHECK_EQ t5, \imm, \testnum
        .endm

#ifdef SPIKE_REF
        .macro CHECK_MTVAL0 testnum
        .endm
#else
        .macro CHECK_MTVAL0 testnum
        CHECK_MTVAL 0, \testnum
        .endm
#endif

/* Full check after an expected vector illegal-instruction trap (cause 2,
 * mepc==lbl, mtval==0, exactly one trap, vstart unchanged == vs), then
 * vstart is cleared. */
        .macro ILL_CHECK lbl, tn, vs=0
        CHECK_TRAP 2, \lbl, \tn
        CHECK_MTVAL0 \tn
        CHECK_TRAP_COUNT 1, \tn
        CHECK_TRAP_VSTART \vs, \tn
        CHECK_CSR_EQ vstart, \vs, \tn
        csrwi   vstart, 0
        .endm

/* As ILL_CHECK but without the mtval check (scalar-decoded encodings). */
        .macro ILL_CHECK_NOTVAL lbl, tn
        CHECK_TRAP 2, \lbl, \tn
        CHECK_TRAP_COUNT 1, \tn
        csrwi   vstart, 0
        .endm

/* Expect no trap at all since the last CLEAR_TRAP. */
        .macro NO_TRAP tn
        CHECK_TRAP_COUNT 0, \tn
        .endm

/* Arm the fix hook: element k's faulting address will be redirected to reg. */
        .macro SET_FIX reg
        la      t5, trap_fix_target
        sd      \reg, 0(t5)
        .endm

/* ---- shared by exc_mem_fault.S / exc_ff_spec.S ---- */
        .equ    TOP, 0x90000000
        .equ    LOW, 0x7ff00000
        .equ    SENTV, 0xdeadbeef
        .equ    SMEM, 0xa5a5a5a5

        .macro VSET4
        li      t0, 4
        vsetvli t0, t0, e32, m1, tu, mu
        .endm

        .macro VSAVE vreg
        csrwi   vstart, 0
        la      a5, obuf
        vse32.v \vreg, (a5)
        .endm

        .macro CW idx, imm, tn
        lwu     t5, \idx*4(a5)
        CHECK_EQ t5, \imm, \tn
        .endm

        .macro CW2 idx, imm1, imm2, tn
        lwu     t5, \idx*4(a5)
        li      t6, \imm1
        beq     t5, t6, 5f
        li      t6, \imm2
        beq     t5, t6, 5f
        FAIL    \tn
5:
        .endm

        /* memory word at absolute address == imm1 or imm2 */
        .macro MWE addr, imm1, imm2, tn
        li      t5, \addr
        lwu     t5, 0(t5)
        li      t6, \imm1
        beq     t5, t6, 5f
        li      t6, \imm2
        beq     t5, t6, 5f
        FAIL    \tn
5:
        .endm

        .macro MWQ addr, imm, tn
        li      t5, \addr
        lwu     t5, 0(t5)
        CHECK_EQ t5, \imm, \tn
        .endm

        .macro INIT_TOP_DATA            /* TOP-16+4j = 0xB0+j */
        li      a6, TOP-16
        li      t0, 0xb0
        sw      t0, 0(a6)
        li      t0, 0xb1
        sw      t0, 4(a6)
        li      t0, 0xb2
        sw      t0, 8(a6)
        li      t0, 0xb3
        sw      t0, 12(a6)
        .endm

        .macro INIT_TOP_SENT
        li      a6, TOP-16
        li      t0, SMEM
        sw      t0, 0(a6)
        sw      t0, 4(a6)
        sw      t0, 8(a6)
        sw      t0, 12(a6)
        .endm

        .macro SENT_V8
        li      t0, SENTV
        vmv.v.x v8, t0
        .endm

        .macro TRAPCHK cause, lbl, mtv, vs, tn
        CHECK_TRAP \cause, \lbl, \tn
        CHECK_MTVAL \mtv, \tn
        CHECK_TRAP_VSTART \vs, \tn
        CHECK_TRAP_COUNT 1, \tn
        .endm

        .macro RECOVM tn
        csrwi   vstart, 0
        VSET4
        la      a1, lbuf
        vle32.v v4, (a1)
        la      a2, obuf
        sd      zero, 0(a2)
        sd      zero, 8(a2)
        vse32.v v4, (a2)
        CHECK_BUF_EQ_D a2, a1, 2, \tn
        .endm


        /* word at (reg+off) == imm1 or imm2 */
        .macro MWE_R reg, off, imm1, imm2, tn
        lwu     t5, \off(\reg)
        li      t6, \imm1
        beq     t5, t6, 5f
        li      t6, \imm2
        beq     t5, t6, 5f
        FAIL    \tn
5:
        .endm

/* Handler + data. Place after test code (and after PASS). */
        .macro RVV_EXC_TEST_END
        .section .text
        .align  2
rvv_trap_handler:
        csrrw   t0, mscratch, t0        /* t0 = scratch ptr, mscratch = old t0 */
        sd      t1, 0(t0)
        sd      t2, 8(t0)
        csrr    t1, mcause
        la      t2, trap_mcause
        sd      t1, 0(t2)
        csrr    t1, mepc
        la      t2, trap_mepc
        sd      t1, 0(t2)
        csrr    t1, mtval
        la      t2, trap_mtval
        sd      t1, 0(t2)
        csrr    t1, vstart
        la      t2, trap_vstart
        sd      t1, 0(t2)
        la      t2, trap_count
        ld      t1, 0(t2)
        addi    t1, t1, 1
        sd      t1, 0(t2)
        la      t2, trap_fix_target
        ld      t2, 0(t2)
        beqz    t2, 1f
        csrr    t1, mtval               /* fix: a0 += target - faulting addr */
        sub     t2, t2, t1
        add     a0, a0, t2
        la      t2, trap_fix_target
        sd      zero, 0(t2)
        j       2f                      /* mepc unchanged: re-execute */
1:      la      t2, trap_skip
        ld      t2, 0(t2)
        beqz    t2, rvv_unexpected_trap
        csrr    t1, mepc
        addi    t1, t1, 4
        csrw    mepc, t1
2:      ld      t1, 0(t0)
        ld      t2, 8(t0)
        csrrw   t0, mscratch, t0        /* restore t0, mscratch = ptr */
        mret
rvv_unexpected_trap:
        FAIL    0x7ff

write_tohost:
        sw      gp, tohost, t5
_exit:
        j       write_tohost

        .section .data
        .align  6
        .global tohost
tohost:   .dword 0
        .align  6
        .global fromhost
fromhost: .dword 0
        .align  4
trap_scratch: .dword 0, 0
trap_mcause:  .dword 0
trap_mepc:    .dword 0
trap_mtval:   .dword 0
trap_vstart:  .dword 0
trap_count:   .dword 0
trap_skip:    .dword 0
trap_fix_target: .dword 0
        .align  4
vec_store_buf: .fill 16, 4, 0
        .endm
