/* Illegal vector load/store encodings/configurations -> precise mcause 2,
 * mepc==insn, mtval==0, one trap.  After every illegal op: v8..v31 (sentinel
 * 0xdeadbeef) and a memory buffer (0xa5a5a5a5) must be unmodified; a real
 * vle32/vse32 round trip (RECOVL) proves the pipeline does not hang.
 * Encodings the assembler rejects are built with VMEM_ENC (.word).
 * Testnum map:
 *   1-5   mew=1 (unit/strided/indexed, load & store, width 000/110/111)
 *   6-7   width=100 (decoded as scalar flq/fsq, illegal w/o Q; no mtval check)
 *   8-14  EMUL > 8 (vle64@e8m8, vle16@e8m8, vse64@e8m4, vle64@e8m2, vlse64,
 *         vluxei64 index EMUL 16)
 *   15-22 reserved lumop (00001,11111,01001,10001, mask-load w/ e32) and
 *         reserved sumop (00001, 10000, 01011 w/ e32)
 *   23-30 segment EMUL*nf>8 and vd+nf*EMUL>32
 *   31-36 whole-reg nf in {3,5,6,7} (load) / {3,5} (store)
 *   37-39 whole-reg vd not multiple of nf
 *   40-41 indexed load vd overlaps vs2
 *   42    masked load with vd=v0
 *   43-47 EMUL-group misalignment of vd / index
 *   48-49 legal edge cases that must NOT trap (vlseg8e32 at m1, same-EEW
 *         indexed overlap) with exact data check
 *   50    final recovery
 */
#include "exc_common.h"

        /* VMEM_ENC op, nf, mew, mop, vm, f20(lumop/rs2/vs2), rs1, width, vd */
        .macro VMEM_ENC op, nf, mew, mop, vm, f20, rs1, width, vd
        .word   ((\nf)<<29)|((\mew)<<28)|((\mop)<<26)|((\vm)<<25)|((\f20)<<20)|((\rs1)<<15)|((\width)<<12)|((\vd)<<7)|(\op)
        .endm

        .macro VT sew, lmul
        vsetvli t1, zero, \sew, \lmul, tu, mu
        .endm

        .macro SENT_ALL
        vsetvli t1, zero, e32, m8, tu, mu
        li      t0, 0xdeadbeef
        vmv.v.x v8, t0
        vmv.v.x v16, t0
        vmv.v.x v24, t0
        .endm

        .macro CHECK_SENT tn
        vsetvli t1, zero, e32, m8, tu, mu
        li      t0, 0xdeadbeef
        vmsne.vx v0, v8, t0
        vfirst.m t1, v0
        CHECK_EQ t1, -1, \tn
        vmsne.vx v0, v16, t0
        vfirst.m t1, v0
        CHECK_EQ t1, -1, \tn
        vmsne.vx v0, v24, t0
        vfirst.m t1, v0
        CHECK_EQ t1, -1, \tn
        .endm

        .macro CHECK_MEMS tn
        la      a1, mbuf
        la      a2, mexp
        CHECK_BUF_EQ_D a1, a2, 16, \tn
        .endm

        .macro ILL_FULL lbl, tn
        ILL_CHECK \lbl, \tn, 0
        CHECK_SENT \tn
        CHECK_MEMS \tn
        .endm

        .macro ILL_FULL_NOTVAL lbl, tn
        ILL_CHECK_NOTVAL \lbl, \tn
        CHECK_SENT \tn
        CHECK_MEMS \tn
        .endm

        /* encoded-by-.word illegal op, with vtype already set by caller */
        .macro ENC_ILL lbl, tn, op, nf, mew, mop, vm, f20, width, vd
        CLEAR_TRAP
\lbl:   VMEM_ENC \op, \nf, \mew, \mop, \vm, \f20, 10, \width, \vd
        ILL_FULL \lbl, \tn
        .endm

        .macro RECOVL tn
        csrwi   vstart, 0
        li      t0, 4
        vsetvli t0, t0, e32, m1, tu, mu
        la      a1, dv
        vle32.v v4, (a1)
        la      a2, obuf
        sd      zero, 0(a2)
        sd      zero, 8(a2)
        vse32.v v4, (a2)
        CHECK_BUF_EQ_D a2, a1, 2, \tn
        .endm

        .equ    LD, 0x07
        .equ    ST, 0x27

