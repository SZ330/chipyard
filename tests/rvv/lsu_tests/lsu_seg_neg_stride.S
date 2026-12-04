/* #33: strided segment loads/stores (vlsseg<nf>e<eew>.v / vssseg<nf>e<eew>.v) must
 * address segment s, field f at  base + s*stride + f*(EEW/8),  also for negative
 * strides (incl. packed -nf*EEW/8) where the old unsigned subtraction wrapped.
 * VLEN = 256.  Window: 64 words (256B), base = window + 128.
 *
 * Load case : window = word k -> 0xC0DE0000|k; segment load into v8..v8+nf-1,
 *             whole-register dump of the group (vsNr.v) and per (f,s) compare with
 *             the word(s) at base + s*stride + f*EEW/8.
 * Store case: group v8.. = VAL + f*epr + s (vid.v / vadd.vx at e32/e64,m8), window
 *             SENT-filled, store, per (f,s) compare, and exactly nf*vl*(EEW/32)
 *             words differ from SENT (no stray writes inside the window).
 * Testnum = 100*case + step (step 1..4).
 */
#include "../common/rvv_test.h"

        .equ    SENT32, 0x5a5a5a5a
        .equ    VAL,    0x0000a000

        .macro FILLWIN
        la      t3, win
        li      t4, 64
        li      t2, SENT32
1:      sw      t2, 0(t3)
        addi    t3, t3, 4
        addi    t4, t4, -1
        bnez    t4, 1b
        .endm

        .macro INITWIN
        la      t3, win
        li      t4, 64
        li      t2, 0xC0DE0000
1:      sw      t2, 0(t3)
        addi    t3, t3, 4
        addi    t2, t2, 1
        addi    t4, t4, -1
        bnez    t4, 1b
        .endm

        /* Check loop over f<nf, s<vl.  \ld: lwu/ld ; \esh = log2(EEW bytes)
         * Load : actual = *(gbuf + f*32 + (s<<esh)); expected = *(base + s*stride + (f<<esh))
         * Store: actual = *(base + s*stride + (f<<esh)); expected = VAL + f*epr + s (epr=32>>esh)
         * s6 = base, s7 = gbuf */
        .macro CHECK_LOADED nf, vl, stride, esh, ld, tn
        li      a3, 0                           /* f */
6:      li      a4, 0                           /* s */
7:      slli    t0, a3, 5
        slli    t1, a4, \esh
        add     t0, t0, t1
        add     t0, t0, s7
        \ld     t1, 0(t0)                       /* actual */
        li      t0, \stride
        mul     t0, t0, a4
        slli    t2, a3, \esh
        add     t0, t0, t2
        add     t0, t0, s6
        \ld     t2, 0(t0)                       /* expected */
        beq     t1, t2, 8f
        FAIL    \tn
8:      addi    a4, a4, 1
        li      t0, \vl
        blt     a4, t0, 7b
        addi    a3, a3, 1
        li      t0, \nf
        blt     a3, t0, 6b
        .endm

        .macro CHECK_STORED nf, vl, stride, esh, ld, tn
        li      a3, 0
6:      li      a4, 0
7:      li      t0, \stride
        mul     t0, t0, a4
        slli    t2, a3, \esh
        add     t0, t0, t2
        add     t0, t0, s6
        \ld     t1, 0(t0)                       /* actual */
        li      t0, 32
        srli    t0, t0, \esh
        mul     t0, t0, a3
        add     t0, t0, a4
        li      t2, VAL
        add     t2, t2, t0                      /* expected */
        beq     t1, t2, 8f
        FAIL    \tn
8:      addi    a4, a4, 1
        li      t0, \vl
        blt     a4, t0, 7b
        addi    a3, a3, 1
        li      t0, \nf
        blt     a3, t0, 6b
        /* stray-write count: words != SENT32 in window == nf*vl*(EEW/4) */
        la      t3, win
        li      t4, 64
        li      t1, 0
        li      t2, SENT32
9:      lwu     t0, 0(t3)
        beq     t0, t2, 8f
        addi    t1, t1, 1
8:      addi    t3, t3, 4
        addi    t4, t4, -1
        bnez    t4, 9b
        CHECK_EQ t1, (\nf * \vl * (1 << \esh) / 4), \tn+1
        .endm

        /* nf, vl, stride, ew(bits 32|64), tn */
        .macro LSEG nf, vl, stride, ew, tn
        INITWIN
        vsetvli t0, x0, e32, m8, ta, ma
        li      t1, SENT32
        vmv.v.x v8, t1
        li      t1, \vl
        vsetvli t0, t1, e\ew, m1, tu, mu
        CHECK_EQ t0, \vl, \tn
        la      a0, win+128
        li      a2, \stride
        vlsseg\nf\()e\ew\().v v8, (a0), a2
        vsetvli t0, x0, e32, m8, ta, ma
        la      t3, gbuf
        vs8r.v  v8, (t3)
        la      s6, win+128
        la      s7, gbuf
        .if \ew == 32
        CHECK_LOADED \nf, \vl, \stride, 2, lwu, \tn+1
        .else
        CHECK_LOADED \nf, \vl, \stride, 3, ld, \tn+1
        .endif
        .endm

        .macro SSEG nf, vl, stride, ew, tn
        vsetvli t0, x0, e\ew, m8, ta, ma
        vid.v   v8
        li      t1, VAL
        vadd.vx v8, v8, t1
        FILLWIN
        li      t1, \vl
        vsetvli t0, t1, e\ew, m1, tu, mu
        CHECK_EQ t0, \vl, \tn
        la      a0, win+128
        li      a2, \stride
        vssseg\nf\()e\ew\().v v8, (a0), a2
        la      s6, win+128
        .if \ew == 32
        CHECK_STORED \nf, \vl, \stride, 2, lwu, \tn+1
        .else
        CHECK_STORED \nf, \vl, \stride, 3, ld, \tn+1
        .endif
        .endm

RVV_TEST_BEGIN
        /* ---- #33 headline: nf=4 e32, packed -16, vl=1 ---- */
        LSEG    4, 1, -16, 32, 100
        SSEG    4, 1, -16, 32, 110
        /* vl=4 negative strides -16 / -32 */
        LSEG    4, 4, -16, 32, 200
        SSEG    4, 4, -16, 32, 210
        LSEG    4, 4, -32, 32, 220
        SSEG    4, 4, -32, 32, 230
        /* e64 nf=2 packed -16 */
        LSEG    2, 1, -16, 64, 300
        SSEG    2, 1, -16, 64, 310
        LSEG    2, 4, -16, 64, 320
        SSEG    2, 4, -16, 64, 330
        /* other nf, packed negative (-nf*4) */
        LSEG    2, 4, -8, 32, 400
        SSEG    2, 4, -8, 32, 410
        LSEG    3, 4, -12, 32, 420
        SSEG    3, 4, -12, 32, 430
        LSEG    8, 4, -32, 32, 440
        SSEG    8, 4, -32, 32, 450
        /* positive-stride controls */
        LSEG    4, 4, 16, 32, 500
        SSEG    4, 4, 16, 32, 510
        LSEG    2, 4, 16, 64, 520
        SSEG    2, 4, 16, 64, 530
        LSEG    3, 4, 24, 32, 540
        SSEG    3, 4, 24, 32, 550
        LSEG    8, 4, 32, 32, 560
        SSEG    8, 4, 32, 32, 570
        PASS

RVV_TEST_END

        .data
        .align  6
win:    .fill   64, 4, 0
gbuf:   .fill   64, 4, 0
