/* #28: LMUL>1 mask-producing FP compare fflags (NV) accumulated across iterations.
 * #31: narrowing FP conversion fflags gated by per-element active mask (both passes).
 * VLEN=256: e32/m2 = 8 elems per register; narrowing e64/m2 -> e32/m1 = 4 elems per pass.
 * Expected values derived from RVV 1.0 / issue text (also valid on Spike).
 * Failure testnums: 10x = #28 flags (+1 mask), 20x = #31.
 */
#include "../common/rvv_test.h"

/* ---- #28 helpers: load v8,v12 (e32,m2) from data a,b; v0 mask bits = m ---- */
        .macro C28_SETUP a, b, m, vl
        vsetivli zero, 1, e64, m1, ta, ma
        li      t0, \m
        vmv.s.x v0, t0
        li      a3, 16
        vsetvli t0, a3, e32, m2, ta, ma
        la      a0, \a
        vle32.v v8, (a0)
        la      a0, \b
        vle32.v v12, (a0)
        li      a3, \vl
        vsetvli t0, a3, e32, m2, ta, ma
        la      a5, obuf
        sd      zero, 0(a5)
        csrwi   frm, 0
        csrwi   fflags, 0
        .endm
        /* check flags then mask bits (first 16 bits) */
        .macro C28_CHK flags, mask, tn
        csrr    t4, fflags
        la      a5, obuf
        vsm.v   v4, (a5)
        CHECK_EQ t4, \flags, \tn
        lhu     t4, 0(a5)
        CHECK_EQ t4, \mask, (\tn)+1
        .endm
        .macro C28_CHKF flags, tn
        csrr    t4, fflags
        CHECK_EQ t4, \flags, \tn
        .endm

/* ---- #31 helper: v8/v9 = e64 m2 src, vl at e32/m1, v0 = m ---- */
        .macro C31_SETUP src, vl, m
        vsetivli zero, 1, e64, m1, ta, ma
        li      t0, \m
        vmv.s.x v0, t0
        vsetivli zero, 8, e64, m2, ta, ma
        la      a0, \src
        vle64.v v8, (a0)
        li      a3, \vl
        vsetvli t0, a3, e32, m1, ta, ma
        csrwi   frm, 0
        csrwi   fflags, 0
        .endm

        .macro CSR_CHK f, tn
        csrr    t4, fflags
        CHECK_EQ t4, \f, \tn
        .endm

