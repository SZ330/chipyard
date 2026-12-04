/* Non-speculative vset{i}vl{i} (specs/CSR_DECODE_SPEC.md sec 3, issue #16).
 * Wrong-path vsetivli/vsetvli/vsetvl behind a mispredicted branch (condition
 * produced by a long dependent chain of integer divs; cold forward branch is
 * predicted not-taken but is taken, so the vset* sits on the wrong path) and
 * vset* younger than a faulting scalar load (mcause 5) must NOT change
 * vl / vtype / vstart.
 * Known state before each case: vl=5, vtype=0x11 (e32,m2,tu,mu), vstart=2.
 * Testnum map:
 *   1-3   wrong-path vsetivli x0,3,e8,m1           (vl / vtype / vstart)
 *   4-6   wrong-path vsetvli  t3,a1,e8,m8
 *   7-9   wrong-path vsetvl   t3,a1,a2
 *   10-12 wrong-path vsetivli t3,1,e64,m1
 *   13-15 wrong-path vsetvli  x0,x0,e16,m1 (keep-vl form, changes vtype)
 *   16-18 two wrong-path vset* back to back
 *   19-21 wrong-path vsetvli with reserved zimm (vill)
 *   22-24 correct-path vsetvli rd/vl/vtype afterwards
 *   25-26 vector ops still work (vadd result, store)
 *   30-37 vset* younger than faulting load, per variant: trap seen (mcause/
 *         count), vl, vtype, vstart as seen IN the handler, then the vset
 *         re-executes on the correct path (final vl/vtype)
 *   50    final vector sanity
 */
#include "../common/rvv_test.h"

        .macro DIVCHAIN reg
        li      \reg, 1
        li      t1, 1
        .rept   8
        div     \reg, \reg, t1
        .endr
        .endm

        .macro SETUP_STATE
        csrwi   vstart, 0
        li      a0, 5
        vsetvli x0, a0, e32, m2, tu, mu
        csrwi   vstart, 2
        .endm

        .macro CHECK_STATE tn
        csrr    t2, vl
        CHECK_EQ t2, 5, \tn
        csrr    t2, vtype
        CHECK_EQ t2, 0x11, (\tn)+1
        csrr    t2, vstart
        CHECK_EQ t2, 2, (\tn)+2
        csrwi   vstart, 0
        .endm

        .macro WP tn, a, b=nop
        SETUP_STATE
        DIVCHAIN t0
        bnez    t0, 1f                  /* always taken, predicted not taken */
        \a
        \b
1:
        CHECK_STATE \tn
        .endm

/* vset* younger than a faulting load. Handler records vl/vtype/vstart. */
        .macro FP tn, a
        SETUP_STATE
        la      t5, trap_count
        sd      zero, 0(t5)
        la      t5, trap_mcause
        li      t6, -1
        sd      t6, 0(t5)
        li      t0, 0x90000000          /* unmapped: access fault */
        li      t1, 1
        .rept   8
        div     t0, t0, t1
        .endr
f\tn:   ld      t2, 0(t0)
        \a
        CHECK_TRAP 5, f\tn, \tn
        CHECK_TRAP_COUNT 1, \tn
        la      t5, trap_vl
        ld      t5, 0(t5)
        CHECK_EQ t5, 5, (\tn)+1
        la      t5, trap_vtype
        ld      t5, 0(t5)
        CHECK_EQ t5, 0x11, (\tn)+1
        la      t5, trap_vstart
        ld      t5, 0(t5)
        CHECK_EQ t5, 2, (\tn)+1
        csrwi   vstart, 0
        .endm

RVV_TEST_BEGIN
        SET_TRAP_SKIP 1
        li      a1, 3
        li      a2, 0

        WP      1, "vsetivli x0, 3, e8, m1, tu, mu"
        WP      4, "vsetvli t3, a1, e8, m8, tu, mu"
        WP      7, "vsetvl t3, a1, a2"
        WP      10, "vsetivli t3, 1, e64, m1, tu, mu"
        WP      13, "vsetvli x0, x0, e16, m1, tu, mu"
        WP      16, "vsetivli t3, 7, e8, m1, tu, mu", "vsetvli x0, a1, e64, m1, tu, mu"
        WP      19, ".word (0x110<<20)|(11<<15)|(7<<12)|(28<<7)|0x57"

        /* ---- 22-26: correct path still right, queue not hung ---- */
        csrwi   vstart, 0
        li      a0, 7
        vsetvli t3, a0, e16, m1, tu, mu
        CHECK_EQ t3, 7, 22
        CHECK_CSR_EQ vl, 7, 23
        CHECK_CSR_EQ vtype, 0x08, 24
        vmv.v.i v4, 3
        vadd.vi v6, v4, 4
        la      a3, obuf
        vse16.v v6, (a3)
        lhu     t4, 0(a3)
        CHECK_EQ t4, 7, 25
        lhu     t4, 12(a3)
        CHECK_EQ t4, 7, 26

        /* ---- 30-37: younger than a faulting scalar load ---- */
        FP      30, "vsetivli x0, 3, e8, m1, tu, mu"
        CHECK_CSR_EQ vl, 3, 32
        CHECK_CSR_EQ vtype, 0x00, 32
        FP      33, "vsetvli t3, a1, e8, m8, tu, mu"
        CHECK_CSR_EQ vl, 3, 35
        CHECK_CSR_EQ vtype, 0x03, 35
        FP      36, "vsetvl t3, a1, a2"
        CHECK_CSR_EQ vl, 3, 38
        CHECK_CSR_EQ vtype, 0x00, 38
        FP      39, "vsetivli x0, 1, e64, m1, tu, mu"
        CHECK_CSR_EQ vl, 1, 41
        CHECK_CSR_EQ vtype, 0x18, 41

        /* ---- 50: final sanity ---- */
        li      a0, 4
        vsetvli t0, a0, e32, m1, tu, mu
        vmv.v.i v1, 9
        vadd.vv v2, v1, v1
        la      a3, obuf
        vse32.v v2, (a3)
        lwu     t4, 12(a3)
        CHECK_EQ t4, 18, 50
        PASS

/* Handler: as RVV_TEST_END plus records vl / vtype at trap time. */
        .section .text
        .align  2
rvv_trap_handler:
        csrrw   t0, mscratch, t0
        sd      t1, 0(t0)
        sd      t2, 8(t0)
        csrr    t1, mcause
        la      t2, trap_mcause
        sd      t1, 0(t2)
        csrr    t1, mepc
        la      t2, trap_mepc
        sd      t1, 0(t2)
        csrr    t1, vstart
        la      t2, trap_vstart
        sd      t1, 0(t2)
        csrr    t1, vl
        la      t2, trap_vl
        sd      t1, 0(t2)
        csrr    t1, vtype
        la      t2, trap_vtype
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
        csrrw   t0, mscratch, t0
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
trap_vl:      .dword 0
trap_vtype:   .dword 0
        .align  4
vec_store_buf: .fill 16, 4, 0
obuf:   .fill 16, 4, 0
