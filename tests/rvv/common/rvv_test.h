/* Shared helpers for standalone RVV directed tests (.S, run via cpp).
 * Include with a path relative to the including file, e.g.
 *   #include "../common/rvv_test.h"
 * Uses gas .macro (not cpp macros). Only .text/.data are used so the
 * bobcat_linker.ld script has no orphan sections.
 *
 * Reserved registers: gp (result), t5/t6 (CHECK_* scratch). The trap handler
 * preserves ALL registers (mscratch swap + save area).
 * Convention (riscv-tests): tohost==1 is PASS; FAIL writes (testnum<<1)|1,
 * testnum>=1 (so tohost != 1 for any failure). Unexpected trap => testnum 0x7ff.
 *
 * Usage:
 *   #include "../common/rvv_test.h"
 *   RVV_TEST_BEGIN            # _start, mstatus, mtvec, mscratch (test code follows)
 *     ... CHECK_* ...
 *   PASS
 *   RVV_TEST_END              # emits trap handler + .data (tohost, trap_* vars)
 *   .data  (test data after RVV_TEST_END, with .align 4 for vle)
 */
        .macro RVV_TEST_BEGIN
        .section .text
        .globl _start
        .option norvc
_start:
        li      t0, 0x80007e00          /* VS/FS/XS on */
        csrw    mstatus, t0
        la      t0, rvv_trap_handler    /* direct mode: low 2 bits = 0 */
        csrw    mtvec, t0
        la      t0, trap_scratch
        csrw    mscratch, t0
        csrwi   vxsat, 0
        csrwi   vxrm, 0
        .endm

/* Final result */
        .macro PASS
        li      gp, 1
        j       write_tohost
        .endm

        .macro FAIL testnum
        li      gp, (((\testnum) << 1) | 1)
        j       write_tohost
        .endm

/* Compare register against a 64-bit immediate */
        .macro CHECK_EQ reg, imm, testnum
        li      t6, \imm
        beq     \reg, t6, 9f
        FAIL    \testnum
9:
        .endm

/* Compare register against another register */
        .macro CHECK_EQ_R reg, reg2, testnum
        beq     \reg, \reg2, 9f
        FAIL    \testnum
9:
        .endm

/* Compare CSR against immediate (clobbers t5, t6) */
        .macro CHECK_CSR_EQ csr, imm, testnum
        csrr    t5, \csr
        CHECK_EQ t5, \imm, \testnum
        .endm

/* Compare zero-extended 32-bit memory word sym+off against imm (clobbers t5,t6) */
        .macro CHECK_MEM_W sym, off, imm, testnum
        la      t5, \sym
        lwu     t5, \off(t5)
        CHECK_EQ t5, \imm, \testnum
        .endm

/* Compare vector register contents (first nwords 32-bit elems) vs expected
 * data label via vse32 + scalar compares. Caller must have vl>=nwords, e32.
 * Clobbers t4,t5,t6 and vec_store_buf. */
        .macro CHECK_VEC_EQ_W vreg, expected_sym, nwords, testnum
        la      t4, vec_store_buf
        vse32.v \vreg, (t4)
        la      t5, \expected_sym
        .set    cvi_, 0
        .rept   \nwords
        lwu     t6, cvi_*4(t4)
        lwu     t3, cvi_*4(t5)
        beq     t6, t3, 8f
        FAIL    \testnum
8:
        .set    cvi_, cvi_+1
        .endr
        .endm

/* Compare ndw 64-bit dwords at (bufreg) vs (expreg) (any SEW; byte-exact).
 * Clobbers t5,t6. Fails with testnum on first mismatch. */
        .macro CHECK_BUF_EQ_D bufreg, expreg, ndw, testnum
        .set    cbd_, 0
        .rept   \ndw
        ld      t5, cbd_*8(\bufreg)
        ld      t6, cbd_*8(\expreg)
        beq     t5, t6, 7f
        FAIL    \testnum
7:
        .set    cbd_, cbd_+1
        .endr
        .endm

/* Trap check: handler's recorded mcause/mepc/count. Clobbers t5,t6. */
        .macro CHECK_TRAP mcause, mepc_label, testnum
        CHECK_MEM_W trap_mcause, 0, \mcause, \testnum
        la      t5, trap_mepc
        ld      t5, 0(t5)
        la      t6, \mepc_label
        beq     t5, t6, 9f
        FAIL    \testnum
9:
        .endm

        .macro CHECK_TRAP_COUNT n, testnum
        la      t5, trap_count
        ld      t5, 0(t5)
        CHECK_EQ t5, \n, \testnum
        .endm

/* trap_skip: 0 = unexpected trap => FAIL; nonzero = mepc+=4 and mret */
        .macro SET_TRAP_SKIP val
        la      t5, trap_skip
        li      t6, \val
        sd      t6, 0(t5)
        .endm

/* Handler + data. Place after test code (and after PASS). */
        .macro RVV_TEST_END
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
        la      t2, trap_skip
        ld      t2, 0(t2)
        beqz    t2, rvv_unexpected_trap
        csrr    t1, mepc
        addi    t1, t1, 4
        csrw    mepc, t1
        ld      t1, 0(t0)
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
        .align  4
vec_store_buf: .fill 16, 4, 0     /* up to 16 x 32-bit (m1 VLEN<=512) */
        .endm