RVV_TEST_BEGIN
        la      a0, fhalf
        flw     fa0, 0(a0)
        /* ================= #28 ================= */
        /* 1: vmfeq sNaN only in elem 0 (reg 0), vl=16 -> NV */
        C28_SETUP snan0, one16, 0xffff, 16
        vmfeq.vv v4, v8, v12
        C28_CHK 0x10, 0xfffe, 101
        /* 2: vmflt qNaN only in elem 0 -> NV */
        C28_SETUP qnan0, two16, 0xffff, 16
        vmflt.vv v4, v8, v12
        C28_CHK 0x10, 0xfffe, 103
        /* 3: vmfle qNaN elem 0 -> NV */
        C28_SETUP qnan0, two16, 0xffff, 16
        vmfle.vv v4, v8, v12
        C28_CHK 0x10, 0xfffe, 105
        /* 4: vmfgt.vf qNaN elem 0 -> NV */
        C28_SETUP qnan0, two16, 0xffff, 16
        vmfgt.vf v4, v8, fa0
        C28_CHK 0x10, 0xfffe, 107
        /* 5: vmfge.vf qNaN elem 0 -> NV */
        C28_SETUP qnan0, two16, 0xffff, 16
        vmfge.vf v4, v8, fa0
        C28_CHK 0x10, 0xfffe, 109
        /* 6: vmfeq qNaN only -> no NV (and no leak from previous insn) */
        C28_SETUP qnan0, one16, 0xffff, 16
        vmfeq.vv v4, v8, v12
        C28_CHK 0x00, 0xfffe, 111
        /* 7: NaN only in elem 9 (last reg) still NV */
        C28_SETUP qnan9, two16, 0xffff, 16
        vmflt.vv v4, v8, v12
        C28_CHK 0x10, 0xfdff, 113
        /* 8: qNaN only in tail element (vl=10, NaN at 12) -> 0 */
        C28_SETUP qnan12, two16, 0xffff, 10
        vmflt.vv v4, v8, v12
        C28_CHKF 0x00, 115
        /* 9: sNaN in masked-off elem 0 (v0 bit0 clear), vl=16 -> 0 */
        C28_SETUP snan0, one16, 0xfffe, 16
        vmfeq.vv v4, v8, v12, v0.t
        C28_CHKF 0x00, 116
        /* 10: qNaN in masked-off elem 0, vmflt -> 0 */
        C28_SETUP qnan0, two16, 0xfffe, 16
        vmflt.vv v4, v8, v12, v0.t
        C28_CHKF 0x00, 117
        /* 11: NaN in tail elem 12 with sNaN vmfeq, vl=8 (single reg) -> 0 */
        C28_SETUP snan12, one16, 0xffff, 8
        vmfeq.vv v4, v8, v12
        C28_CHKF 0x00, 118
        /* 12: sNaN in elem0 active, elem 8..15 masked off -> NV (reg0 flag only) */
        C28_SETUP snan0, one16, 0x00ff, 16
        vmfeq.vv v4, v8, v12, v0.t
        C28_CHKF 0x10, 119

        /* ================= #31 ================= */
        /* a: vfncvt.f.f.w vl=2, elem1 denormal (pass 0 active) -> UF|NX */
        C31_SETUP den1, 2, 0xff
        vfncvt.f.f.w v4, v8
        CSR_CHK 0x03, 201
        /* b: vl=1, elems 4..7 denormal (tail) -> 0 */
        C31_SETUP tden, 1, 0xff
        vfncvt.f.f.w v4, v8
        CSR_CHK 0x00, 202
        /* c: vfncvt.x.f.w vl=1, elems 4..7 qNaN (tail) -> 0 */
        C31_SETUP tqnan, 1, 0xff
        vfncvt.x.f.w v4, v8
        CSR_CHK 0x00, 203
        /* d: vl=8, v0=0x01, elem4 denormal masked off -> 0 */
        C31_SETUP den4, 8, 0x01
        vfncvt.f.f.w v4, v8, v0.t
        CSR_CHK 0x00, 204
        /* e: vl=8, v0=0x10, elem4 denormal active (pass 1) -> UF|NX */
        C31_SETUP den4, 8, 0x10
        vfncvt.f.f.w v4, v8, v0.t
        CSR_CHK 0x03, 205
        /* f: control, vl=8 all normal -> 0 */
        C31_SETUP nrm8, 8, 0xff
        vfncvt.f.f.w v4, v8
        CSR_CHK 0x00, 206
        /* g: all active, elem 6 denormal -> 0x03 */
        C31_SETUP den6, 8, 0xff
        vfncvt.f.f.w v4, v8
        CSR_CHK 0x03, 207
        /* h: all active, elem 2 denormal (pass 0) -> 0x03 */
        C31_SETUP den2, 8, 0xff
        vfncvt.f.f.w v4, v8
        CSR_CHK 0x03, 208
        /* i: x.f.w vl=8 qNaN elem 5 active -> NV */
        C31_SETUP qn5, 8, 0xff
        vfncvt.x.f.w v4, v8
        CSR_CHK 0x10, 209
        /* j: x.f.w vl=2 qNaN elem 1 -> NV */
        C31_SETUP qn1, 2, 0xff
        vfncvt.x.f.w v4, v8
        CSR_CHK 0x10, 210
        /* k: v0=0x0f, elem4 denormal masked off, elem 1 normal -> 0 (pass1 masked) */
        C31_SETUP den4, 8, 0x0f
        vfncvt.f.f.w v4, v8, v0.t
        CSR_CHK 0x00, 211
        /* l: v0=0xf0, elem2 denormal masked off (pass 0) -> 0 */
        C31_SETUP den2, 8, 0xf0
        vfncvt.f.f.w v4, v8, v0.t
        CSR_CHK 0x00, 212
        /* m: v0=0x04, elem2 denormal active (pass 0, masked) -> 0x03 */
        C31_SETUP den2, 8, 0x04
        vfncvt.f.f.w v4, v8, v0.t
        CSR_CHK 0x03, 213
        /* o: vfncvt.f.f.w vl=3, elem 3 denormal is tail -> 0 */
        C31_SETUP den3, 3, 0xff
        vfncvt.f.f.w v4, v8
        CSR_CHK 0x00, 215
        /* p: vl=4, elem 3 denormal active -> 0x03 */
        C31_SETUP den3, 4, 0xff
        vfncvt.f.f.w v4, v8
        CSR_CHK 0x03, 216
        PASS
RVV_TEST_END


        .data
        .align 6
fhalf:  .word 0x3f000000
        .align 6
one16:  .fill 16, 4, 0x3f800000
two16:  .fill 16, 4, 0x40000000
snan0:  .word 0x7fa00000
        .fill 15, 4, 0x3f800000
qnan0:  .word 0x7fc00000
        .fill 15, 4, 0x3f800000
qnan9:  .fill 9, 4, 0x3f800000
        .word 0x7fc00000
        .fill 6, 4, 0x3f800000
qnan12: .fill 12, 4, 0x3f800000
        .word 0x7fc00000
        .fill 3, 4, 0x3f800000
snan12: .fill 12, 4, 0x3f800000
        .word 0x7fa00000
        .fill 3, 4, 0x3f800000
        .align 6
nrm8: .dword 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000
        .align 6
den0: .dword 0x0000000000000001, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000
        .align 6
den1: .dword 0x3ff0000000000000, 0x0000000000000001, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000
        .align 6
den2: .dword 0x3ff0000000000000, 0x3ff0000000000000, 0x0000000000000001, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000
        .align 6
den3: .dword 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x0000000000000001, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000
        .align 6
den4: .dword 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x0000000000000001, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000
        .align 6
den6: .dword 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x0000000000000001, 0x3ff0000000000000
        .align 6
tden: .dword 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x0000000000000001, 0x0000000000000001, 0x0000000000000001, 0x0000000000000001
        .align 6
tqnan: .dword 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x7ff8000000000000, 0x7ff8000000000000, 0x7ff8000000000000, 0x7ff8000000000000
        .align 6
qn1: .dword 0x3ff0000000000000, 0x7ff8000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000
        .align 6
qn5: .dword 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x7ff8000000000000, 0x3ff0000000000000, 0x3ff0000000000000
        .align 4
obuf:   .fill 64, 1, 0