RVV_TEST_BEGIN
        SET_TRAP_SKIP 1
        la      a0, mbuf
        li      a3, 8
        SENT_ALL

        /* ---- 1-5: mew=1 ---- */
        VT      e32, m1
        ENC_ILL l1, 1, LD, 0, 1, 0, 1, 0, 0, 8     /* mew=1 w=000 (EEW128) unit-stride */
        VT      e32, m1
        ENC_ILL l2, 2, LD, 0, 1, 0, 1, 0, 6, 8     /* mew=1 w=110 */
        VT      e32, m1
        ENC_ILL l3, 3, ST, 0, 1, 0, 1, 0, 0, 8     /* mew=1 store */
        VT      e32, m1
        ENC_ILL l4, 4, LD, 0, 1, 2, 1, 13, 7, 8    /* mew=1 strided w=111 */
        VT      e32, m1
        ENC_ILL l5, 5, ST, 0, 1, 1, 1, 16, 0, 8    /* mew=1 indexed store */
        RECOVL  5

        /* ---- 6-7: width=100 (flq/fsq; not vector, illegal on this core) ---- */
        CLEAR_TRAP
l6:     VMEM_ENC LD, 0, 0, 0, 1, 0, 10, 4, 8
        ILL_FULL_NOTVAL l6, 6
        CLEAR_TRAP
l7:     VMEM_ENC ST, 0, 0, 0, 1, 0, 10, 4, 8
        ILL_FULL_NOTVAL l7, 7
        RECOVL  7

        /* ---- 8-14: EMUL out of range ---- */
        VT      e8, m8
        CLEAR_TRAP
l8:     vle64.v v8, (a0)
        ILL_FULL l8, 8
        VT      e8, m8
        CLEAR_TRAP
l9:     vle16.v v8, (a0)
        ILL_FULL l9, 9
        VT      e8, m4
        CLEAR_TRAP
l10:    vse64.v v8, (a0)
        ILL_FULL l10, 10
        VT      e8, m2
        CLEAR_TRAP
l11:    vle64.v v8, (a0)
        ILL_FULL l11, 11
        VT      e8, m8
        CLEAR_TRAP
l12:    vlse64.v v8, (a0), a3
        ILL_FULL l12, 12
        VT      e8, m2
        CLEAR_TRAP
l13:    vluxei64.v v8, (a0), v16        /* index EMUL = 8*2 = 16 */
        ILL_FULL l13, 13
        VT      e8, m4
        CLEAR_TRAP
l14:    vsuxei64.v v8, (a0), v16        /* index EMUL = 32 */
        ILL_FULL l14, 14
        RECOVL  14

        /* ---- 15-22: reserved lumop / sumop ---- */
        VT      e32, m1
        ENC_ILL l15, 15, LD, 0, 0, 0, 1, 1, 6, 8       /* lumop 00001 */
        VT      e32, m1
        ENC_ILL l16, 16, LD, 0, 0, 0, 1, 31, 6, 8      /* lumop 11111 */
        VT      e32, m1
        ENC_ILL l17, 17, LD, 0, 0, 0, 1, 9, 6, 8       /* lumop 01001 */
        VT      e32, m1
        ENC_ILL l18, 18, LD, 0, 0, 0, 1, 17, 6, 8      /* lumop 10001 */
        VT      e32, m1
        ENC_ILL l19, 19, LD, 0, 0, 0, 1, 11, 6, 8      /* mask load needs width 000 */
        VT      e32, m1
        ENC_ILL l20, 20, ST, 0, 0, 0, 1, 1, 6, 8       /* sumop 00001 */
        VT      e32, m1
        ENC_ILL l21, 21, ST, 0, 0, 0, 1, 16, 6, 8      /* sumop 10000 (ff store) */
        VT      e32, m1
        ENC_ILL l22, 22, ST, 0, 0, 0, 1, 11, 6, 8      /* mask store needs width 000 */
        RECOVL  22

        /* ---- 23-30: segments ---- */
        VT      e32, m4
        CLEAR_TRAP
l23:    vlseg3e32.v v8, (a0)            /* EMUL*nf = 12 */
        ILL_FULL l23, 23
        VT      e8, m2
        CLEAR_TRAP
l24:    vlseg8e8.v v8, (a0)             /* 16 */
        ILL_FULL l24, 24
        VT      e32, m8
        CLEAR_TRAP
l25:    vlseg2e32.v v8, (a0)            /* 16 */
        ILL_FULL l25, 25
        VT      e32, m4
        CLEAR_TRAP
l26:    vsseg4e32.v v8, (a0)            /* 16, store */
        ILL_FULL l26, 26
        VT      e32, m1
        CLEAR_TRAP
l27:    vlseg4e32.v v30, (a0)           /* 30+4 > 32 */
        ILL_FULL l27, 27
        VT      e32, m1
        CLEAR_TRAP
