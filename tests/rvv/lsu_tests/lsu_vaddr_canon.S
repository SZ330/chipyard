/* #15: vector element addresses must be canonicalised like the scalar AGU
 * (bits [63:39] folded into bit 39), not truncated to 40 bits.
 *
 * BAD = 0x0000_0100_8000_2000 aliases PA/VA 0x8000_2000 if bits [63:40] are
 * dropped.  The 16 bytes at 0x8000_2000 are a data block this test owns (placed
 * with .org inside .text, the only object linked at 0x80000000).
 *
 *  Part A (M-mode, Bare): vle64 / vse64 to BAD must raise access fault
 *    (mcause 5 / 7), vstart = 0, no register / memory modification.
 *  Part B (S-mode, Sv39; 1GiB identity leaf at VPN2=2 and a 1GiB leaf at
 *    VPN2=0x102 mapping 0xFFFF_FFC0_8000_0000 -> PA 0x8000_0000): vle64 / vse64 to
 *    BAD must raise page fault (mcause 13 / 15); canonical controls at
 *    0x8000_2000 and 0xFFFF_FFC0_8000_2000 must succeed.
 * mtval is only checked in its low 32 bits (0x80002000): spec allows several
 * sign-extension conventions for the upper bits.
 * Testnum map: 1-9 part A load, 10-17 part A store, 20-26 sv39 controls,
 *  30-36 sv39 load fault, 40-46 sv39 store fault, 50 final.
 */
#include "../exc_tests/exc_common.h"

        .equ    SENT64, 0x5a5a5a5a5a5a5a5a
        .equ    D0, 0x1122334455667788
        .equ    D1, 0x7a9aabbccddeeff0
        .equ    X0, 0x0f0e0d0c0b0a0908
        .equ    X1, 0x1716151413121110
        .equ    Y0, 0x6666666666666666
        .equ    Y1, 0x7777777777777777

        .macro CHECK_MEM_D addr, imm, tn
        ld      t5, \addr
        CHECK_EQ t5, \imm, \tn
        .endm

        .macro CHECK_MTVAL_LO32 imm, tn
        la      t5, trap_mtval
        ld      t5, 0(t5)
        slli    t5, t5, 32
        srli    t5, t5, 32
        CHECK_EQ t5, \imm, \tn
        .endm

        /* v8 (e64, vl=2) unchanged == SENT64 */
        .macro CHECK_V8_SENT tn
        la      a1, obuf
        vse64.v v8, (a1)
        CHECK_MEM_D 0(a1), SENT64, \tn
        CHECK_MEM_D 8(a1), SENT64, \tn
        .endm

        .macro CHECK_V8_BLK tn
        la      a1, obuf
        vse64.v v8, (a1)
        CHECK_MEM_D 0(a1), D0, \tn
        CHECK_MEM_D 8(a1), D1, \tn
        .endm

RVV_TEST_BEGIN
        SET_TRAP_SKIP 1
        li      s2, 0x80002000          /* alias PA / canonical VA */
        li      s3, 0x0000010080002000  /* BAD */
        li      s4, 0xFFFFFFC080002000  /* canonical negative Sv39 VA */
        li      s5, D0
        sd      s5, 0(s2)
        li      s5, D1
        sd      s5, 8(s2)
        li      t0, 2
        vsetvli t0, t0, e64, m1, tu, mu
        li      t1, X0
        vmv.v.x v9, t1                  /* store data */
        li      t1, SENT64
        vmv.v.x v8, t1

        /* ---- Part A: Bare M-mode ---- */
        CLEAR_TRAP
        mv      a0, s3
pA1:    vle64.v v8, (a0)
        CHECK_TRAP 5, pA1, 1
        CHECK_TRAP_COUNT 1, 2
        CHECK_TRAP_VSTART 0, 3
        CHECK_MTVAL_LO32 0x80002000, 4
        csrwi   vstart, 0
        CHECK_V8_SENT 5
        CHECK_MEM_D 0(s2), D0, 6
        CHECK_MEM_D 8(s2), D1, 7

        CLEAR_TRAP
        mv      a0, s3
pA2:    vse64.v v9, (a0)
        CHECK_TRAP 7, pA2, 10
        CHECK_TRAP_COUNT 1, 11
        CHECK_TRAP_VSTART 0, 12
        CHECK_MTVAL_LO32 0x80002000, 13
        csrwi   vstart, 0
        CHECK_MEM_D 0(s2), D0, 14
        CHECK_MEM_D 8(s2), D1, 15

        /* ---- switch to Sv39 S-mode ---- */
        li      t0, -1
        csrw    pmpaddr0, t0            /* trap_skip covers "no PMP" */
        li      t0, 0x1f
        csrw    pmpcfg0, t0
        la      t0, root
        li      t1, ((0x80000 << 10) | 0xCF)   /* V R W X A D, 1GiB leaf -> PA 0x80000000 */
        sd      t1, 2*8(t0)
        li      t2, 0x102*8
        add     t2, t0, t2
        sd      t1, 0(t2)
        srli    t0, t0, 12
        li      t1, 8
        slli    t1, t1, 60
        or      t0, t0, t1
        csrw    satp, t0
        sfence.vma
        li      t0, 0x1800
        csrc    mstatus, t0
        li      t0, 0x0800              /* MPP = S */
        csrs    mstatus, t0
        la      t0, sEntry
        csrw    mepc, t0
        mret
sEntry:
        li      t0, 2
        vsetvli t0, t0, e64, m1, tu, mu
        li      t1, SENT64
        vmv.v.x v8, t1

        /* ---- controls ---- */
        CLEAR_TRAP
        mv      a0, s2
        vle64.v v8, (a0)
        NO_TRAP 20
        CHECK_V8_BLK 21
        li      t1, SENT64
        vmv.v.x v8, t1
        mv      a0, s4
        vle64.v v8, (a0)
        NO_TRAP 22
        CHECK_V8_BLK 23
        li      t1, X0
        vmv.v.x v9, t1
        mv      a0, s4
        vse64.v v9, (a0)
        NO_TRAP 24
        CHECK_MEM_D 0(s2), X0, 25
        CHECK_MEM_D 8(s2), X0, 26

        /* ---- Sv39 load fault ---- */
        li      t1, SENT64
        vmv.v.x v8, t1
        CLEAR_TRAP
        mv      a0, s3
pB1:    vle64.v v8, (a0)
        CHECK_TRAP 13, pB1, 30
        CHECK_TRAP_COUNT 1, 31
        CHECK_TRAP_VSTART 0, 32
        CHECK_MTVAL_LO32 0x80002000, 33
        csrwi   vstart, 0
        CHECK_V8_SENT 34
        CHECK_MEM_D 0(s2), X0, 35
        CHECK_MEM_D 8(s2), X0, 36

        /* ---- Sv39 store fault ---- */
        li      t1, Y0
        vmv.v.x v9, t1
        CLEAR_TRAP
        mv      a0, s3
pB2:    vse64.v v9, (a0)
        CHECK_TRAP 15, pB2, 40
        CHECK_TRAP_COUNT 1, 41
        CHECK_TRAP_VSTART 0, 42
        CHECK_MTVAL_LO32 0x80002000, 43
        csrwi   vstart, 0
        CHECK_MEM_D 0(s2), X0, 44
        CHECK_MEM_D 8(s2), X0, 45
        PASS

        .org    0x2000
        .align  4
alias_blk:                              /* PA 0x80002000 */
        .dword  D0, D1, 0, 0

        RVV_EXC_TEST_END

        .data
        .align  12
root:   .fill   512, 8, 0
        .align  4
obuf:   .fill   8, 8, 0