l28:    vlseg2e32.v v31, (a0)           /* 31+2 > 32 */
        ILL_FULL l28, 28
        VT      e32, m2
        CLEAR_TRAP
l29:    vlseg2e32.v v30, (a0)           /* 30+4 > 32 */
        ILL_FULL l29, 29
        VT      e8, m1
        CLEAR_TRAP
l30:    vsseg3e8.v v30, (a0)            /* 30+3 > 32, store */
        ILL_FULL l30, 30
        RECOVL  30

        /* ---- 31-39: whole-register ops ---- */
        VT      e32, m1
        ENC_ILL l31, 31, LD, 2, 0, 0, 1, 8, 6, 8       /* nf=2 -> 3 regs */
        VT      e32, m1
        ENC_ILL l32, 32, LD, 4, 0, 0, 1, 8, 6, 8       /* 5 regs */
        VT      e32, m1
        ENC_ILL l33, 33, LD, 5, 0, 0, 1, 8, 6, 8       /* 6 regs */
        VT      e32, m1
        ENC_ILL l34, 34, LD, 6, 0, 0, 1, 8, 6, 8       /* 7 regs */
        VT      e32, m1
        ENC_ILL l35, 35, ST, 2, 0, 0, 1, 8, 0, 8       /* vs3r.v w/ 3 regs */
        VT      e32, m1
        ENC_ILL l36, 36, ST, 4, 0, 0, 1, 8, 0, 8       /* 5 regs */
        VT      e32, m1
        CLEAR_TRAP
l37:    vl2re32.v v9, (a0)              /* vd not multiple of 2 */
        ILL_FULL l37, 37
        VT      e32, m1
        CLEAR_TRAP
l38:    vl4re32.v v10, (a0)             /* vd not multiple of 4 */
        ILL_FULL l38, 38
        VT      e32, m1
        CLEAR_TRAP
l39:    vs2r.v  v9, (a0)                /* vs3 not multiple of 2 */
        ILL_FULL l39, 39
        RECOVL  39

        /* ---- 40-41: indexed overlap ---- */
        VT      e32, m2
        CLEAR_TRAP
l40:    vluxei16.v v8, (a0), v8         /* vd group overlaps lower half of..same reg, EEW differs */
        ILL_FULL l40, 40
        VT      e32, m1
        CLEAR_TRAP
l41:    vluxseg2ei32.v v8, (a0), v8     /* nf=2 overlap */
        ILL_FULL l41, 41

        /* ---- 42: masked load into v0 ---- */
        VT      e32, m1
        CLEAR_TRAP
l42:    vle32.v v0, (a0), v0.t
        ILL_FULL l42, 42

        /* ---- 43-47: EMUL group alignment ---- */
        VT      e32, m2
        CLEAR_TRAP
l43:    vle32.v v9, (a0)
        ILL_FULL l43, 43
        VT      e32, m2
        CLEAR_TRAP
l44:    vle64.v v10, (a0)               /* EMUL 4, v10 unaligned */
        ILL_FULL l44, 44
        VT      e32, m2
        CLEAR_TRAP
l45:    vse32.v v9, (a0)
        ILL_FULL l45, 45
        VT      e32, m4
        CLEAR_TRAP
l46:    vluxei32.v v8, (a0), v18        /* index EMUL 4, v18 unaligned */
        ILL_FULL l46, 46
        VT      e32, m2
        CLEAR_TRAP
l47:    vlse32.v v9, (a0), a3
        ILL_FULL l47, 47
        RECOVL  47

        /* ---- 48-49: legal edge cases must not trap ---- */
        CLEAR_TRAP
        li      t0, 4
        vsetvli t0, t0, e32, m1, tu, mu
        la      a4, dv
        vlseg8e32.v v8, (a4)            /* EMUL*nf = 8: legal */
        NO_TRAP 48
        CHECK_VEC_EQ_W v8, seg0, 4, 48
        CHECK_VEC_EQ_W v15, seg7, 4, 48
        la      a1, didx
        vle32.v v8, (a1)
        CLEAR_TRAP
        vluxei32.v v8, (a4), v8         /* same-EEW exact overlap: legal */
        NO_TRAP 49
        CHECK_VEC_EQ_W v8, rev, 4, 49

        RECOVL  50
        PASS
RVV_EXC_TEST_END

        .data
        .align  4
dv:     .word 1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27,28,29,30,31,32
didx:   .word 12,8,4,0
rev:    .word 4,3,2,1
seg0:   .word 1,9,17,25
seg7:   .word 8,16,24,32
        .align  4
mbuf:   .fill 32, 4, 0xa5a5a5a5
mexp:   .fill 32, 4, 0xa5a5a5a5
obuf:   .fill 16, 4, 0
