/* SEW=64 vfdiv.vv / vfdiv.vf / vfrdiv.vf / vfsqrt.v (#35): exact results + fflags at e64 m1/m2,
 * normal/subnormal/zero/Inf/NaN, all frm modes, vl/vm/vstart, plus live-frm cases.
 * Expected values come from a bit-exact Python IEEE-754 model, cross-checked against Spike.
 * Failure testnum = 2*case+1 (fflags), 2*case+2 (data).  Baseline (no e64 divider) hangs -> timeout.
 * (Agent C2 appends the #29 vfrec7/vfrsqrt7 e64 checks in a marked section before PASS.)
 */
#include "../common/rvv_test.h"

        .macro RESTORE_FRM
        csrwi frm, 0
        .endm

/* #29: SEW=64 vfrec7.v / vfrsqrt7.v (expected values from RVV 1.0 spec algorithm
 * (python ref, cross-checked against spike). Failure testnum = 200+2k (result) / 201+2k (fflags).
 * Each case checks element 0 and element 3 of a splatted vl=4 e64 vector.
 */
        .macro EST_CASE op, in, frm, exp, fl, tn
        li      t0, \in
        vmv.v.x v8, t0
        csrwi   frm, \frm
        csrwi   fflags, 0
        \op     v16, v8
        vmv.x.s t1, v16
        csrr    t2, fflags
        vslidedown.vi v24, v16, 3
        vmv.x.s t3, v24
        CHECK_EQ t1, \exp, \tn
        CHECK_EQ t3, \exp, \tn
        CHECK_EQ t2, \fl, \tn+1
        .endm
        .macro VFREC7_CASE in, frm, exp, fl, tn
        EST_CASE vfrec7.v, \in, \frm, \exp, \fl, \tn
        .endm
        .macro VFRSQRT7_CASE in, frm, exp, fl, tn
        EST_CASE vfrsqrt7.v, \in, \frm, \exp, \fl, \tn
        .endm
RVV_TEST_BEGIN
        /* case 0: vfdiv.vv 6/3 exact m1 (fail 1=fflags, 2=data) */
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a0, d0_v16
        vle64.v v16, (a0)
        la      a0, d0_v8
        vle64.v v8, (a0)
        la      a0, d0_v24
        vle64.v v24, (a0)
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 0
        vfdiv.vv v8, v16, v24
        CHECK_CSR_EQ fflags, 0x0, 1
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e0
        CHECK_BUF_EQ_D a1, a2, 4, 2
        /* case 1: vfdiv.vv 1/3 etc RNE (fail 3=fflags, 4=data) */
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a0, d1_v16
        vle64.v v16, (a0)
        la      a0, d1_v8
        vle64.v v8, (a0)
        la      a0, d1_v24
        vle64.v v24, (a0)
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 0
        vfdiv.vv v8, v16, v24
        CHECK_CSR_EQ fflags, 0x1, 3
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e1
        CHECK_BUF_EQ_D a1, a2, 4, 4
        /* case 2: vfdiv.vv inexact RTZ (fail 5=fflags, 6=data) */
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a0, d2_v16
        vle64.v v16, (a0)
        la      a0, d2_v8
        vle64.v v8, (a0)
        la      a0, d2_v24
        vle64.v v24, (a0)
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 1
        vfdiv.vv v8, v16, v24
        CHECK_CSR_EQ fflags, 0x1, 5
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e2
        CHECK_BUF_EQ_D a1, a2, 4, 6
        /* case 3: vfdiv.vv inexact RDN (fail 7=fflags, 8=data) */
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a0, d3_v16
        vle64.v v16, (a0)
        la      a0, d3_v8
        vle64.v v8, (a0)
        la      a0, d3_v24
        vle64.v v24, (a0)
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 2
        vfdiv.vv v8, v16, v24
        CHECK_CSR_EQ fflags, 0x1, 7
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e3
        CHECK_BUF_EQ_D a1, a2, 4, 8
        /* case 4: vfdiv.vv inexact RUP (fail 9=fflags, 10=data) */
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a0, d4_v16
        vle64.v v16, (a0)
        la      a0, d4_v8
        vle64.v v8, (a0)
        la      a0, d4_v24
        vle64.v v24, (a0)
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 3
        vfdiv.vv v8, v16, v24
        CHECK_CSR_EQ fflags, 0x1, 9
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e4
        CHECK_BUF_EQ_D a1, a2, 4, 10
        /* case 5: vfdiv.vv inexact RMM (fail 11=fflags, 12=data) */
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a0, d5_v16
        vle64.v v16, (a0)
        la      a0, d5_v8
        vle64.v v8, (a0)
        la      a0, d5_v24
        vle64.v v24, (a0)
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 4
        vfdiv.vv v8, v16, v24
        CHECK_CSR_EQ fflags, 0x1, 11
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e5
        CHECK_BUF_EQ_D a1, a2, 4, 12
        /* case 6: vfdiv.vv DZ+NV (fail 13=fflags, 14=data) */
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a0, d6_v16
        vle64.v v16, (a0)
        la      a0, d6_v8
        vle64.v v8, (a0)
        la      a0, d6_v24
        vle64.v v24, (a0)
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 0
        vfdiv.vv v8, v16, v24
        CHECK_CSR_EQ fflags, 0x18, 13
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e6
        CHECK_BUF_EQ_D a1, a2, 4, 14
        /* case 7: vfdiv.vv DZ neg inf, x/inf (fail 15=fflags, 16=data) */
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a0, d7_v16
        vle64.v v16, (a0)
        la      a0, d7_v8
        vle64.v v8, (a0)
        la      a0, d7_v24
        vle64.v v24, (a0)
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 0
        vfdiv.vv v8, v16, v24
        CHECK_CSR_EQ fflags, 0x8, 15
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e7
        CHECK_BUF_EQ_D a1, a2, 4, 16
        /* case 8: vfdiv.vv sNaN (fail 17=fflags, 18=data) */
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a0, d8_v16
        vle64.v v16, (a0)
        la      a0, d8_v8
        vle64.v v8, (a0)
        la      a0, d8_v24
        vle64.v v24, (a0)
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 0
        vfdiv.vv v8, v16, v24
        CHECK_CSR_EQ fflags, 0x10, 17
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e8
        CHECK_BUF_EQ_D a1, a2, 4, 18
        /* case 9: vfdiv.vv qNaN only (fail 19=fflags, 20=data) */
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a0, d9_v16
        vle64.v v16, (a0)
        la      a0, d9_v8
        vle64.v v8, (a0)
        la      a0, d9_v24
        vle64.v v24, (a0)
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 0
        vfdiv.vv v8, v16, v24
        CHECK_CSR_EQ fflags, 0x0, 19
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e9
        CHECK_BUF_EQ_D a1, a2, 4, 20
        /* case 10: vfdiv.vv subnormal inexact (fail 21=fflags, 22=data) */
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a0, d10_v16
        vle64.v v16, (a0)
        la      a0, d10_v8
        vle64.v v8, (a0)
        la      a0, d10_v24
        vle64.v v24, (a0)
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 0
        vfdiv.vv v8, v16, v24
        CHECK_CSR_EQ fflags, 0x3, 21
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e10
        CHECK_BUF_EQ_D a1, a2, 4, 22
        /* case 11: vfdiv.vv subnormal exact (fail 23=fflags, 24=data) */
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a0, d11_v16
        vle64.v v16, (a0)
        la      a0, d11_v8
        vle64.v v8, (a0)
        la      a0, d11_v24
        vle64.v v24, (a0)
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 0
        vfdiv.vv v8, v16, v24
        CHECK_CSR_EQ fflags, 0x0, 23
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e11
        CHECK_BUF_EQ_D a1, a2, 4, 24
        /* case 12: vfdiv.vv overflow RNE (fail 25=fflags, 26=data) */
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a0, d12_v16
        vle64.v v16, (a0)
        la      a0, d12_v8
        vle64.v v8, (a0)
        la      a0, d12_v24
        vle64.v v24, (a0)
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 0
        vfdiv.vv v8, v16, v24
        CHECK_CSR_EQ fflags, 0x5, 25
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e12
        CHECK_BUF_EQ_D a1, a2, 4, 26
        /* case 13: vfdiv.vv overflow RTZ (fail 27=fflags, 28=data) */
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a0, d13_v16
        vle64.v v16, (a0)
        la      a0, d13_v8
        vle64.v v8, (a0)
        la      a0, d13_v24
        vle64.v v24, (a0)
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 1
        vfdiv.vv v8, v16, v24
        CHECK_CSR_EQ fflags, 0x5, 27
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e13
        CHECK_BUF_EQ_D a1, a2, 4, 28
        /* case 14: vfdiv.vv underflow (fail 29=fflags, 30=data) */
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a0, d14_v16
        vle64.v v16, (a0)
        la      a0, d14_v8
        vle64.v v8, (a0)
        la      a0, d14_v24
        vle64.v v24, (a0)
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 0
        vfdiv.vv v8, v16, v24
        CHECK_CSR_EQ fflags, 0x3, 29
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e14
        CHECK_BUF_EQ_D a1, a2, 4, 30
        /* case 15: vfdiv.vv underflow RUP (fail 31=fflags, 32=data) */
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a0, d15_v16
        vle64.v v16, (a0)
        la      a0, d15_v8
        vle64.v v8, (a0)
        la      a0, d15_v24
        vle64.v v24, (a0)
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 3
        vfdiv.vv v8, v16, v24
        CHECK_CSR_EQ fflags, 0x3, 31
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e15
        CHECK_BUF_EQ_D a1, a2, 4, 32
        /* case 16: vfdiv.vf exact (fail 33=fflags, 34=data) */
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a0, d16_v16
        vle64.v v16, (a0)
        la      a0, d16_v8
        vle64.v v8, (a0)
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la a0, scal_16
        fld fa0, 0(a0)
        csrwi   fflags, 0
        csrwi   frm, 0
        vfdiv.vf v8, v16, fa0
        CHECK_CSR_EQ fflags, 0x0, 33
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e16
        CHECK_BUF_EQ_D a1, a2, 4, 34
        /* case 17: vfdiv.vf 1/3 RDN (fail 35=fflags, 36=data) */
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a0, d17_v16
        vle64.v v16, (a0)
        la      a0, d17_v8
        vle64.v v8, (a0)
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la a0, scal_17
        fld fa0, 0(a0)
        csrwi   fflags, 0
        csrwi   frm, 2
        vfdiv.vf v8, v16, fa0
        CHECK_CSR_EQ fflags, 0x1, 35
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e17
        CHECK_BUF_EQ_D a1, a2, 4, 36
        /* case 18: vfdiv.vf div by 0 scalar (fail 37=fflags, 38=data) */
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a0, d18_v16
        vle64.v v16, (a0)
        la      a0, d18_v8
        vle64.v v8, (a0)
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la a0, scal_18
        fld fa0, 0(a0)
        csrwi   fflags, 0
        csrwi   frm, 0
        vfdiv.vf v8, v16, fa0
        CHECK_CSR_EQ fflags, 0x18, 37
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e18
        CHECK_BUF_EQ_D a1, a2, 4, 38
        /* case 19: vfrdiv.vf exact (fail 39=fflags, 40=data) */
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a0, d19_v16
        vle64.v v16, (a0)
        la      a0, d19_v8
        vle64.v v8, (a0)
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la a0, scal_19
        fld fa0, 0(a0)
        csrwi   fflags, 0
        csrwi   frm, 0
        vfrdiv.vf v8, v16, fa0
        CHECK_CSR_EQ fflags, 0x0, 39
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e19
        CHECK_BUF_EQ_D a1, a2, 4, 40
        /* case 20: vfrdiv.vf inexact RUP (fail 41=fflags, 42=data) */
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a0, d20_v16
        vle64.v v16, (a0)
        la      a0, d20_v8
        vle64.v v8, (a0)
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la a0, scal_20
        fld fa0, 0(a0)
        csrwi   fflags, 0
        csrwi   frm, 3
        vfrdiv.vf v8, v16, fa0
        CHECK_CSR_EQ fflags, 0x1, 41
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e20
        CHECK_BUF_EQ_D a1, a2, 4, 42
        /* case 21: vfrdiv.vf DZ (fail 43=fflags, 44=data) */
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a0, d21_v16
        vle64.v v16, (a0)
        la      a0, d21_v8
        vle64.v v8, (a0)
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la a0, scal_21
        fld fa0, 0(a0)
        csrwi   fflags, 0
        csrwi   frm, 0
        vfrdiv.vf v8, v16, fa0
        CHECK_CSR_EQ fflags, 0x8, 43
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e21
        CHECK_BUF_EQ_D a1, a2, 4, 44
        /* case 22: vfsqrt.v exact (fail 45=fflags, 46=data) */
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a0, d22_v16
        vle64.v v16, (a0)
        la      a0, d22_v8
        vle64.v v8, (a0)
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 0
        vfsqrt.v v8, v16
        CHECK_CSR_EQ fflags, 0x0, 45
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e22
        CHECK_BUF_EQ_D a1, a2, 4, 46
        /* case 23: vfsqrt.v sqrt(3) RNE (fail 47=fflags, 48=data) */
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a0, d23_v16
        vle64.v v16, (a0)
        la      a0, d23_v8
        vle64.v v8, (a0)
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 0
        vfsqrt.v v8, v16
        CHECK_CSR_EQ fflags, 0x1, 47
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e23
        CHECK_BUF_EQ_D a1, a2, 4, 48
        /* case 24: vfsqrt.v sqrt(3) RDN (fail 49=fflags, 50=data) */
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a0, d24_v16
        vle64.v v16, (a0)
        la      a0, d24_v8
        vle64.v v8, (a0)
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 2
        vfsqrt.v v8, v16
        CHECK_CSR_EQ fflags, 0x1, 49
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e24
        CHECK_BUF_EQ_D a1, a2, 4, 50
        /* case 25: vfsqrt.v sqrt(3) RUP (fail 51=fflags, 52=data) */
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a0, d25_v16
        vle64.v v16, (a0)
        la      a0, d25_v8
        vle64.v v8, (a0)
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 3
        vfsqrt.v v8, v16
        CHECK_CSR_EQ fflags, 0x1, 51
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e25
        CHECK_BUF_EQ_D a1, a2, 4, 52
        /* case 26: vfsqrt.v sqrt(3) RTZ (fail 53=fflags, 54=data) */
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a0, d26_v16
        vle64.v v16, (a0)
        la      a0, d26_v8
        vle64.v v8, (a0)
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 1
        vfsqrt.v v8, v16
        CHECK_CSR_EQ fflags, 0x1, 53
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e26
        CHECK_BUF_EQ_D a1, a2, 4, 54
        /* case 27: vfsqrt.v sqrt(3) RMM (fail 55=fflags, 56=data) */
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a0, d27_v16
        vle64.v v16, (a0)
        la      a0, d27_v8
        vle64.v v8, (a0)
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 4
        vfsqrt.v v8, v16
        CHECK_CSR_EQ fflags, 0x1, 55
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e27
        CHECK_BUF_EQ_D a1, a2, 4, 56
        /* case 28: vfsqrt.v NV neg (fail 57=fflags, 58=data) */
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a0, d28_v16
        vle64.v v16, (a0)
        la      a0, d28_v8
        vle64.v v8, (a0)
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 0
        vfsqrt.v v8, v16
        CHECK_CSR_EQ fflags, 0x10, 57
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e28
        CHECK_BUF_EQ_D a1, a2, 4, 58
        /* case 29: vfsqrt.v sNaN (fail 59=fflags, 60=data) */
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a0, d29_v16
        vle64.v v16, (a0)
        la      a0, d29_v8
        vle64.v v8, (a0)
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 0
        vfsqrt.v v8, v16
        CHECK_CSR_EQ fflags, 0x10, 59
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e29
        CHECK_BUF_EQ_D a1, a2, 4, 60
        /* case 30: vfsqrt.v -Inf (fail 61=fflags, 62=data) */
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a0, d30_v16
        vle64.v v16, (a0)
        la      a0, d30_v8
        vle64.v v8, (a0)
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 0
        vfsqrt.v v8, v16
        CHECK_CSR_EQ fflags, 0x10, 61
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e30
        CHECK_BUF_EQ_D a1, a2, 4, 62
        /* case 31: vfsqrt.v subnormal (fail 63=fflags, 64=data) */
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a0, d31_v16
        vle64.v v16, (a0)
        la      a0, d31_v8
        vle64.v v8, (a0)
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 0
        vfsqrt.v v8, v16
        CHECK_CSR_EQ fflags, 0x1, 63
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e31
        CHECK_BUF_EQ_D a1, a2, 4, 64
        /* case 32: vfsqrt.v subnormal RUP (fail 65=fflags, 66=data) */
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a0, d32_v16
        vle64.v v16, (a0)
        la      a0, d32_v8
        vle64.v v8, (a0)
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 3
        vfsqrt.v v8, v16
        CHECK_CSR_EQ fflags, 0x1, 65
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e32
        CHECK_BUF_EQ_D a1, a2, 4, 66
        /* case 33: m2 vfdiv.vv exact (fail 67=fflags, 68=data) */
        li      a3, 8
        vsetvli t0, a3, e64,m2,tu,mu
        la      a0, d33_v16
        vle64.v v16, (a0)
        la      a0, d33_v8
        vle64.v v8, (a0)
        la      a0, d33_v24
        vle64.v v24, (a0)
        li      a3, 8
        vsetvli t0, a3, e64,m2,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 0
        vfdiv.vv v8, v16, v24
        CHECK_CSR_EQ fflags, 0x0, 67
        li      a3, 8
        vsetvli t0, a3, e64,m2,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e33
        CHECK_BUF_EQ_D a1, a2, 8, 68
        /* case 34: m2 vfdiv.vv NX only in 2nd reg (fail 69=fflags, 70=data) */
        li      a3, 8
        vsetvli t0, a3, e64,m2,tu,mu
        la      a0, d34_v16
        vle64.v v16, (a0)
        la      a0, d34_v8
        vle64.v v8, (a0)
        la      a0, d34_v24
        vle64.v v24, (a0)
        li      a3, 8
        vsetvli t0, a3, e64,m2,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 0
        vfdiv.vv v8, v16, v24
        CHECK_CSR_EQ fflags, 0x1, 69
        li      a3, 8
        vsetvli t0, a3, e64,m2,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e34
        CHECK_BUF_EQ_D a1, a2, 8, 70
        /* case 35: m2 vfdiv.vv DZ only in 2nd reg (fail 71=fflags, 72=data) */
        li      a3, 8
        vsetvli t0, a3, e64,m2,tu,mu
        la      a0, d35_v16
        vle64.v v16, (a0)
        la      a0, d35_v8
        vle64.v v8, (a0)
        la      a0, d35_v24
        vle64.v v24, (a0)
        li      a3, 8
        vsetvli t0, a3, e64,m2,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 0
        vfdiv.vv v8, v16, v24
        CHECK_CSR_EQ fflags, 0x8, 71
        li      a3, 8
        vsetvli t0, a3, e64,m2,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e35
        CHECK_BUF_EQ_D a1, a2, 8, 72
        /* case 36: m2 vfdiv.vv RDN (fail 73=fflags, 74=data) */
        li      a3, 8
        vsetvli t0, a3, e64,m2,tu,mu
        la      a0, d36_v16
        vle64.v v16, (a0)
        la      a0, d36_v8
        vle64.v v8, (a0)
        la      a0, d36_v24
        vle64.v v24, (a0)
        li      a3, 8
        vsetvli t0, a3, e64,m2,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 2
        vfdiv.vv v8, v16, v24
        CHECK_CSR_EQ fflags, 0x1, 73
        li      a3, 8
        vsetvli t0, a3, e64,m2,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e36
        CHECK_BUF_EQ_D a1, a2, 8, 74
        /* case 37: m2 vfdiv.vf (fail 75=fflags, 76=data) */
        li      a3, 8
        vsetvli t0, a3, e64,m2,tu,mu
        la      a0, d37_v16
        vle64.v v16, (a0)
        la      a0, d37_v8
        vle64.v v8, (a0)
        li      a3, 8
        vsetvli t0, a3, e64,m2,tu,mu
        la a0, scal_37
        fld fa0, 0(a0)
        csrwi   fflags, 0
        csrwi   frm, 0
        vfdiv.vf v8, v16, fa0
        CHECK_CSR_EQ fflags, 0x0, 75
        li      a3, 8
        vsetvli t0, a3, e64,m2,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e37
        CHECK_BUF_EQ_D a1, a2, 8, 76
        /* case 38: m2 vfrdiv.vf NX in 1st reg only (fail 77=fflags, 78=data) */
        li      a3, 8
        vsetvli t0, a3, e64,m2,tu,mu
        la      a0, d38_v16
        vle64.v v16, (a0)
        la      a0, d38_v8
        vle64.v v8, (a0)
        li      a3, 8
        vsetvli t0, a3, e64,m2,tu,mu
        la a0, scal_38
        fld fa0, 0(a0)
        csrwi   fflags, 0
        csrwi   frm, 0
        vfrdiv.vf v8, v16, fa0
        CHECK_CSR_EQ fflags, 0x0, 77
        li      a3, 8
        vsetvli t0, a3, e64,m2,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e38
        CHECK_BUF_EQ_D a1, a2, 8, 78
        /* case 39: m2 vfsqrt.v exact (fail 79=fflags, 80=data) */
        li      a3, 8
        vsetvli t0, a3, e64,m2,tu,mu
        la      a0, d39_v16
        vle64.v v16, (a0)
        la      a0, d39_v8
        vle64.v v8, (a0)
        li      a3, 8
        vsetvli t0, a3, e64,m2,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 0
        vfsqrt.v v8, v16
        CHECK_CSR_EQ fflags, 0x0, 79
        li      a3, 8
        vsetvli t0, a3, e64,m2,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e39
        CHECK_BUF_EQ_D a1, a2, 8, 80
        /* case 40: m2 vfsqrt.v NV only in 2nd reg (fail 81=fflags, 82=data) */
        li      a3, 8
        vsetvli t0, a3, e64,m2,tu,mu
        la      a0, d40_v16
        vle64.v v16, (a0)
        la      a0, d40_v8
        vle64.v v8, (a0)
        li      a3, 8
        vsetvli t0, a3, e64,m2,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 0
        vfsqrt.v v8, v16
        CHECK_CSR_EQ fflags, 0x10, 81
        li      a3, 8
        vsetvli t0, a3, e64,m2,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e40
        CHECK_BUF_EQ_D a1, a2, 8, 82
        /* case 41: m2 vfsqrt.v RUP (fail 83=fflags, 84=data) */
        li      a3, 8
        vsetvli t0, a3, e64,m2,tu,mu
        la      a0, d41_v16
        vle64.v v16, (a0)
        la      a0, d41_v8
        vle64.v v8, (a0)
        li      a3, 8
        vsetvli t0, a3, e64,m2,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 3
        vfsqrt.v v8, v16
        CHECK_CSR_EQ fflags, 0x1, 83
        li      a3, 8
        vsetvli t0, a3, e64,m2,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e41
        CHECK_BUF_EQ_D a1, a2, 8, 84
        /* case 42: m2 vl=6 vfdiv.vv tail DZ not flagged (fail 85=fflags, 86=data) */
        li      a3, 8
        vsetvli t0, a3, e64,m2,tu,mu
        la      a0, d42_v16
        vle64.v v16, (a0)
        la      a0, d42_v8
        vle64.v v8, (a0)
        la      a0, d42_v24
        vle64.v v24, (a0)
        li      a3, 6
        vsetvli t0, a3, e64,m2,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 0
        vfdiv.vv v8, v16, v24
        CHECK_CSR_EQ fflags, 0x0, 85
        li      a3, 8
        vsetvli t0, a3, e64,m2,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e42
        CHECK_BUF_EQ_D a1, a2, 8, 86
        /* case 43: m2 vl=5 vfsqrt.v tail NV not flagged (fail 87=fflags, 88=data) */
        li      a3, 8
        vsetvli t0, a3, e64,m2,tu,mu
        la      a0, d43_v16
        vle64.v v16, (a0)
        la      a0, d43_v8
        vle64.v v8, (a0)
        li      a3, 5
        vsetvli t0, a3, e64,m2,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 0
        vfsqrt.v v8, v16
        CHECK_CSR_EQ fflags, 0x0, 87
        li      a3, 8
        vsetvli t0, a3, e64,m2,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e43
        CHECK_BUF_EQ_D a1, a2, 8, 88
        /* case 44: m1 vl=2 tail DZ not flagged (fail 89=fflags, 90=data) */
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a0, d44_v16
        vle64.v v16, (a0)
        la      a0, d44_v8
        vle64.v v8, (a0)
        la      a0, d44_v24
        vle64.v v24, (a0)
        li      a3, 2
        vsetvli t0, a3, e64,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 0
        vfdiv.vv v8, v16, v24
        CHECK_CSR_EQ fflags, 0x0, 89
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e44
        CHECK_BUF_EQ_D a1, a2, 4, 90
        /* case 45: m1 vl=1 (fail 91=fflags, 92=data) */
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a0, d45_v16
        vle64.v v16, (a0)
        la      a0, d45_v8
        vle64.v v8, (a0)
        la      a0, d45_v24
        vle64.v v24, (a0)
        li      a3, 1
        vsetvli t0, a3, e64,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 0
        vfdiv.vv v8, v16, v24
        CHECK_CSR_EQ fflags, 0x0, 91
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e45
        CHECK_BUF_EQ_D a1, a2, 4, 92
        /* case 46: m1 masked vfdiv DZ masked off (fail 93=fflags, 94=data) */
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a0, d46_v16
        vle64.v v16, (a0)
        la      a0, d46_v8
        vle64.v v8, (a0)
        la      a0, d46_v24
        vle64.v v24, (a0)
        vmv.v.i v0, 0
        li      a4, 13
        vmv.s.x v0, a4
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 0
        vfdiv.vv v8, v16, v24, v0.t
        CHECK_CSR_EQ fflags, 0x0, 93
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e46
        CHECK_BUF_EQ_D a1, a2, 4, 94
        /* case 47: m2 masked vfsqrt NV masked off (fail 95=fflags, 96=data) */
        li      a3, 8
        vsetvli t0, a3, e64,m2,tu,mu
        la      a0, d47_v16
        vle64.v v16, (a0)
        la      a0, d47_v8
        vle64.v v8, (a0)
        vmv.v.i v0, 0
        li      a4, 239
        vmv.s.x v0, a4
        li      a3, 8
        vsetvli t0, a3, e64,m2,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 0
        vfsqrt.v v8, v16, v0.t
        CHECK_CSR_EQ fflags, 0x0, 95
        li      a3, 8
        vsetvli t0, a3, e64,m2,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e47
        CHECK_BUF_EQ_D a1, a2, 8, 96
        /* case 48: m1 masked vfrdiv.vf (fail 97=fflags, 98=data) */
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a0, d48_v16
        vle64.v v16, (a0)
        la      a0, d48_v8
        vle64.v v8, (a0)
        vmv.v.i v0, 0
        li      a4, 13
        vmv.s.x v0, a4
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la a0, scal_48
        fld fa0, 0(a0)
        csrwi   fflags, 0
        csrwi   frm, 0
        vfrdiv.vf v8, v16, fa0, v0.t
        CHECK_CSR_EQ fflags, 0x0, 97
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e48
        CHECK_BUF_EQ_D a1, a2, 4, 98
        /* case 49: live frm: vfdiv RDN then frm=RNE (fail 99=fflags, 100=data) */
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a0, d49_v16
        vle64.v v16, (a0)
        la      a0, d49_v8
        vle64.v v8, (a0)
        la      a0, d49_v24
        vle64.v v24, (a0)
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 2
        vfdiv.vv v8, v16, v24
        csrwi   frm, 0
        vfadd.vv v20, v16, v16
        CHECK_CSR_EQ fflags, 0x1, 99
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e49
        CHECK_BUF_EQ_D a1, a2, 4, 100
        /* case 50: live frm: vfsqrt RUP then frm=RNE (fail 101=fflags, 102=data) */
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a0, d50_v16
        vle64.v v16, (a0)
        la      a0, d50_v8
        vle64.v v8, (a0)
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 3
        vfsqrt.v v8, v16
        csrwi   frm, 0
        vfadd.vv v20, v16, v16
        CHECK_CSR_EQ fflags, 0x1, 101
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e50
        CHECK_BUF_EQ_D a1, a2, 4, 102
/* ---- #29: vfrec7.v / vfrsqrt7.v at e64 (testnum >= 200) ---- */
        li t0, 4
        vsetvli t0, t0, e64,m1,tu,mu
        VFREC7_CASE 0x4000000000000000, 0, 0x3fdfe00000000000, 0, 200
        VFREC7_CASE 0x4010000000000000, 0, 0x3fcfe00000000000, 0, 202
        VFREC7_CASE 0x3ff0000000000000, 0, 0x3fefe00000000000, 0, 204
        VFREC7_CASE 0xbff0000000000000, 0, 0xbfefe00000000000, 0, 206
        VFREC7_CASE 0x0000000000000000, 0, 0x7ff0000000000000, 8, 208
        VFREC7_CASE 0x8000000000000000, 0, 0xfff0000000000000, 8, 210
        VFREC7_CASE 0x7ff0000000000000, 0, 0x0000000000000000, 0, 212
        VFREC7_CASE 0xfff0000000000000, 0, 0x8000000000000000, 0, 214
        VFREC7_CASE 0x7ff8000000000000, 0, 0x7ff8000000000000, 0, 216
        VFREC7_CASE 0xfff8000000000000, 0, 0x7ff8000000000000, 0, 218
        VFREC7_CASE 0x7ff0000000000001, 0, 0x7ff8000000000000, 16, 220
        VFREC7_CASE 0xfff4000000000000, 0, 0x7ff8000000000000, 16, 222
        VFREC7_CASE 0x7ff8000000001234, 0, 0x7ff8000000000000, 0, 224
        VFREC7_CASE 0x0000000000000001, 0, 0x7ff0000000000000, 5, 226
        VFREC7_CASE 0x8000000000000001, 0, 0xfff0000000000000, 5, 228
        VFREC7_CASE 0x000fffffffffffff, 0, 0x7fd0000000000000, 0, 230
        VFREC7_CASE 0x0008000000000000, 0, 0x7fdfe00000000000, 0, 232
        VFREC7_CASE 0x0007ffffffffffff, 0, 0x7fe0000000000000, 0, 234
        VFREC7_CASE 0x0004000000000000, 0, 0x7fefe00000000000, 0, 236
        VFREC7_CASE 0x0003ffffffffffff, 0, 0x7ff0000000000000, 5, 238
        VFREC7_CASE 0x0002000000000000, 0, 0x7ff0000000000000, 5, 240
        VFREC7_CASE 0x0001000000000000, 0, 0x7ff0000000000000, 5, 242
        VFREC7_CASE 0x8004000000000000, 0, 0xffefe00000000000, 0, 244
        VFREC7_CASE 0x8002000000000000, 0, 0xfff0000000000000, 5, 246
        VFREC7_CASE 0x7fefffffffffffff, 0, 0x0004000000000000, 0, 248
        VFREC7_CASE 0xffefffffffffffff, 0, 0x8004000000000000, 0, 250
        VFREC7_CASE 0x7fe0000000000000, 0, 0x0007f80000000000, 0, 252
        VFREC7_CASE 0x7fe8000000000000, 0, 0x0005500000000000, 0, 254
        VFREC7_CASE 0x7fd0000000000000, 0, 0x000ff00000000000, 0, 256
        VFREC7_CASE 0x7fdfffffffffffff, 0, 0x0008000000000000, 0, 258
        VFREC7_CASE 0x0010000000000000, 0, 0x7fcfe00000000000, 0, 260
        VFREC7_CASE 0x8010000000000000, 0, 0xffcfe00000000000, 0, 262
        VFREC7_CASE 0x3fe0000000000000, 0, 0x3fffe00000000000, 0, 264
        VFREC7_CASE 0x4008000000000000, 0, 0x3fd5400000000000, 0, 266
        VFREC7_CASE 0x4024000000000000, 0, 0x3fb9800000000000, 0, 268
        VFREC7_CASE 0xc000000000000000, 0, 0xbfdfe00000000000, 0, 270
        VFREC7_CASE 0x3fb999999999999a, 0, 0x4024000000000000, 0, 272
        VFREC7_CASE 0x400921fb54442d18, 0, 0x3fd4600000000000, 0, 274
        VFREC7_CASE 0x0000800000000000, 0, 0x7ff0000000000000, 5, 276
        VFREC7_CASE 0x0000000000000800, 0, 0x7ff0000000000000, 5, 278
        VFREC7_CASE 0x0004000000000000, 1, 0x7fefe00000000000, 0, 280
        VFREC7_CASE 0x0004000000000000, 2, 0x7fefe00000000000, 0, 282
        VFREC7_CASE 0x0004000000000000, 3, 0x7fefe00000000000, 0, 284
        VFREC7_CASE 0x0004000000000000, 4, 0x7fefe00000000000, 0, 286
        VFREC7_CASE 0x0003ffffffffffff, 1, 0x7fefffffffffffff, 5, 288
        VFREC7_CASE 0x0003ffffffffffff, 2, 0x7fefffffffffffff, 5, 290
        VFREC7_CASE 0x0003ffffffffffff, 3, 0x7ff0000000000000, 5, 292
        VFREC7_CASE 0x0003ffffffffffff, 4, 0x7ff0000000000000, 5, 294
        VFREC7_CASE 0x0002000000000000, 1, 0x7fefffffffffffff, 5, 296
        VFREC7_CASE 0x0002000000000000, 2, 0x7fefffffffffffff, 5, 298
        VFREC7_CASE 0x0002000000000000, 3, 0x7ff0000000000000, 5, 300
        VFREC7_CASE 0x0002000000000000, 4, 0x7ff0000000000000, 5, 302
        VFREC7_CASE 0x0000000000000001, 1, 0x7fefffffffffffff, 5, 304
        VFREC7_CASE 0x0000000000000001, 2, 0x7fefffffffffffff, 5, 306
        VFREC7_CASE 0x0000000000000001, 3, 0x7ff0000000000000, 5, 308
        VFREC7_CASE 0x0000000000000001, 4, 0x7ff0000000000000, 5, 310
        VFREC7_CASE 0x8000000000000001, 1, 0xffefffffffffffff, 5, 312
        VFREC7_CASE 0x8000000000000001, 2, 0xfff0000000000000, 5, 314
        VFREC7_CASE 0x8000000000000001, 3, 0xffefffffffffffff, 5, 316
        VFREC7_CASE 0x8000000000000001, 4, 0xfff0000000000000, 5, 318
        VFREC7_CASE 0x8001000000000000, 1, 0xffefffffffffffff, 5, 320
        VFREC7_CASE 0x8001000000000000, 2, 0xfff0000000000000, 5, 322
        VFREC7_CASE 0x8001000000000000, 3, 0xffefffffffffffff, 5, 324
        VFREC7_CASE 0x8001000000000000, 4, 0xfff0000000000000, 5, 326
        VFREC7_CASE 0x0008000000000000, 1, 0x7fdfe00000000000, 0, 328
        VFREC7_CASE 0x0008000000000000, 2, 0x7fdfe00000000000, 0, 330
        VFREC7_CASE 0x0008000000000000, 3, 0x7fdfe00000000000, 0, 332
        VFREC7_CASE 0x0008000000000000, 4, 0x7fdfe00000000000, 0, 334
        VFREC7_CASE 0x8008000000000000, 1, 0xffdfe00000000000, 0, 336
        VFREC7_CASE 0x8008000000000000, 2, 0xffdfe00000000000, 0, 338
        VFREC7_CASE 0x8008000000000000, 3, 0xffdfe00000000000, 0, 340
        VFREC7_CASE 0x8008000000000000, 4, 0xffdfe00000000000, 0, 342
        VFREC7_CASE 0x000fffffffffffff, 1, 0x7fd0000000000000, 0, 344
        VFREC7_CASE 0x000fffffffffffff, 2, 0x7fd0000000000000, 0, 346
        VFREC7_CASE 0x000fffffffffffff, 3, 0x7fd0000000000000, 0, 348
        VFREC7_CASE 0x000fffffffffffff, 4, 0x7fd0000000000000, 0, 350
        VFREC7_CASE 0x7fe0000000000000, 1, 0x0007f80000000000, 0, 352
        VFREC7_CASE 0x7fe0000000000000, 2, 0x0007f80000000000, 0, 354
        VFREC7_CASE 0x7fe0000000000000, 3, 0x0007f80000000000, 0, 356
        VFREC7_CASE 0x7fe0000000000000, 4, 0x0007f80000000000, 0, 358
        VFREC7_CASE 0x7fdfffffffffffff, 1, 0x0008000000000000, 0, 360
        VFREC7_CASE 0x7fdfffffffffffff, 2, 0x0008000000000000, 0, 362
        VFREC7_CASE 0x7fdfffffffffffff, 3, 0x0008000000000000, 0, 364
        VFREC7_CASE 0x7fdfffffffffffff, 4, 0x0008000000000000, 0, 366
        VFREC7_CASE 0x7fe8000000000000, 1, 0x0005500000000000, 0, 368
        VFREC7_CASE 0x7fe8000000000000, 2, 0x0005500000000000, 0, 370
        VFREC7_CASE 0x7fe8000000000000, 3, 0x0005500000000000, 0, 372
        VFREC7_CASE 0x7fe8000000000000, 4, 0x0005500000000000, 0, 374
        VFREC7_CASE 0xffe4000000000000, 1, 0x8006600000000000, 0, 376
        VFREC7_CASE 0xffe4000000000000, 2, 0x8006600000000000, 0, 378
        VFREC7_CASE 0xffe4000000000000, 3, 0x8006600000000000, 0, 380
        VFREC7_CASE 0xffe4000000000000, 4, 0x8006600000000000, 0, 382
        VFRSQRT7_CASE 0x4000000000000000, 0, 0x3fe6800000000000, 0, 384
        VFRSQRT7_CASE 0x4010000000000000, 0, 0x3fdfe00000000000, 0, 386
        VFRSQRT7_CASE 0x3ff0000000000000, 0, 0x3fefe00000000000, 0, 388
        VFRSQRT7_CASE 0xbff0000000000000, 0, 0x7ff8000000000000, 16, 390
        VFRSQRT7_CASE 0x0000000000000000, 0, 0x7ff0000000000000, 8, 392
        VFRSQRT7_CASE 0x8000000000000000, 0, 0xfff0000000000000, 8, 394
        VFRSQRT7_CASE 0x7ff0000000000000, 0, 0x0000000000000000, 0, 396
        VFRSQRT7_CASE 0xfff0000000000000, 0, 0x7ff8000000000000, 16, 398
        VFRSQRT7_CASE 0x7ff8000000000000, 0, 0x7ff8000000000000, 0, 400
        VFRSQRT7_CASE 0xfff8000000000000, 0, 0x7ff8000000000000, 0, 402
        VFRSQRT7_CASE 0x7ff0000000000001, 0, 0x7ff8000000000000, 16, 404
        VFRSQRT7_CASE 0xfff4000000000000, 0, 0x7ff8000000000000, 16, 406
        VFRSQRT7_CASE 0x7ff8000000001234, 0, 0x7ff8000000000000, 0, 408
        VFRSQRT7_CASE 0x0000000000000001, 0, 0x617fe00000000000, 0, 410
        VFRSQRT7_CASE 0x8000000000000001, 0, 0x7ff8000000000000, 16, 412
        VFRSQRT7_CASE 0x000fffffffffffff, 0, 0x5fe0000000000000, 0, 414
        VFRSQRT7_CASE 0x0008000000000000, 0, 0x5fe6800000000000, 0, 416
        VFRSQRT7_CASE 0x0007ffffffffffff, 0, 0x5fe6a00000000000, 0, 418
        VFRSQRT7_CASE 0x0004000000000000, 0, 0x5fefe00000000000, 0, 420
        VFRSQRT7_CASE 0x0003ffffffffffff, 0, 0x5ff0000000000000, 0, 422
        VFRSQRT7_CASE 0x0002000000000000, 0, 0x5ff6800000000000, 0, 424
        VFRSQRT7_CASE 0x0001000000000000, 0, 0x5fffe00000000000, 0, 426
        VFRSQRT7_CASE 0x8004000000000000, 0, 0x7ff8000000000000, 16, 428
        VFRSQRT7_CASE 0x8002000000000000, 0, 0x7ff8000000000000, 16, 430
        VFRSQRT7_CASE 0x7fefffffffffffff, 0, 0x1ff0000000000000, 0, 432
        VFRSQRT7_CASE 0xffefffffffffffff, 0, 0x7ff8000000000000, 16, 434
        VFRSQRT7_CASE 0x7fe0000000000000, 0, 0x1ff6800000000000, 0, 436
        VFRSQRT7_CASE 0x7fe8000000000000, 0, 0x1ff2600000000000, 0, 438
        VFRSQRT7_CASE 0x7fd0000000000000, 0, 0x1fffe00000000000, 0, 440
        VFRSQRT7_CASE 0x7fdfffffffffffff, 0, 0x1ff6a00000000000, 0, 442
        VFRSQRT7_CASE 0x0010000000000000, 0, 0x5fdfe00000000000, 0, 444
        VFRSQRT7_CASE 0x8010000000000000, 0, 0x7ff8000000000000, 16, 446
        VFRSQRT7_CASE 0x3fe0000000000000, 0, 0x3ff6800000000000, 0, 448
        VFRSQRT7_CASE 0x4008000000000000, 0, 0x3fe2600000000000, 0, 450
        VFRSQRT7_CASE 0x4024000000000000, 0, 0x3fd4200000000000, 0, 452
        VFRSQRT7_CASE 0xc000000000000000, 0, 0x7ff8000000000000, 16, 454
        VFRSQRT7_CASE 0x3fb999999999999a, 0, 0x4009400000000000, 0, 456
        VFRSQRT7_CASE 0x400921fb54442d18, 0, 0x3fe2000000000000, 0, 458
        VFRSQRT7_CASE 0x0000800000000000, 0, 0x6006800000000000, 0, 460
        VFRSQRT7_CASE 0x0000000000000800, 0, 0x6126800000000000, 0, 462
        VFRSQRT7_CASE 0x4010000000000000, 3, 0x3fdfe00000000000, 0, 464
        VFREC7_CASE 0x3ff0026f8c5187c1, 0, 0x3fefe00000000000, 0, 466
        VFRSQRT7_CASE 0x3ff0026f8c5187c1, 0, 0x3fefe00000000000, 0, 468
        VFREC7_CASE 0xc000026f8c5187c1, 0, 0xbfdfe00000000000, 0, 470
        VFRSQRT7_CASE 0x4000026f8c5187c1, 0, 0x3fe6800000000000, 0, 472
        VFREC7_CASE 0x8010026f8c5187c1, 0, 0xffcfe00000000000, 0, 474
        VFRSQRT7_CASE 0x0010026f8c5187c1, 0, 0x5fdfe00000000000, 0, 476
        VFREC7_CASE 0x8020026f8c5187c1, 0, 0xffbfe00000000000, 0, 478
        VFRSQRT7_CASE 0x0020026f8c5187c1, 0, 0x5fd6800000000000, 0, 480
        VFREC7_CASE 0x7fd0026f8c5187c1, 0, 0x000ff00000000000, 0, 482
        VFRSQRT7_CASE 0x7fd0026f8c5187c1, 0, 0x1fffe00000000000, 0, 484
        VFREC7_CASE 0x7fe0026f8c5187c1, 0, 0x0007f80000000000, 0, 486
        VFRSQRT7_CASE 0x7fe0026f8c5187c1, 0, 0x1ff6800000000000, 0, 488
        VFREC7_CASE 0x3ff07dac82a5f8b3, 0, 0x3fef200000000000, 0, 490
        VFRSQRT7_CASE 0x3ff07dac82a5f8b3, 0, 0x3fefa00000000000, 0, 492
        VFREC7_CASE 0x40007dac82a5f8b3, 0, 0x3fdf200000000000, 0, 494
        VFRSQRT7_CASE 0x40007dac82a5f8b3, 0, 0x3fe6600000000000, 0, 496
        VFREC7_CASE 0x00107dac82a5f8b3, 0, 0x7fcf200000000000, 0, 498
        VFRSQRT7_CASE 0x00107dac82a5f8b3, 0, 0x5fdfa00000000000, 0, 500
        VFREC7_CASE 0x00207dac82a5f8b3, 0, 0x7fbf200000000000, 0, 502
        VFRSQRT7_CASE 0x00207dac82a5f8b3, 0, 0x5fd6600000000000, 0, 504
        VFREC7_CASE 0xffd07dac82a5f8b3, 0, 0x800f900000000000, 0, 506
        VFRSQRT7_CASE 0x7fd07dac82a5f8b3, 0, 0x1fffa00000000000, 0, 508
        VFREC7_CASE 0x7fe07dac82a5f8b3, 0, 0x0007c80000000000, 0, 510
        VFRSQRT7_CASE 0x7fe07dac82a5f8b3, 0, 0x1ff6600000000000, 0, 512
        VFREC7_CASE 0x3ff0db1e1a8e39a0, 0, 0x3fee800000000000, 0, 514
        VFRSQRT7_CASE 0x3ff0db1e1a8e39a0, 0, 0x3fef200000000000, 0, 516
        VFREC7_CASE 0xc000db1e1a8e39a0, 0, 0xbfde800000000000, 0, 518
        VFRSQRT7_CASE 0x4000db1e1a8e39a0, 0, 0x3fe6000000000000, 0, 520
        VFREC7_CASE 0x0010db1e1a8e39a0, 0, 0x7fce800000000000, 0, 522
        VFRSQRT7_CASE 0x0010db1e1a8e39a0, 0, 0x5fdf200000000000, 0, 524
        VFREC7_CASE 0x8020db1e1a8e39a0, 0, 0xffbe800000000000, 0, 526
        VFRSQRT7_CASE 0x0020db1e1a8e39a0, 0, 0x5fd6000000000000, 0, 528
        VFREC7_CASE 0x7fd0db1e1a8e39a0, 0, 0x000f400000000000, 0, 530
        VFRSQRT7_CASE 0x7fd0db1e1a8e39a0, 0, 0x1fff200000000000, 0, 532
        VFREC7_CASE 0x7fe0db1e1a8e39a0, 0, 0x0007a00000000000, 0, 534
        VFRSQRT7_CASE 0x7fe0db1e1a8e39a0, 0, 0x1ff6000000000000, 0, 536
        VFREC7_CASE 0x3ff12feeffad6e8b, 0, 0x3fedc00000000000, 0, 538
        VFRSQRT7_CASE 0x3ff12feeffad6e8b, 0, 0x3feee00000000000, 0, 540
        VFREC7_CASE 0xc0012feeffad6e8b, 0, 0xbfddc00000000000, 0, 542
        VFRSQRT7_CASE 0x40012feeffad6e8b, 0, 0x3fe5e00000000000, 0, 544
        VFREC7_CASE 0x80112feeffad6e8b, 0, 0xffcdc00000000000, 0, 546
        VFRSQRT7_CASE 0x00112feeffad6e8b, 0, 0x5fdee00000000000, 0, 548
        VFREC7_CASE 0x80212feeffad6e8b, 0, 0xffbdc00000000000, 0, 550
        VFRSQRT7_CASE 0x00212feeffad6e8b, 0, 0x5fd5e00000000000, 0, 552
        VFREC7_CASE 0x7fd12feeffad6e8b, 0, 0x000ee00000000000, 0, 554
        VFRSQRT7_CASE 0x7fd12feeffad6e8b, 0, 0x1ffee00000000000, 0, 556
        VFREC7_CASE 0xffe12feeffad6e8b, 0, 0x8007700000000000, 0, 558
        VFRSQRT7_CASE 0x7fe12feeffad6e8b, 0, 0x1ff5e00000000000, 0, 560
        VFREC7_CASE 0x3ff18661baff0221, 0, 0x3fed200000000000, 0, 562
        VFRSQRT7_CASE 0x3ff18661baff0221, 0, 0x3fee800000000000, 0, 564
        VFREC7_CASE 0xc0018661baff0221, 0, 0xbfdd200000000000, 0, 566
        VFRSQRT7_CASE 0x40018661baff0221, 0, 0x3fe5800000000000, 0, 568
        VFREC7_CASE 0x00118661baff0221, 0, 0x7fcd200000000000, 0, 570
        VFRSQRT7_CASE 0x00118661baff0221, 0, 0x5fde800000000000, 0, 572
        VFREC7_CASE 0x00218661baff0221, 0, 0x7fbd200000000000, 0, 574
        VFRSQRT7_CASE 0x00218661baff0221, 0, 0x5fd5800000000000, 0, 576
        VFREC7_CASE 0x7fd18661baff0221, 0, 0x000e900000000000, 0, 578
        VFRSQRT7_CASE 0x7fd18661baff0221, 0, 0x1ffe800000000000, 0, 580
        VFREC7_CASE 0xffe18661baff0221, 0, 0x8007480000000000, 0, 582
        VFRSQRT7_CASE 0x7fe18661baff0221, 0, 0x1ff5800000000000, 0, 584
        VFREC7_CASE 0xbff1f5936876a0d1, 0, 0xbfec800000000000, 0, 586
        VFRSQRT7_CASE 0x3ff1f5936876a0d1, 0, 0x3fee400000000000, 0, 588
        VFREC7_CASE 0xc001f5936876a0d1, 0, 0xbfdc800000000000, 0, 590
        VFRSQRT7_CASE 0x4001f5936876a0d1, 0, 0x3fe5600000000000, 0, 592
        VFREC7_CASE 0x8011f5936876a0d1, 0, 0xffcc800000000000, 0, 594
        VFRSQRT7_CASE 0x0011f5936876a0d1, 0, 0x5fde400000000000, 0, 596
        VFREC7_CASE 0x8021f5936876a0d1, 0, 0xffbc800000000000, 0, 598
        VFRSQRT7_CASE 0x0021f5936876a0d1, 0, 0x5fd5600000000000, 0, 600
        VFREC7_CASE 0x7fd1f5936876a0d1, 0, 0x000e400000000000, 0, 602
        VFRSQRT7_CASE 0x7fd1f5936876a0d1, 0, 0x1ffe400000000000, 0, 604
        VFREC7_CASE 0xffe1f5936876a0d1, 0, 0x8007200000000000, 0, 606
        VFRSQRT7_CASE 0x7fe1f5936876a0d1, 0, 0x1ff5600000000000, 0, 608
        VFREC7_CASE 0x3ff24d84ac811eaf, 0, 0x3fec000000000000, 0, 610
        VFRSQRT7_CASE 0x3ff24d84ac811eaf, 0, 0x3fede00000000000, 0, 612
        VFREC7_CASE 0x40024d84ac811eaf, 0, 0x3fdc000000000000, 0, 614
        VFRSQRT7_CASE 0x40024d84ac811eaf, 0, 0x3fe5200000000000, 0, 616
        VFREC7_CASE 0x80124d84ac811eaf, 0, 0xffcc000000000000, 0, 618
        VFRSQRT7_CASE 0x00124d84ac811eaf, 0, 0x5fdde00000000000, 0, 620
        VFREC7_CASE 0x80224d84ac811eaf, 0, 0xffbc000000000000, 0, 622
        VFRSQRT7_CASE 0x00224d84ac811eaf, 0, 0x5fd5200000000000, 0, 624
        VFREC7_CASE 0x7fd24d84ac811eaf, 0, 0x000e000000000000, 0, 626
        VFRSQRT7_CASE 0x7fd24d84ac811eaf, 0, 0x1ffde00000000000, 0, 628
        VFREC7_CASE 0xffe24d84ac811eaf, 0, 0x8007000000000000, 0, 630
        VFRSQRT7_CASE 0x7fe24d84ac811eaf, 0, 0x1ff5200000000000, 0, 632
        VFREC7_CASE 0xbff2bead692734d6, 0, 0xbfeb600000000000, 0, 634
        VFRSQRT7_CASE 0x3ff2bead692734d6, 0, 0x3feda00000000000, 0, 636
        VFREC7_CASE 0x4002bead692734d6, 0, 0x3fdb600000000000, 0, 638
        VFRSQRT7_CASE 0x4002bead692734d6, 0, 0x3fe5000000000000, 0, 640
        VFREC7_CASE 0x8012bead692734d6, 0, 0xffcb600000000000, 0, 642
        VFRSQRT7_CASE 0x0012bead692734d6, 0, 0x5fdda00000000000, 0, 644
        VFREC7_CASE 0x0022bead692734d6, 0, 0x7fbb600000000000, 0, 646
        VFRSQRT7_CASE 0x0022bead692734d6, 0, 0x5fd5000000000000, 0, 648
        VFREC7_CASE 0xffd2bead692734d6, 0, 0x800db00000000000, 0, 650
        VFRSQRT7_CASE 0x7fd2bead692734d6, 0, 0x1ffda00000000000, 0, 652
        VFREC7_CASE 0x7fe2bead692734d6, 0, 0x0006d80000000000, 0, 654
        VFRSQRT7_CASE 0x7fe2bead692734d6, 0, 0x1ff5000000000000, 0, 656
        VFREC7_CASE 0xbff30993c1b9aecf, 0, 0xbfeae00000000000, 0, 658
        VFRSQRT7_CASE 0x3ff30993c1b9aecf, 0, 0x3fed400000000000, 0, 660
        VFREC7_CASE 0xc0030993c1b9aecf, 0, 0xbfdae00000000000, 0, 662
        VFRSQRT7_CASE 0x40030993c1b9aecf, 0, 0x3fe4c00000000000, 0, 664
        VFREC7_CASE 0x80130993c1b9aecf, 0, 0xffcae00000000000, 0, 666
        VFRSQRT7_CASE 0x00130993c1b9aecf, 0, 0x5fdd400000000000, 0, 668
        VFREC7_CASE 0x00230993c1b9aecf, 0, 0x7fbae00000000000, 0, 670
        VFRSQRT7_CASE 0x00230993c1b9aecf, 0, 0x5fd4c00000000000, 0, 672
        VFREC7_CASE 0x7fd30993c1b9aecf, 0, 0x000d700000000000, 0, 674
        VFRSQRT7_CASE 0x7fd30993c1b9aecf, 0, 0x1ffd400000000000, 0, 676
        VFREC7_CASE 0xffe30993c1b9aecf, 0, 0x8006b80000000000, 0, 678
        VFRSQRT7_CASE 0x7fe30993c1b9aecf, 0, 0x1ff4c00000000000, 0, 680
        VFREC7_CASE 0xbff37b269e321a50, 0, 0xbfea600000000000, 0, 682
        VFRSQRT7_CASE 0x3ff37b269e321a50, 0, 0x3fed200000000000, 0, 684
        VFREC7_CASE 0xc0037b269e321a50, 0, 0xbfda600000000000, 0, 686
        VFRSQRT7_CASE 0x40037b269e321a50, 0, 0x3fe4800000000000, 0, 688
        VFREC7_CASE 0x00137b269e321a50, 0, 0x7fca600000000000, 0, 690
        VFRSQRT7_CASE 0x00137b269e321a50, 0, 0x5fdd200000000000, 0, 692
        VFREC7_CASE 0x80237b269e321a50, 0, 0xffba600000000000, 0, 694
        VFRSQRT7_CASE 0x00237b269e321a50, 0, 0x5fd4800000000000, 0, 696
        VFREC7_CASE 0xffd37b269e321a50, 0, 0x800d300000000000, 0, 698
        VFRSQRT7_CASE 0x7fd37b269e321a50, 0, 0x1ffd200000000000, 0, 700
        VFREC7_CASE 0xffe37b269e321a50, 0, 0x8006980000000000, 0, 702
        VFRSQRT7_CASE 0x7fe37b269e321a50, 0, 0x1ff4800000000000, 0, 704
        VFREC7_CASE 0x3ff3db705e0345c9, 0, 0x3fe9e00000000000, 0, 706
        VFRSQRT7_CASE 0x3ff3db705e0345c9, 0, 0x3fecc00000000000, 0, 708
        VFREC7_CASE 0x4003db705e0345c9, 0, 0x3fd9e00000000000, 0, 710
        VFRSQRT7_CASE 0x4003db705e0345c9, 0, 0x3fe4400000000000, 0, 712
        VFREC7_CASE 0x0013db705e0345c9, 0, 0x7fc9e00000000000, 0, 714
        VFRSQRT7_CASE 0x0013db705e0345c9, 0, 0x5fdcc00000000000, 0, 716
        VFREC7_CASE 0x8023db705e0345c9, 0, 0xffb9e00000000000, 0, 718
        VFRSQRT7_CASE 0x0023db705e0345c9, 0, 0x5fd4400000000000, 0, 720
        VFREC7_CASE 0x7fd3db705e0345c9, 0, 0x000cf00000000000, 0, 722
        VFRSQRT7_CASE 0x7fd3db705e0345c9, 0, 0x1ffcc00000000000, 0, 724
        VFREC7_CASE 0xffe3db705e0345c9, 0, 0x8006780000000000, 0, 726
        VFRSQRT7_CASE 0x7fe3db705e0345c9, 0, 0x1ff4400000000000, 0, 728
        VFREC7_CASE 0x3ff431aa11bb691e, 0, 0x3fe9600000000000, 0, 730
        VFRSQRT7_CASE 0x3ff431aa11bb691e, 0, 0x3fec800000000000, 0, 732
        VFREC7_CASE 0x400431aa11bb691e, 0, 0x3fd9600000000000, 0, 734
        VFRSQRT7_CASE 0x400431aa11bb691e, 0, 0x3fe4200000000000, 0, 736
        VFREC7_CASE 0x001431aa11bb691e, 0, 0x7fc9600000000000, 0, 738
        VFRSQRT7_CASE 0x001431aa11bb691e, 0, 0x5fdc800000000000, 0, 740
        VFREC7_CASE 0x802431aa11bb691e, 0, 0xffb9600000000000, 0, 742
        VFRSQRT7_CASE 0x002431aa11bb691e, 0, 0x5fd4200000000000, 0, 744
        VFREC7_CASE 0xffd431aa11bb691e, 0, 0x800cb00000000000, 0, 746
        VFRSQRT7_CASE 0x7fd431aa11bb691e, 0, 0x1ffc800000000000, 0, 748
        VFREC7_CASE 0x7fe431aa11bb691e, 0, 0x0006580000000000, 0, 750
        VFRSQRT7_CASE 0x7fe431aa11bb691e, 0, 0x1ff4200000000000, 0, 752
        VFREC7_CASE 0xbff4890077724c56, 0, 0xbfe8e00000000000, 0, 754
        VFRSQRT7_CASE 0x3ff4890077724c56, 0, 0x3fec200000000000, 0, 756
        VFREC7_CASE 0xc004890077724c56, 0, 0xbfd8e00000000000, 0, 758
        VFRSQRT7_CASE 0x4004890077724c56, 0, 0x3fe3e00000000000, 0, 760
        VFREC7_CASE 0x8014890077724c56, 0, 0xffc8e00000000000, 0, 762
        VFRSQRT7_CASE 0x0014890077724c56, 0, 0x5fdc200000000000, 0, 764
        VFREC7_CASE 0x0024890077724c56, 0, 0x7fb8e00000000000, 0, 766
        VFRSQRT7_CASE 0x0024890077724c56, 0, 0x5fd3e00000000000, 0, 768
        VFREC7_CASE 0x7fd4890077724c56, 0, 0x000c700000000000, 0, 770
        VFRSQRT7_CASE 0x7fd4890077724c56, 0, 0x1ffc200000000000, 0, 772
        VFREC7_CASE 0xffe4890077724c56, 0, 0x8006380000000000, 0, 774
        VFRSQRT7_CASE 0x7fe4890077724c56, 0, 0x1ff3e00000000000, 0, 776
        VFREC7_CASE 0xbff4fb05dff93389, 0, 0xbfe8800000000000, 0, 778
        VFRSQRT7_CASE 0x3ff4fb05dff93389, 0, 0x3fec000000000000, 0, 780
        VFREC7_CASE 0xc004fb05dff93389, 0, 0xbfd8800000000000, 0, 782
        VFRSQRT7_CASE 0x4004fb05dff93389, 0, 0x3fe3c00000000000, 0, 784
        VFREC7_CASE 0x8014fb05dff93389, 0, 0xffc8800000000000, 0, 786
        VFRSQRT7_CASE 0x0014fb05dff93389, 0, 0x5fdc000000000000, 0, 788
        VFREC7_CASE 0x8024fb05dff93389, 0, 0xffb8800000000000, 0, 790
        VFRSQRT7_CASE 0x0024fb05dff93389, 0, 0x5fd3c00000000000, 0, 792
        VFREC7_CASE 0xffd4fb05dff93389, 0, 0x800c400000000000, 0, 794
        VFRSQRT7_CASE 0x7fd4fb05dff93389, 0, 0x1ffc000000000000, 0, 796
        VFREC7_CASE 0xffe4fb05dff93389, 0, 0x8006200000000000, 0, 798
        VFRSQRT7_CASE 0x7fe4fb05dff93389, 0, 0x1ff3c00000000000, 0, 800
        VFREC7_CASE 0x3ff55594f73326fb, 0, 0x3fe8000000000000, 0, 802
        VFRSQRT7_CASE 0x3ff55594f73326fb, 0, 0x3feba00000000000, 0, 804
        VFREC7_CASE 0xc0055594f73326fb, 0, 0xbfd8000000000000, 0, 806
        VFRSQRT7_CASE 0x40055594f73326fb, 0, 0x3fe3a00000000000, 0, 808
        VFREC7_CASE 0x00155594f73326fb, 0, 0x7fc8000000000000, 0, 810
        VFRSQRT7_CASE 0x00155594f73326fb, 0, 0x5fdba00000000000, 0, 812
        VFREC7_CASE 0x00255594f73326fb, 0, 0x7fb8000000000000, 0, 814
        VFRSQRT7_CASE 0x00255594f73326fb, 0, 0x5fd3a00000000000, 0, 816
        VFREC7_CASE 0xffd55594f73326fb, 0, 0x800c000000000000, 0, 818
        VFRSQRT7_CASE 0x7fd55594f73326fb, 0, 0x1ffba00000000000, 0, 820
        VFREC7_CASE 0xffe55594f73326fb, 0, 0x8006000000000000, 0, 822
        VFRSQRT7_CASE 0x7fe55594f73326fb, 0, 0x1ff3a00000000000, 0, 824
        VFREC7_CASE 0xbff5acc00599b27b, 0, 0xbfe7a00000000000, 0, 826
        VFRSQRT7_CASE 0x3ff5acc00599b27b, 0, 0x3feb800000000000, 0, 828
        VFREC7_CASE 0x4005acc00599b27b, 0, 0x3fd7a00000000000, 0, 830
        VFRSQRT7_CASE 0x4005acc00599b27b, 0, 0x3fe3800000000000, 0, 832
        VFREC7_CASE 0x8015acc00599b27b, 0, 0xffc7a00000000000, 0, 834
        VFRSQRT7_CASE 0x0015acc00599b27b, 0, 0x5fdb800000000000, 0, 836
        VFREC7_CASE 0x8025acc00599b27b, 0, 0xffb7a00000000000, 0, 838
        VFRSQRT7_CASE 0x0025acc00599b27b, 0, 0x5fd3800000000000, 0, 840
        VFREC7_CASE 0x7fd5acc00599b27b, 0, 0x000bd00000000000, 0, 842
        VFRSQRT7_CASE 0x7fd5acc00599b27b, 0, 0x1ffb800000000000, 0, 844
        VFREC7_CASE 0x7fe5acc00599b27b, 0, 0x0005e80000000000, 0, 846
        VFRSQRT7_CASE 0x7fe5acc00599b27b, 0, 0x1ff3800000000000, 0, 848
        VFREC7_CASE 0xbff60949269926f0, 0, 0xbfe7400000000000, 0, 850
        VFRSQRT7_CASE 0x3ff60949269926f0, 0, 0x3feb400000000000, 0, 852
        VFREC7_CASE 0x40060949269926f0, 0, 0x3fd7400000000000, 0, 854
        VFRSQRT7_CASE 0x40060949269926f0, 0, 0x3fe3400000000000, 0, 856
        VFREC7_CASE 0x80160949269926f0, 0, 0xffc7400000000000, 0, 858
        VFRSQRT7_CASE 0x00160949269926f0, 0, 0x5fdb400000000000, 0, 860
        VFREC7_CASE 0x80260949269926f0, 0, 0xffb7400000000000, 0, 862
        VFRSQRT7_CASE 0x00260949269926f0, 0, 0x5fd3400000000000, 0, 864
        VFREC7_CASE 0xffd60949269926f0, 0, 0x800ba00000000000, 0, 866
        VFRSQRT7_CASE 0x7fd60949269926f0, 0, 0x1ffb400000000000, 0, 868
        VFREC7_CASE 0x7fe60949269926f0, 0, 0x0005d00000000000, 0, 870
        VFRSQRT7_CASE 0x7fe60949269926f0, 0, 0x1ff3400000000000, 0, 872
        VFREC7_CASE 0xbff66143b97931f9, 0, 0xbfe6e00000000000, 0, 874
        VFRSQRT7_CASE 0x3ff66143b97931f9, 0, 0x3feb000000000000, 0, 876
        VFREC7_CASE 0xc0066143b97931f9, 0, 0xbfd6e00000000000, 0, 878
        VFRSQRT7_CASE 0x40066143b97931f9, 0, 0x3fe3200000000000, 0, 880
        VFREC7_CASE 0x00166143b97931f9, 0, 0x7fc6e00000000000, 0, 882
        VFRSQRT7_CASE 0x00166143b97931f9, 0, 0x5fdb000000000000, 0, 884
        VFREC7_CASE 0x00266143b97931f9, 0, 0x7fb6e00000000000, 0, 886
        VFRSQRT7_CASE 0x00266143b97931f9, 0, 0x5fd3200000000000, 0, 888
        VFREC7_CASE 0x7fd66143b97931f9, 0, 0x000b700000000000, 0, 890
        VFRSQRT7_CASE 0x7fd66143b97931f9, 0, 0x1ffb000000000000, 0, 892
        VFREC7_CASE 0xffe66143b97931f9, 0, 0x8005b80000000000, 0, 894
        VFRSQRT7_CASE 0x7fe66143b97931f9, 0, 0x1ff3200000000000, 0, 896
        VFREC7_CASE 0xbff6d095a0bcf6dd, 0, 0xbfe6800000000000, 0, 898
        VFRSQRT7_CASE 0x3ff6d095a0bcf6dd, 0, 0x3feac00000000000, 0, 900
        VFREC7_CASE 0x4006d095a0bcf6dd, 0, 0x3fd6800000000000, 0, 902
        VFRSQRT7_CASE 0x4006d095a0bcf6dd, 0, 0x3fe2e00000000000, 0, 904
        VFREC7_CASE 0x8016d095a0bcf6dd, 0, 0xffc6800000000000, 0, 906
        VFRSQRT7_CASE 0x0016d095a0bcf6dd, 0, 0x5fdac00000000000, 0, 908
        VFREC7_CASE 0x0026d095a0bcf6dd, 0, 0x7fb6800000000000, 0, 910
        VFRSQRT7_CASE 0x0026d095a0bcf6dd, 0, 0x5fd2e00000000000, 0, 912
        VFREC7_CASE 0xffd6d095a0bcf6dd, 0, 0x800b400000000000, 0, 914
        VFRSQRT7_CASE 0x7fd6d095a0bcf6dd, 0, 0x1ffac00000000000, 0, 916
        VFREC7_CASE 0xffe6d095a0bcf6dd, 0, 0x8005a00000000000, 0, 918
        VFRSQRT7_CASE 0x7fe6d095a0bcf6dd, 0, 0x1ff2e00000000000, 0, 920
        VFREC7_CASE 0x3ff724d70223f437, 0, 0x3fe6200000000000, 0, 922
        VFRSQRT7_CASE 0x3ff724d70223f437, 0, 0x3feaa00000000000, 0, 924
        VFREC7_CASE 0xc00724d70223f437, 0, 0xbfd6200000000000, 0, 926
        VFRSQRT7_CASE 0x400724d70223f437, 0, 0x3fe2e00000000000, 0, 928
        VFREC7_CASE 0x001724d70223f437, 0, 0x7fc6200000000000, 0, 930
        VFRSQRT7_CASE 0x001724d70223f437, 0, 0x5fdaa00000000000, 0, 932
        VFREC7_CASE 0x002724d70223f437, 0, 0x7fb6200000000000, 0, 934
        VFRSQRT7_CASE 0x002724d70223f437, 0, 0x5fd2e00000000000, 0, 936
        VFREC7_CASE 0x7fd724d70223f437, 0, 0x000b100000000000, 0, 938
        VFRSQRT7_CASE 0x7fd724d70223f437, 0, 0x1ffaa00000000000, 0, 940
        VFREC7_CASE 0x7fe724d70223f437, 0, 0x0005880000000000, 0, 942
        VFRSQRT7_CASE 0x7fe724d70223f437, 0, 0x1ff2e00000000000, 0, 944
        VFREC7_CASE 0x3ff79762071612ef, 0, 0x3fe5c00000000000, 0, 946
        VFRSQRT7_CASE 0x3ff79762071612ef, 0, 0x3fea600000000000, 0, 948
        VFREC7_CASE 0x40079762071612ef, 0, 0x3fd5c00000000000, 0, 950
        VFRSQRT7_CASE 0x40079762071612ef, 0, 0x3fe2a00000000000, 0, 952
        VFREC7_CASE 0x00179762071612ef, 0, 0x7fc5c00000000000, 0, 954
        VFRSQRT7_CASE 0x00179762071612ef, 0, 0x5fda600000000000, 0, 956
        VFREC7_CASE 0x00279762071612ef, 0, 0x7fb5c00000000000, 0, 958
        VFRSQRT7_CASE 0x00279762071612ef, 0, 0x5fd2a00000000000, 0, 960
        VFREC7_CASE 0x7fd79762071612ef, 0, 0x000ae00000000000, 0, 962
        VFRSQRT7_CASE 0x7fd79762071612ef, 0, 0x1ffa600000000000, 0, 964
        VFREC7_CASE 0x7fe79762071612ef, 0, 0x0005700000000000, 0, 966
        VFRSQRT7_CASE 0x7fe79762071612ef, 0, 0x1ff2a00000000000, 0, 968
        VFREC7_CASE 0x3ff7f7bd1cddf906, 0, 0x3fe5600000000000, 0, 970
        VFRSQRT7_CASE 0x3ff7f7bd1cddf906, 0, 0x3fea400000000000, 0, 972
        VFREC7_CASE 0xc007f7bd1cddf906, 0, 0xbfd5600000000000, 0, 974
        VFRSQRT7_CASE 0x4007f7bd1cddf906, 0, 0x3fe2800000000000, 0, 976
        VFREC7_CASE 0x0017f7bd1cddf906, 0, 0x7fc5600000000000, 0, 978
        VFRSQRT7_CASE 0x0017f7bd1cddf906, 0, 0x5fda400000000000, 0, 980
        VFREC7_CASE 0x8027f7bd1cddf906, 0, 0xffb5600000000000, 0, 982
        VFRSQRT7_CASE 0x0027f7bd1cddf906, 0, 0x5fd2800000000000, 0, 984
        VFREC7_CASE 0xffd7f7bd1cddf906, 0, 0x800ab00000000000, 0, 986
        VFRSQRT7_CASE 0x7fd7f7bd1cddf906, 0, 0x1ffa400000000000, 0, 988
        VFREC7_CASE 0x7fe7f7bd1cddf906, 0, 0x0005580000000000, 0, 990
        VFRSQRT7_CASE 0x7fe7f7bd1cddf906, 0, 0x1ff2800000000000, 0, 992
        VFREC7_CASE 0x3ff84725dd99a1e0, 0, 0x3fe5000000000000, 0, 994
        VFRSQRT7_CASE 0x3ff84725dd99a1e0, 0, 0x3fe9e00000000000, 0, 996
        VFREC7_CASE 0x40084725dd99a1e0, 0, 0x3fd5000000000000, 0, 998
        VFRSQRT7_CASE 0x40084725dd99a1e0, 0, 0x3fe2600000000000, 0, 1000
        VFREC7_CASE 0x80184725dd99a1e0, 0, 0xffc5000000000000, 0, 1002
        VFRSQRT7_CASE 0x00184725dd99a1e0, 0, 0x5fd9e00000000000, 0, 1004
        VFREC7_CASE 0x80284725dd99a1e0, 0, 0xffb5000000000000, 0, 1006
        VFRSQRT7_CASE 0x00284725dd99a1e0, 0, 0x5fd2600000000000, 0, 1008
        VFREC7_CASE 0xffd84725dd99a1e0, 0, 0x800a800000000000, 0, 1010
        VFRSQRT7_CASE 0x7fd84725dd99a1e0, 0, 0x1ff9e00000000000, 0, 1012
        VFREC7_CASE 0xffe84725dd99a1e0, 0, 0x8005400000000000, 0, 1014
        VFRSQRT7_CASE 0x7fe84725dd99a1e0, 0, 0x1ff2600000000000, 0, 1016
        VFREC7_CASE 0x3ff8be2f3e5d8053, 0, 0x3fe4c00000000000, 0, 1018
        VFRSQRT7_CASE 0x3ff8be2f3e5d8053, 0, 0x3fe9c00000000000, 0, 1020
        VFREC7_CASE 0x4008be2f3e5d8053, 0, 0x3fd4c00000000000, 0, 1022
        VFRSQRT7_CASE 0x4008be2f3e5d8053, 0, 0x3fe2400000000000, 0, 1024
        VFREC7_CASE 0x8018be2f3e5d8053, 0, 0xffc4c00000000000, 0, 1026
        VFRSQRT7_CASE 0x0018be2f3e5d8053, 0, 0x5fd9c00000000000, 0, 1028
        VFREC7_CASE 0x8028be2f3e5d8053, 0, 0xffb4c00000000000, 0, 1030
        VFRSQRT7_CASE 0x0028be2f3e5d8053, 0, 0x5fd2400000000000, 0, 1032
        VFREC7_CASE 0xffd8be2f3e5d8053, 0, 0x800a600000000000, 0, 1034
        VFRSQRT7_CASE 0x7fd8be2f3e5d8053, 0, 0x1ff9c00000000000, 0, 1036
        VFREC7_CASE 0x7fe8be2f3e5d8053, 0, 0x0005300000000000, 0, 1038
        VFRSQRT7_CASE 0x7fe8be2f3e5d8053, 0, 0x1ff2400000000000, 0, 1040
        VFREC7_CASE 0xbff903b09f04b77c, 0, 0xbfe4600000000000, 0, 1042
        VFRSQRT7_CASE 0x3ff903b09f04b77c, 0, 0x3fe9800000000000, 0, 1044
        VFREC7_CASE 0xc00903b09f04b77c, 0, 0xbfd4600000000000, 0, 1046
        VFRSQRT7_CASE 0x400903b09f04b77c, 0, 0x3fe2000000000000, 0, 1048
        VFREC7_CASE 0x801903b09f04b77c, 0, 0xffc4600000000000, 0, 1050
        VFRSQRT7_CASE 0x001903b09f04b77c, 0, 0x5fd9800000000000, 0, 1052
        VFREC7_CASE 0x002903b09f04b77c, 0, 0x7fb4600000000000, 0, 1054
        VFRSQRT7_CASE 0x002903b09f04b77c, 0, 0x5fd2000000000000, 0, 1056
        VFREC7_CASE 0x7fd903b09f04b77c, 0, 0x000a300000000000, 0, 1058
        VFRSQRT7_CASE 0x7fd903b09f04b77c, 0, 0x1ff9800000000000, 0, 1060
        VFREC7_CASE 0x7fe903b09f04b77c, 0, 0x0005180000000000, 0, 1062
        VFRSQRT7_CASE 0x7fe903b09f04b77c, 0, 0x1ff2000000000000, 0, 1064
        VFREC7_CASE 0xbff96d45af6a7944, 0, 0xbfe4200000000000, 0, 1066
        VFRSQRT7_CASE 0x3ff96d45af6a7944, 0, 0x3fe9600000000000, 0, 1068
        VFREC7_CASE 0xc0096d45af6a7944, 0, 0xbfd4200000000000, 0, 1070
        VFRSQRT7_CASE 0x40096d45af6a7944, 0, 0x3fe2000000000000, 0, 1072
        VFREC7_CASE 0x00196d45af6a7944, 0, 0x7fc4200000000000, 0, 1074
        VFRSQRT7_CASE 0x00196d45af6a7944, 0, 0x5fd9600000000000, 0, 1076
        VFREC7_CASE 0x80296d45af6a7944, 0, 0xffb4200000000000, 0, 1078
        VFRSQRT7_CASE 0x00296d45af6a7944, 0, 0x5fd2000000000000, 0, 1080
        VFREC7_CASE 0x7fd96d45af6a7944, 0, 0x000a100000000000, 0, 1082
        VFRSQRT7_CASE 0x7fd96d45af6a7944, 0, 0x1ff9600000000000, 0, 1084
        VFREC7_CASE 0x7fe96d45af6a7944, 0, 0x0005080000000000, 0, 1086
        VFRSQRT7_CASE 0x7fe96d45af6a7944, 0, 0x1ff2000000000000, 0, 1088
        VFREC7_CASE 0xbff9d26b4b58a170, 0, 0xbfe3e00000000000, 0, 1090
        VFRSQRT7_CASE 0x3ff9d26b4b58a170, 0, 0x3fe9200000000000, 0, 1092
        VFREC7_CASE 0x4009d26b4b58a170, 0, 0x3fd3e00000000000, 0, 1094
        VFRSQRT7_CASE 0x4009d26b4b58a170, 0, 0x3fe1c00000000000, 0, 1096
        VFREC7_CASE 0x0019d26b4b58a170, 0, 0x7fc3e00000000000, 0, 1098
        VFRSQRT7_CASE 0x0019d26b4b58a170, 0, 0x5fd9200000000000, 0, 1100
        VFREC7_CASE 0x0029d26b4b58a170, 0, 0x7fb3e00000000000, 0, 1102
        VFRSQRT7_CASE 0x0029d26b4b58a170, 0, 0x5fd1c00000000000, 0, 1104
        VFREC7_CASE 0xffd9d26b4b58a170, 0, 0x8009f00000000000, 0, 1106
        VFRSQRT7_CASE 0x7fd9d26b4b58a170, 0, 0x1ff9200000000000, 0, 1108
        VFREC7_CASE 0x7fe9d26b4b58a170, 0, 0x0004f80000000000, 0, 1110
        VFRSQRT7_CASE 0x7fe9d26b4b58a170, 0, 0x1ff1c00000000000, 0, 1112
        VFREC7_CASE 0x3ffa21af6f52ffc7, 0, 0x3fe3800000000000, 0, 1114
        VFRSQRT7_CASE 0x3ffa21af6f52ffc7, 0, 0x3fe9000000000000, 0, 1116
        VFREC7_CASE 0x400a21af6f52ffc7, 0, 0x3fd3800000000000, 0, 1118
        VFRSQRT7_CASE 0x400a21af6f52ffc7, 0, 0x3fe1c00000000000, 0, 1120
        VFREC7_CASE 0x001a21af6f52ffc7, 0, 0x7fc3800000000000, 0, 1122
        VFRSQRT7_CASE 0x001a21af6f52ffc7, 0, 0x5fd9000000000000, 0, 1124
        VFREC7_CASE 0x802a21af6f52ffc7, 0, 0xffb3800000000000, 0, 1126
        VFRSQRT7_CASE 0x002a21af6f52ffc7, 0, 0x5fd1c00000000000, 0, 1128
        VFREC7_CASE 0xffda21af6f52ffc7, 0, 0x8009c00000000000, 0, 1130
        VFRSQRT7_CASE 0x7fda21af6f52ffc7, 0, 0x1ff9000000000000, 0, 1132
        VFREC7_CASE 0x7fea21af6f52ffc7, 0, 0x0004e00000000000, 0, 1134
        VFRSQRT7_CASE 0x7fea21af6f52ffc7, 0, 0x1ff1c00000000000, 0, 1136
        VFREC7_CASE 0x3ffa8a65a87da6d3, 0, 0x3fe3400000000000, 0, 1138
        VFRSQRT7_CASE 0x3ffa8a65a87da6d3, 0, 0x3fe8c00000000000, 0, 1140
        VFREC7_CASE 0x400a8a65a87da6d3, 0, 0x3fd3400000000000, 0, 1142
        VFRSQRT7_CASE 0x400a8a65a87da6d3, 0, 0x3fe1800000000000, 0, 1144
        VFREC7_CASE 0x001a8a65a87da6d3, 0, 0x7fc3400000000000, 0, 1146
        VFRSQRT7_CASE 0x001a8a65a87da6d3, 0, 0x5fd8c00000000000, 0, 1148
        VFREC7_CASE 0x002a8a65a87da6d3, 0, 0x7fb3400000000000, 0, 1150
        VFRSQRT7_CASE 0x002a8a65a87da6d3, 0, 0x5fd1800000000000, 0, 1152
        VFREC7_CASE 0x7fda8a65a87da6d3, 0, 0x0009a00000000000, 0, 1154
        VFRSQRT7_CASE 0x7fda8a65a87da6d3, 0, 0x1ff8c00000000000, 0, 1156
        VFREC7_CASE 0xffea8a65a87da6d3, 0, 0x8004d00000000000, 0, 1158
        VFRSQRT7_CASE 0x7fea8a65a87da6d3, 0, 0x1ff1800000000000, 0, 1160
        VFREC7_CASE 0xbffaeceb788a82ab, 0, 0xbfe3000000000000, 0, 1162
        VFRSQRT7_CASE 0x3ffaeceb788a82ab, 0, 0x3fe8c00000000000, 0, 1164
        VFREC7_CASE 0xc00aeceb788a82ab, 0, 0xbfd3000000000000, 0, 1166
        VFRSQRT7_CASE 0x400aeceb788a82ab, 0, 0x3fe1800000000000, 0, 1168
        VFREC7_CASE 0x801aeceb788a82ab, 0, 0xffc3000000000000, 0, 1170
        VFRSQRT7_CASE 0x001aeceb788a82ab, 0, 0x5fd8c00000000000, 0, 1172
        VFREC7_CASE 0x002aeceb788a82ab, 0, 0x7fb3000000000000, 0, 1174
        VFRSQRT7_CASE 0x002aeceb788a82ab, 0, 0x5fd1800000000000, 0, 1176
        VFREC7_CASE 0x7fdaeceb788a82ab, 0, 0x0009800000000000, 0, 1178
        VFRSQRT7_CASE 0x7fdaeceb788a82ab, 0, 0x1ff8c00000000000, 0, 1180
        VFREC7_CASE 0x7feaeceb788a82ab, 0, 0x0004c00000000000, 0, 1182
        VFRSQRT7_CASE 0x7feaeceb788a82ab, 0, 0x1ff1800000000000, 0, 1184
        VFREC7_CASE 0xbffb4f31f0aa6af0, 0, 0xbfe2c00000000000, 0, 1186
        VFRSQRT7_CASE 0x3ffb4f31f0aa6af0, 0, 0x3fe8800000000000, 0, 1188
        VFREC7_CASE 0x400b4f31f0aa6af0, 0, 0x3fd2c00000000000, 0, 1190
        VFRSQRT7_CASE 0x400b4f31f0aa6af0, 0, 0x3fe1400000000000, 0, 1192
        VFREC7_CASE 0x001b4f31f0aa6af0, 0, 0x7fc2c00000000000, 0, 1194
        VFRSQRT7_CASE 0x001b4f31f0aa6af0, 0, 0x5fd8800000000000, 0, 1196
        VFREC7_CASE 0x802b4f31f0aa6af0, 0, 0xffb2c00000000000, 0, 1198
        VFRSQRT7_CASE 0x002b4f31f0aa6af0, 0, 0x5fd1400000000000, 0, 1200
        VFREC7_CASE 0x7fdb4f31f0aa6af0, 0, 0x0009600000000000, 0, 1202
        VFRSQRT7_CASE 0x7fdb4f31f0aa6af0, 0, 0x1ff8800000000000, 0, 1204
        VFREC7_CASE 0xffeb4f31f0aa6af0, 0, 0x8004b00000000000, 0, 1206
        VFRSQRT7_CASE 0x7feb4f31f0aa6af0, 0, 0x1ff1400000000000, 0, 1208
        VFREC7_CASE 0xbffbba1f3beb1ee1, 0, 0xbfe2800000000000, 0, 1210
        VFRSQRT7_CASE 0x3ffbba1f3beb1ee1, 0, 0x3fe8600000000000, 0, 1212
        VFREC7_CASE 0x400bba1f3beb1ee1, 0, 0x3fd2800000000000, 0, 1214
        VFRSQRT7_CASE 0x400bba1f3beb1ee1, 0, 0x3fe1400000000000, 0, 1216
        VFREC7_CASE 0x001bba1f3beb1ee1, 0, 0x7fc2800000000000, 0, 1218
        VFRSQRT7_CASE 0x001bba1f3beb1ee1, 0, 0x5fd8600000000000, 0, 1220
        VFREC7_CASE 0x802bba1f3beb1ee1, 0, 0xffb2800000000000, 0, 1222
        VFRSQRT7_CASE 0x002bba1f3beb1ee1, 0, 0x5fd1400000000000, 0, 1224
        VFREC7_CASE 0xffdbba1f3beb1ee1, 0, 0x8009400000000000, 0, 1226
        VFRSQRT7_CASE 0x7fdbba1f3beb1ee1, 0, 0x1ff8600000000000, 0, 1228
        VFREC7_CASE 0xffebba1f3beb1ee1, 0, 0x8004a00000000000, 0, 1230
        VFRSQRT7_CASE 0x7febba1f3beb1ee1, 0, 0x1ff1400000000000, 0, 1232
        VFREC7_CASE 0x3ffc0adfa702d39e, 0, 0x3fe2400000000000, 0, 1234
        VFRSQRT7_CASE 0x3ffc0adfa702d39e, 0, 0x3fe8200000000000, 0, 1236
        VFREC7_CASE 0x400c0adfa702d39e, 0, 0x3fd2400000000000, 0, 1238
        VFRSQRT7_CASE 0x400c0adfa702d39e, 0, 0x3fe1200000000000, 0, 1240
        VFREC7_CASE 0x001c0adfa702d39e, 0, 0x7fc2400000000000, 0, 1242
        VFRSQRT7_CASE 0x001c0adfa702d39e, 0, 0x5fd8200000000000, 0, 1244
        VFREC7_CASE 0x802c0adfa702d39e, 0, 0xffb2400000000000, 0, 1246
        VFRSQRT7_CASE 0x002c0adfa702d39e, 0, 0x5fd1200000000000, 0, 1248
        VFREC7_CASE 0xffdc0adfa702d39e, 0, 0x8009200000000000, 0, 1250
        VFRSQRT7_CASE 0x7fdc0adfa702d39e, 0, 0x1ff8200000000000, 0, 1252
        VFREC7_CASE 0x7fec0adfa702d39e, 0, 0x0004900000000000, 0, 1254
        VFRSQRT7_CASE 0x7fec0adfa702d39e, 0, 0x1ff1200000000000, 0, 1256
        VFREC7_CASE 0xbffc742e0d8d5288, 0, 0xbfe2000000000000, 0, 1258
        VFRSQRT7_CASE 0x3ffc742e0d8d5288, 0, 0x3fe8000000000000, 0, 1260
        VFREC7_CASE 0xc00c742e0d8d5288, 0, 0xbfd2000000000000, 0, 1262
        VFRSQRT7_CASE 0x400c742e0d8d5288, 0, 0x3fe1000000000000, 0, 1264
        VFREC7_CASE 0x801c742e0d8d5288, 0, 0xffc2000000000000, 0, 1266
        VFRSQRT7_CASE 0x001c742e0d8d5288, 0, 0x5fd8000000000000, 0, 1268
        VFREC7_CASE 0x802c742e0d8d5288, 0, 0xffb2000000000000, 0, 1270
        VFRSQRT7_CASE 0x002c742e0d8d5288, 0, 0x5fd1000000000000, 0, 1272
        VFREC7_CASE 0x7fdc742e0d8d5288, 0, 0x0009000000000000, 0, 1274
        VFRSQRT7_CASE 0x7fdc742e0d8d5288, 0, 0x1ff8000000000000, 0, 1276
        VFREC7_CASE 0xffec742e0d8d5288, 0, 0x8004800000000000, 0, 1278
        VFRSQRT7_CASE 0x7fec742e0d8d5288, 0, 0x1ff1000000000000, 0, 1280
        VFREC7_CASE 0x3ffcc1bd4fe26eff, 0, 0x3fe1c00000000000, 0, 1282
        VFRSQRT7_CASE 0x3ffcc1bd4fe26eff, 0, 0x3fe7e00000000000, 0, 1284
        VFREC7_CASE 0xc00cc1bd4fe26eff, 0, 0xbfd1c00000000000, 0, 1286
        VFRSQRT7_CASE 0x400cc1bd4fe26eff, 0, 0x3fe0e00000000000, 0, 1288
        VFREC7_CASE 0x001cc1bd4fe26eff, 0, 0x7fc1c00000000000, 0, 1290
        VFRSQRT7_CASE 0x001cc1bd4fe26eff, 0, 0x5fd7e00000000000, 0, 1292
        VFREC7_CASE 0x002cc1bd4fe26eff, 0, 0x7fb1c00000000000, 0, 1294
        VFRSQRT7_CASE 0x002cc1bd4fe26eff, 0, 0x5fd0e00000000000, 0, 1296
        VFREC7_CASE 0x7fdcc1bd4fe26eff, 0, 0x0008e00000000000, 0, 1298
        VFRSQRT7_CASE 0x7fdcc1bd4fe26eff, 0, 0x1ff7e00000000000, 0, 1300
        VFREC7_CASE 0x7fecc1bd4fe26eff, 0, 0x0004700000000000, 0, 1302
        VFRSQRT7_CASE 0x7fecc1bd4fe26eff, 0, 0x1ff0e00000000000, 0, 1304
        VFREC7_CASE 0xbffd261a1dfa8866, 0, 0xbfe1800000000000, 0, 1306
        VFRSQRT7_CASE 0x3ffd261a1dfa8866, 0, 0x3fe7c00000000000, 0, 1308
        VFREC7_CASE 0xc00d261a1dfa8866, 0, 0xbfd1800000000000, 0, 1310
        VFRSQRT7_CASE 0x400d261a1dfa8866, 0, 0x3fe0c00000000000, 0, 1312
        VFREC7_CASE 0x801d261a1dfa8866, 0, 0xffc1800000000000, 0, 1314
        VFRSQRT7_CASE 0x001d261a1dfa8866, 0, 0x5fd7c00000000000, 0, 1316
        VFREC7_CASE 0x002d261a1dfa8866, 0, 0x7fb1800000000000, 0, 1318
        VFRSQRT7_CASE 0x002d261a1dfa8866, 0, 0x5fd0c00000000000, 0, 1320
        VFREC7_CASE 0xffdd261a1dfa8866, 0, 0x8008c00000000000, 0, 1322
        VFRSQRT7_CASE 0x7fdd261a1dfa8866, 0, 0x1ff7c00000000000, 0, 1324
        VFREC7_CASE 0x7fed261a1dfa8866, 0, 0x0004600000000000, 0, 1326
        VFRSQRT7_CASE 0x7fed261a1dfa8866, 0, 0x1ff0c00000000000, 0, 1328
        VFREC7_CASE 0x3ffd99811b6da566, 0, 0x3fe1600000000000, 0, 1330
        VFRSQRT7_CASE 0x3ffd99811b6da566, 0, 0x3fe7800000000000, 0, 1332
        VFREC7_CASE 0x400d99811b6da566, 0, 0x3fd1600000000000, 0, 1334
        VFRSQRT7_CASE 0x400d99811b6da566, 0, 0x3fe0a00000000000, 0, 1336
        VFREC7_CASE 0x801d99811b6da566, 0, 0xffc1600000000000, 0, 1338
        VFRSQRT7_CASE 0x001d99811b6da566, 0, 0x5fd7800000000000, 0, 1340
        VFREC7_CASE 0x002d99811b6da566, 0, 0x7fb1600000000000, 0, 1342
        VFRSQRT7_CASE 0x002d99811b6da566, 0, 0x5fd0a00000000000, 0, 1344
        VFREC7_CASE 0x7fdd99811b6da566, 0, 0x0008b00000000000, 0, 1346
        VFRSQRT7_CASE 0x7fdd99811b6da566, 0, 0x1ff7800000000000, 0, 1348
        VFREC7_CASE 0x7fed99811b6da566, 0, 0x0004580000000000, 0, 1350
        VFRSQRT7_CASE 0x7fed99811b6da566, 0, 0x1ff0a00000000000, 0, 1352
        VFREC7_CASE 0xbffde60a5ead1a42, 0, 0xbfe1200000000000, 0, 1354
        VFRSQRT7_CASE 0x3ffde60a5ead1a42, 0, 0x3fe7600000000000, 0, 1356
        VFREC7_CASE 0xc00de60a5ead1a42, 0, 0xbfd1200000000000, 0, 1358
        VFRSQRT7_CASE 0x400de60a5ead1a42, 0, 0x3fe0800000000000, 0, 1360
        VFREC7_CASE 0x001de60a5ead1a42, 0, 0x7fc1200000000000, 0, 1362
        VFRSQRT7_CASE 0x001de60a5ead1a42, 0, 0x5fd7600000000000, 0, 1364
        VFREC7_CASE 0x002de60a5ead1a42, 0, 0x7fb1200000000000, 0, 1366
        VFRSQRT7_CASE 0x002de60a5ead1a42, 0, 0x5fd0800000000000, 0, 1368
        VFREC7_CASE 0x7fdde60a5ead1a42, 0, 0x0008900000000000, 0, 1370
        VFRSQRT7_CASE 0x7fdde60a5ead1a42, 0, 0x1ff7600000000000, 0, 1372
        VFREC7_CASE 0xffede60a5ead1a42, 0, 0x8004480000000000, 0, 1374
        VFRSQRT7_CASE 0x7fede60a5ead1a42, 0, 0x1ff0800000000000, 0, 1376
        VFREC7_CASE 0x3ffe4800a32ebe74, 0, 0x3fe0e00000000000, 0, 1378
        VFRSQRT7_CASE 0x3ffe4800a32ebe74, 0, 0x3fe7400000000000, 0, 1380
        VFREC7_CASE 0xc00e4800a32ebe74, 0, 0xbfd0e00000000000, 0, 1382
        VFRSQRT7_CASE 0x400e4800a32ebe74, 0, 0x3fe0600000000000, 0, 1384
        VFREC7_CASE 0x001e4800a32ebe74, 0, 0x7fc0e00000000000, 0, 1386
        VFRSQRT7_CASE 0x001e4800a32ebe74, 0, 0x5fd7400000000000, 0, 1388
        VFREC7_CASE 0x002e4800a32ebe74, 0, 0x7fb0e00000000000, 0, 1390
        VFRSQRT7_CASE 0x002e4800a32ebe74, 0, 0x5fd0600000000000, 0, 1392
        VFREC7_CASE 0x7fde4800a32ebe74, 0, 0x0008700000000000, 0, 1394
        VFRSQRT7_CASE 0x7fde4800a32ebe74, 0, 0x1ff7400000000000, 0, 1396
        VFREC7_CASE 0x7fee4800a32ebe74, 0, 0x0004380000000000, 0, 1398
        VFRSQRT7_CASE 0x7fee4800a32ebe74, 0, 0x1ff0600000000000, 0, 1400
        VFREC7_CASE 0xbffea6b44c77639b, 0, 0xbfe0a00000000000, 0, 1402
        VFRSQRT7_CASE 0x3ffea6b44c77639b, 0, 0x3fe7200000000000, 0, 1404
        VFREC7_CASE 0x400ea6b44c77639b, 0, 0x3fd0a00000000000, 0, 1406
        VFRSQRT7_CASE 0x400ea6b44c77639b, 0, 0x3fe0600000000000, 0, 1408
        VFREC7_CASE 0x801ea6b44c77639b, 0, 0xffc0a00000000000, 0, 1410
        VFRSQRT7_CASE 0x001ea6b44c77639b, 0, 0x5fd7200000000000, 0, 1412
        VFREC7_CASE 0x002ea6b44c77639b, 0, 0x7fb0a00000000000, 0, 1414
        VFRSQRT7_CASE 0x002ea6b44c77639b, 0, 0x5fd0600000000000, 0, 1416
        VFREC7_CASE 0xffdea6b44c77639b, 0, 0x8008500000000000, 0, 1418
        VFRSQRT7_CASE 0x7fdea6b44c77639b, 0, 0x1ff7200000000000, 0, 1420
        VFREC7_CASE 0xffeea6b44c77639b, 0, 0x8004280000000000, 0, 1422
        VFRSQRT7_CASE 0x7feea6b44c77639b, 0, 0x1ff0600000000000, 0, 1424
        VFREC7_CASE 0x3fff1200fafca1eb, 0, 0x3fe0800000000000, 0, 1426
        VFRSQRT7_CASE 0x3fff1200fafca1eb, 0, 0x3fe7000000000000, 0, 1428
        VFREC7_CASE 0xc00f1200fafca1eb, 0, 0xbfd0800000000000, 0, 1430
        VFRSQRT7_CASE 0x400f1200fafca1eb, 0, 0x3fe0400000000000, 0, 1432
        VFREC7_CASE 0x001f1200fafca1eb, 0, 0x7fc0800000000000, 0, 1434
        VFRSQRT7_CASE 0x001f1200fafca1eb, 0, 0x5fd7000000000000, 0, 1436
        VFREC7_CASE 0x002f1200fafca1eb, 0, 0x7fb0800000000000, 0, 1438
        VFRSQRT7_CASE 0x002f1200fafca1eb, 0, 0x5fd0400000000000, 0, 1440
        VFREC7_CASE 0xffdf1200fafca1eb, 0, 0x8008400000000000, 0, 1442
        VFRSQRT7_CASE 0x7fdf1200fafca1eb, 0, 0x1ff7000000000000, 0, 1444
        VFREC7_CASE 0xffef1200fafca1eb, 0, 0x8004200000000000, 0, 1446
        VFRSQRT7_CASE 0x7fef1200fafca1eb, 0, 0x1ff0400000000000, 0, 1448
        VFREC7_CASE 0xbfff634ecc4be57c, 0, 0xbfe0400000000000, 0, 1450
        VFRSQRT7_CASE 0x3fff634ecc4be57c, 0, 0x3fe6e00000000000, 0, 1452
        VFREC7_CASE 0xc00f634ecc4be57c, 0, 0xbfd0400000000000, 0, 1454
        VFRSQRT7_CASE 0x400f634ecc4be57c, 0, 0x3fe0200000000000, 0, 1456
        VFREC7_CASE 0x001f634ecc4be57c, 0, 0x7fc0400000000000, 0, 1458
        VFRSQRT7_CASE 0x001f634ecc4be57c, 0, 0x5fd6e00000000000, 0, 1460
        VFREC7_CASE 0x002f634ecc4be57c, 0, 0x7fb0400000000000, 0, 1462
        VFRSQRT7_CASE 0x002f634ecc4be57c, 0, 0x5fd0200000000000, 0, 1464
        VFREC7_CASE 0x7fdf634ecc4be57c, 0, 0x0008200000000000, 0, 1466
        VFRSQRT7_CASE 0x7fdf634ecc4be57c, 0, 0x1ff6e00000000000, 0, 1468
        VFREC7_CASE 0x7fef634ecc4be57c, 0, 0x0004100000000000, 0, 1470
        VFRSQRT7_CASE 0x7fef634ecc4be57c, 0, 0x1ff0200000000000, 0, 1472
        VFREC7_CASE 0xbfffdfcc467c0edc, 0, 0xbfe0200000000000, 0, 1474
        VFRSQRT7_CASE 0x3fffdfcc467c0edc, 0, 0x3fe6a00000000000, 0, 1476
        VFREC7_CASE 0xc00fdfcc467c0edc, 0, 0xbfd0200000000000, 0, 1478
        VFRSQRT7_CASE 0x400fdfcc467c0edc, 0, 0x3fe0000000000000, 0, 1480
        VFREC7_CASE 0x801fdfcc467c0edc, 0, 0xffc0200000000000, 0, 1482
        VFRSQRT7_CASE 0x001fdfcc467c0edc, 0, 0x5fd6a00000000000, 0, 1484
        VFREC7_CASE 0x802fdfcc467c0edc, 0, 0xffb0200000000000, 0, 1486
        VFRSQRT7_CASE 0x002fdfcc467c0edc, 0, 0x5fd0000000000000, 0, 1488
        VFREC7_CASE 0x7fdfdfcc467c0edc, 0, 0x0008100000000000, 0, 1490
        VFRSQRT7_CASE 0x7fdfdfcc467c0edc, 0, 0x1ff6a00000000000, 0, 1492
        VFREC7_CASE 0xffefdfcc467c0edc, 0, 0x8004080000000000, 0, 1494
        VFRSQRT7_CASE 0x7fefdfcc467c0edc, 0, 0x1ff0000000000000, 0, 1496
        VFRSQRT7_CASE 0x00005466a89e6424, 0, 0x600be00000000000, 0, 1498
        VFREC7_CASE 0x00082a33544f3212, 0, 0x7fdf600000000000, 0, 1500
        VFRSQRT7_CASE 0x00014453bc38c3aa, 0, 0x5ffc600000000000, 0, 1502
        VFREC7_CASE 0x0008a229de1c61d5, 0, 0x7fdda00000000000, 0, 1504
        VFRSQRT7_CASE 0x00026888495f4fd5, 0, 0x5ff4800000000000, 0, 1506
        VFREC7_CASE 0x0009344424afa7ea, 0, 0x7fdbc00000000000, 0, 1508
        VFRSQRT7_CASE 0x000368e11b3cde77, 0, 0x5ff1400000000000, 0, 1510
        VFREC7_CASE 0x0009b4708d9e6f3b, 0, 0x7fda600000000000, 0, 1512
        VFRSQRT7_CASE 0x000475cccfa58d19, 0, 0x5fee400000000000, 0, 1514
        VFREC7_CASE 0x000a3ae667d2c68c, 0, 0x7fd9000000000000, 0, 1516
        VFRSQRT7_CASE 0x000555aeb536b0e5, 0, 0x5feba00000000000, 0, 1518
        VFREC7_CASE 0x000aaad75a9b5872, 0, 0x7fd8000000000000, 0, 1520
        VFRSQRT7_CASE 0x00066f07cea3117a, 0, 0x5fe9400000000000, 0, 1522
        VFREC7_CASE 0x000b3783e75188bd, 0, 0x7fd6e00000000000, 0, 1524
        VFRSQRT7_CASE 0x00075afdbe247c85, 0, 0x5fe7a00000000000, 0, 1526
        VFREC7_CASE 0x000bad7edf123e42, 0, 0x7fd6000000000000, 0, 1528
        VFRSQRT7_CASE 0x000847e55d8d2130, 0, 0x5fe6400000000000, 0, 1530
        VFREC7_CASE 0x000c23f2aec69098, 0, 0x7fd5000000000000, 0, 1532
        VFRSQRT7_CASE 0x00096bd0a788d106, 0, 0x5fe4e00000000000, 0, 1534
        VFREC7_CASE 0x000cb5e853c46883, 0, 0x7fd4200000000000, 0, 1536
        VFRSQRT7_CASE 0x000a52765de7c46b, 0, 0x5fe3e00000000000, 0, 1538
        VFREC7_CASE 0x000d293b2ef3e235, 0, 0x7fd3800000000000, 0, 1540
        VFRSQRT7_CASE 0x000b763ae74e3258, 0, 0x5fe2e00000000000, 0, 1542
        VFREC7_CASE 0x000dbb1d73a7192c, 0, 0x7fd2a00000000000, 0, 1544
        VFRSQRT7_CASE 0x000c67991fb76422, 0, 0x5fe2200000000000, 0, 1546
        VFREC7_CASE 0x000e33cc8fdbb211, 0, 0x7fd2000000000000, 0, 1548
        VFRSQRT7_CASE 0x000d6266b253391a, 0, 0x5fe1800000000000, 0, 1550
        VFREC7_CASE 0x000eb13359299c8d, 0, 0x7fd1600000000000, 0, 1552
        VFRSQRT7_CASE 0x000e487058aed4a0, 0, 0x5fe0e00000000000, 0, 1554
        VFREC7_CASE 0x000f24382c576a50, 0, 0x7fd0e00000000000, 0, 1556
        VFRSQRT7_CASE 0x000f61c3e8dd029b, 0, 0x5fe0400000000000, 0, 1558
        VFREC7_CASE 0x000fb0e1f46e814d, 0, 0x7fd0400000000000, 0, 1560
        PASS
RVV_TEST_END
        .data
        .align  5
d0_v16: .dword 0x4018000000000000, 0xc020000000000000, 0x4024000000000000, 0x3fe0000000000000
        .align  5
d0_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004
        .align  5
d0_v24: .dword 0x4008000000000000, 0x4000000000000000, 0x4014000000000000, 0x3fd0000000000000
        .align  5
e0: .dword 0x4000000000000000, 0xc010000000000000, 0x4000000000000000, 0x4000000000000000
        .align  5
d1_v16: .dword 0x3ff0000000000000, 0x4000000000000000, 0x3ff0000000000000, 0x4024000000000000
        .align  5
d1_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004
        .align  5
d1_v24: .dword 0x4008000000000000, 0x4008000000000000, 0x401c000000000000, 0x4008000000000000
        .align  5
e1: .dword 0x3fd5555555555555, 0x3fe5555555555555, 0x3fc2492492492492, 0x400aaaaaaaaaaaab
        .align  5
d2_v16: .dword 0x3ff0000000000000, 0xbff0000000000000, 0x4000000000000000, 0x3fb999999999999a
        .align  5
d2_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004
        .align  5
d2_v24: .dword 0x4008000000000000, 0x4008000000000000, 0x4008000000000000, 0x401c000000000000
        .align  5
e2: .dword 0x3fd5555555555555, 0xbfd5555555555555, 0x3fe5555555555555, 0x3f8d41d41d41d41d
        .align  5
d3_v16: .dword 0x3ff0000000000000, 0xbff0000000000000, 0x4000000000000000, 0x3fb999999999999a
        .align  5
d3_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004
        .align  5
d3_v24: .dword 0x4008000000000000, 0x4008000000000000, 0x4008000000000000, 0x401c000000000000
        .align  5
e3: .dword 0x3fd5555555555555, 0xbfd5555555555556, 0x3fe5555555555555, 0x3f8d41d41d41d41d
        .align  5
d4_v16: .dword 0x3ff0000000000000, 0xbff0000000000000, 0x4000000000000000, 0x3fb999999999999a
        .align  5
d4_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004
        .align  5
d4_v24: .dword 0x4008000000000000, 0x4008000000000000, 0x4008000000000000, 0x401c000000000000
        .align  5
e4: .dword 0x3fd5555555555556, 0xbfd5555555555555, 0x3fe5555555555556, 0x3f8d41d41d41d41e
        .align  5
d5_v16: .dword 0x3ff0000000000000, 0xbff0000000000000, 0x4000000000000000, 0x3fb999999999999a
        .align  5
d5_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004
        .align  5
d5_v24: .dword 0x4008000000000000, 0x4008000000000000, 0x4008000000000000, 0x401c000000000000
        .align  5
e5: .dword 0x3fd5555555555555, 0xbfd5555555555555, 0x3fe5555555555555, 0x3f8d41d41d41d41e
        .align  5
d6_v16: .dword 0x3ff0000000000000, 0x0, 0x7ff0000000000000, 0x4014000000000000
        .align  5
d6_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004
        .align  5
d6_v24: .dword 0x0, 0x0, 0x7ff0000000000000, 0x4000000000000000
        .align  5
e6: .dword 0x7ff0000000000000, 0x7ff8000000000000, 0x7ff8000000000000, 0x4004000000000000
        .align  5
d7_v16: .dword 0xbff0000000000000, 0x4014000000000000, 0xc014000000000000, 0x7ff8000000001234
        .align  5
d7_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004
        .align  5
d7_v24: .dword 0x0, 0x7ff0000000000000, 0x7ff0000000000000, 0x4000000000000000
        .align  5
e7: .dword 0xfff0000000000000, 0x0, 0x8000000000000000, 0x7ff8000000000000
        .align  5
d8_v16: .dword 0x7ff0000000000001, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000
        .align  5
d8_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004
        .align  5
d8_v24: .dword 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000
        .align  5
e8: .dword 0x7ff8000000000000, 0x3fe0000000000000, 0x3fe0000000000000, 0x3fe0000000000000
        .align  5
d9_v16: .dword 0x7ff8000000000000, 0x3ff0000000000000, 0xfff0000000000000, 0x3ff0000000000000
        .align  5
d9_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004
        .align  5
d9_v24: .dword 0x4000000000000000, 0x7ff8000000001234, 0x4010000000000000, 0x4000000000000000
        .align  5
e9: .dword 0x7ff8000000000000, 0x7ff8000000000000, 0xfff0000000000000, 0x3fe0000000000000
        .align  5
d10_v16: .dword 0x3, 0x3ff0000000000000, 0xfffffffffffff, 0xfffffffffffff
        .align  5
d10_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004
        .align  5
d10_v24: .dword 0x4000000000000000, 0x7fe0000000000000, 0x3ff0000000000000, 0x4000000000000000
        .align  5
e10: .dword 0x2, 0x8000000000000, 0xfffffffffffff, 0x8000000000000
        .align  5
d11_v16: .dword 0x8000000000000, 0x4, 0x10, 0x3ff0000000000000
        .align  5
d11_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004
        .align  5
d11_v24: .dword 0x4000000000000000, 0x4010000000000000, 0x3ff0000000000000, 0x7fe0000000000000
        .align  5
e11: .dword 0x4000000000000, 0x1, 0x10, 0x8000000000000
        .align  5
d12_v16: .dword 0x7e37e43c8800759c, 0xfe37e43c8800759c, 0x3ff0000000000000, 0x3ff0000000000000
        .align  5
d12_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004
        .align  5
d12_v24: .dword 0x1a56e1fc2f8f359, 0x1a56e1fc2f8f359, 0x4000000000000000, 0x4000000000000000
        .align  5
e12: .dword 0x7ff0000000000000, 0xfff0000000000000, 0x3fe0000000000000, 0x3fe0000000000000
        .align  5
d13_v16: .dword 0x7e37e43c8800759c, 0xfe37e43c8800759c, 0x3ff0000000000000, 0x3ff0000000000000
        .align  5
d13_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004
        .align  5
d13_v24: .dword 0x1a56e1fc2f8f359, 0x1a56e1fc2f8f359, 0x4000000000000000, 0x4000000000000000
        .align  5
e13: .dword 0x7fefffffffffffff, 0xffefffffffffffff, 0x3fe0000000000000, 0x3fe0000000000000
        .align  5
d14_v16: .dword 0x1a56e1fc2f8f359, 0x81a56e1fc2f8f359, 0x3ff0000000000000, 0x3ff0000000000000
        .align  5
d14_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004
        .align  5
d14_v24: .dword 0x7e37e43c8800759c, 0x7e37e43c8800759c, 0x4000000000000000, 0x4000000000000000
        .align  5
e14: .dword 0x0, 0x8000000000000000, 0x3fe0000000000000, 0x3fe0000000000000
        .align  5
d15_v16: .dword 0x1a56e1fc2f8f359, 0x81a56e1fc2f8f359, 0x3ff0000000000000, 0x3ff0000000000000
        .align  5
d15_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004
        .align  5
d15_v24: .dword 0x7e37e43c8800759c, 0x7e37e43c8800759c, 0x4000000000000000, 0x4000000000000000
        .align  5
e15: .dword 0x1, 0x8000000000000000, 0x3fe0000000000000, 0x3fe0000000000000
        .align  5
d16_v16: .dword 0x4020000000000000, 0x4028000000000000, 0x3ff0000000000000, 0xbff0000000000000
        .align  5
d16_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004
        .align  5
e16: .dword 0x4000000000000000, 0x4008000000000000, 0x3fd0000000000000, 0xbfd0000000000000
        .align  5
d17_v16: .dword 0x3ff0000000000000, 0x4000000000000000, 0xbff0000000000000, 0x4014000000000000
        .align  5
d17_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004
        .align  5
e17: .dword 0x3fd5555555555555, 0x3fe5555555555555, 0xbfd5555555555556, 0x3ffaaaaaaaaaaaaa
        .align  5
d18_v16: .dword 0x3ff0000000000000, 0x0, 0xc000000000000000, 0x4014000000000000
        .align  5
d18_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004
        .align  5
e18: .dword 0x7ff0000000000000, 0x7ff8000000000000, 0xfff0000000000000, 0x7ff0000000000000
        .align  5
d19_v16: .dword 0x4008000000000000, 0x4010000000000000, 0x3fe0000000000000, 0xc018000000000000
        .align  5
d19_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004
        .align  5
e19: .dword 0x4010000000000000, 0x4008000000000000, 0x4038000000000000, 0xc000000000000000
        .align  5
d20_v16: .dword 0x4008000000000000, 0x401c000000000000, 0xc022000000000000, 0x4026000000000000
        .align  5
d20_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004
        .align  5
e20: .dword 0x3fd5555555555556, 0x3fc2492492492493, 0xbfbc71c71c71c71c, 0x3fb745d1745d1746
        .align  5
d21_v16: .dword 0x4008000000000000, 0x0, 0x3ff0000000000000, 0x4000000000000000
        .align  5
d21_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004
        .align  5
e21: .dword 0x4010000000000000, 0x7ff0000000000000, 0x4028000000000000, 0x4018000000000000
        .align  5
d22_v16: .dword 0x4022000000000000, 0x4010000000000000, 0x4002000000000000, 0x0
        .align  5
d22_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004
        .align  5
e22: .dword 0x4008000000000000, 0x4000000000000000, 0x3ff8000000000000, 0x0
        .align  5
d23_v16: .dword 0x4008000000000000, 0x4000000000000000, 0x4014000000000000, 0x3fb999999999999a
        .align  5
d23_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004
        .align  5
e23: .dword 0x3ffbb67ae8584caa, 0x3ff6a09e667f3bcd, 0x4001e3779b97f4a8, 0x3fd43d136248490f
        .align  5
d24_v16: .dword 0x4008000000000000, 0x4000000000000000, 0x4014000000000000, 0x3fb999999999999a
        .align  5
d24_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004
        .align  5
e24: .dword 0x3ffbb67ae8584caa, 0x3ff6a09e667f3bcc, 0x4001e3779b97f4a7, 0x3fd43d136248490f
        .align  5
d25_v16: .dword 0x4008000000000000, 0x4000000000000000, 0x4014000000000000, 0x3fb999999999999a
        .align  5
d25_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004
        .align  5
e25: .dword 0x3ffbb67ae8584cab, 0x3ff6a09e667f3bcd, 0x4001e3779b97f4a8, 0x3fd43d1362484910
        .align  5
d26_v16: .dword 0x4008000000000000, 0x4000000000000000, 0x4014000000000000, 0x3fb999999999999a
        .align  5
d26_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004
        .align  5
e26: .dword 0x3ffbb67ae8584caa, 0x3ff6a09e667f3bcc, 0x4001e3779b97f4a7, 0x3fd43d136248490f
        .align  5
d27_v16: .dword 0x4008000000000000, 0x4000000000000000, 0x4014000000000000, 0x3fb999999999999a
        .align  5
d27_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004
        .align  5
e27: .dword 0x3ffbb67ae8584caa, 0x3ff6a09e667f3bcd, 0x4001e3779b97f4a8, 0x3fd43d136248490f
        .align  5
d28_v16: .dword 0xbff0000000000000, 0x8000000000000000, 0x7ff0000000000000, 0x4010000000000000
        .align  5
d28_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004
        .align  5
e28: .dword 0x7ff8000000000000, 0x8000000000000000, 0x7ff0000000000000, 0x4000000000000000
        .align  5
d29_v16: .dword 0x7ff0000000000001, 0x7ff8000000001234, 0x4010000000000000, 0x4030000000000000
        .align  5
d29_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004
        .align  5
e29: .dword 0x7ff8000000000000, 0x7ff8000000000000, 0x4000000000000000, 0x4010000000000000
        .align  5
d30_v16: .dword 0xfff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000
        .align  5
d30_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004
        .align  5
e30: .dword 0x7ff8000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000
        .align  5
d31_v16: .dword 0x1, 0xfffffffffffff, 0x8000000000000, 0x12688b70e62b
        .align  5
d31_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004
        .align  5
e31: .dword 0x1e60000000000000, 0x1fffffffffffffff, 0x1ff6a09e667f3bcd, 0x1fc1297872d9cbae
        .align  5
d32_v16: .dword 0x1, 0xfffffffffffff, 0x4, 0x12688b70e62b
        .align  5
d32_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004
        .align  5
e32: .dword 0x1e60000000000000, 0x1fffffffffffffff, 0x1e70000000000000, 0x1fc1297872d9cbae
        .align  5
d33_v16: .dword 0x4000000000000000, 0x4010000000000000, 0x4018000000000000, 0x4020000000000000, 0x4024000000000000, 0x4028000000000000, 0x402c000000000000, 0x4030000000000000
        .align  5
d33_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004, 0xdeadbeef00000005, 0xdeadbeef00000006, 0xdeadbeef00000007, 0xdeadbeef00000008
        .align  5
d33_v24: .dword 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000
        .align  5
e33: .dword 0x3ff0000000000000, 0x4000000000000000, 0x4008000000000000, 0x4010000000000000, 0x4014000000000000, 0x4018000000000000, 0x401c000000000000, 0x4020000000000000
        .align  5
d34_v16: .dword 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000
        .align  5
d34_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004, 0xdeadbeef00000005, 0xdeadbeef00000006, 0xdeadbeef00000007, 0xdeadbeef00000008
        .align  5
d34_v24: .dword 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4008000000000000, 0x4000000000000000
        .align  5
e34: .dword 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3fe5555555555555, 0x3ff0000000000000
        .align  5
d35_v16: .dword 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000
        .align  5
d35_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004, 0xdeadbeef00000005, 0xdeadbeef00000006, 0xdeadbeef00000007, 0xdeadbeef00000008
        .align  5
d35_v24: .dword 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x0, 0x4000000000000000, 0x4000000000000000
        .align  5
e35: .dword 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x7ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000
        .align  5
d36_v16: .dword 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000
        .align  5
d36_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004, 0xdeadbeef00000005, 0xdeadbeef00000006, 0xdeadbeef00000007, 0xdeadbeef00000008
        .align  5
d36_v24: .dword 0x4008000000000000, 0x4008000000000000, 0x4008000000000000, 0x4008000000000000, 0x4008000000000000, 0x4008000000000000, 0x4008000000000000, 0x4008000000000000
        .align  5
e36: .dword 0x3fd5555555555555, 0x3fd5555555555555, 0x3fd5555555555555, 0x3fd5555555555555, 0x3fd5555555555555, 0x3fd5555555555555, 0x3fd5555555555555, 0x3fd5555555555555
        .align  5
d37_v16: .dword 0x3ff0000000000000, 0x4000000000000000, 0x4008000000000000, 0x4010000000000000, 0x4014000000000000, 0x4018000000000000, 0x401c000000000000, 0x4020000000000000
        .align  5
d37_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004, 0xdeadbeef00000005, 0xdeadbeef00000006, 0xdeadbeef00000007, 0xdeadbeef00000008
        .align  5
e37: .dword 0x3fe0000000000000, 0x3ff0000000000000, 0x3ff8000000000000, 0x4000000000000000, 0x4004000000000000, 0x4008000000000000, 0x400c000000000000, 0x4010000000000000
        .align  5
d38_v16: .dword 0x4008000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000
        .align  5
d38_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004, 0xdeadbeef00000005, 0xdeadbeef00000006, 0xdeadbeef00000007, 0xdeadbeef00000008
        .align  5
e38: .dword 0x4000000000000000, 0x4008000000000000, 0x4008000000000000, 0x4008000000000000, 0x4008000000000000, 0x4008000000000000, 0x4008000000000000, 0x4008000000000000
        .align  5
d39_v16: .dword 0x3ff0000000000000, 0x4010000000000000, 0x4022000000000000, 0x4030000000000000, 0x4039000000000000, 0x4042000000000000, 0x4048800000000000, 0x4050000000000000
        .align  5
d39_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004, 0xdeadbeef00000005, 0xdeadbeef00000006, 0xdeadbeef00000007, 0xdeadbeef00000008
        .align  5
e39: .dword 0x3ff0000000000000, 0x4000000000000000, 0x4008000000000000, 0x4010000000000000, 0x4014000000000000, 0x4018000000000000, 0x401c000000000000, 0x4020000000000000
        .align  5
d40_v16: .dword 0x4010000000000000, 0x4010000000000000, 0x4010000000000000, 0x4010000000000000, 0x4010000000000000, 0xc010000000000000, 0x4010000000000000, 0x4010000000000000
        .align  5
d40_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004, 0xdeadbeef00000005, 0xdeadbeef00000006, 0xdeadbeef00000007, 0xdeadbeef00000008
        .align  5
e40: .dword 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x7ff8000000000000, 0x4000000000000000, 0x4000000000000000
        .align  5
d41_v16: .dword 0x4008000000000000, 0x4008000000000000, 0x4008000000000000, 0x4008000000000000, 0x4008000000000000, 0x4008000000000000, 0x4008000000000000, 0x4008000000000000
        .align  5
d41_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004, 0xdeadbeef00000005, 0xdeadbeef00000006, 0xdeadbeef00000007, 0xdeadbeef00000008
        .align  5
e41: .dword 0x3ffbb67ae8584cab, 0x3ffbb67ae8584cab, 0x3ffbb67ae8584cab, 0x3ffbb67ae8584cab, 0x3ffbb67ae8584cab, 0x3ffbb67ae8584cab, 0x3ffbb67ae8584cab, 0x3ffbb67ae8584cab
        .align  5
d42_v16: .dword 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000
        .align  5
d42_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004, 0xdeadbeef00000005, 0xdeadbeef00000006, 0xdeadbeef00000007, 0xdeadbeef00000008
        .align  5
d42_v24: .dword 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x0, 0x0
        .align  5
e42: .dword 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0xdeadbeef00000007, 0xdeadbeef00000008
        .align  5
d43_v16: .dword 0x4010000000000000, 0x4010000000000000, 0x4010000000000000, 0x4010000000000000, 0x4010000000000000, 0xc010000000000000, 0xc010000000000000, 0xc010000000000000
        .align  5
d43_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004, 0xdeadbeef00000005, 0xdeadbeef00000006, 0xdeadbeef00000007, 0xdeadbeef00000008
        .align  5
e43: .dword 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0xdeadbeef00000006, 0xdeadbeef00000007, 0xdeadbeef00000008
        .align  5
d44_v16: .dword 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000
        .align  5
d44_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004
        .align  5
d44_v24: .dword 0x4000000000000000, 0x4000000000000000, 0x0, 0x0
        .align  5
e44: .dword 0x3ff0000000000000, 0x3ff0000000000000, 0xdeadbeef00000003, 0xdeadbeef00000004
        .align  5
d45_v16: .dword 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000
        .align  5
d45_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004
        .align  5
d45_v24: .dword 0x4010000000000000, 0x0, 0x0, 0x0
        .align  5
e45: .dword 0x3fd0000000000000, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004
        .align  5
d46_v16: .dword 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000
        .align  5
d46_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004
        .align  5
d46_v24: .dword 0x4000000000000000, 0x0, 0x4000000000000000, 0x4010000000000000
        .align  5
e46: .dword 0x3ff0000000000000, 0xdeadbeef00000002, 0x3ff0000000000000, 0x3fe0000000000000
        .align  5
d47_v16: .dword 0x4010000000000000, 0x4010000000000000, 0x4010000000000000, 0x4010000000000000, 0xc010000000000000, 0x4030000000000000, 0x4030000000000000, 0x4030000000000000
        .align  5
d47_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004, 0xdeadbeef00000005, 0xdeadbeef00000006, 0xdeadbeef00000007, 0xdeadbeef00000008
        .align  5
e47: .dword 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0xdeadbeef00000005, 0x4010000000000000, 0x4010000000000000, 0x4010000000000000
        .align  5
d48_v16: .dword 0x4000000000000000, 0x0, 0x4010000000000000, 0x4020000000000000
        .align  5
d48_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004
        .align  5
e48: .dword 0x4010000000000000, 0xdeadbeef00000002, 0x4000000000000000, 0x3ff0000000000000
        .align  5
d49_v16: .dword 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000
        .align  5
d49_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004
        .align  5
d49_v24: .dword 0x4008000000000000, 0x4008000000000000, 0x4008000000000000, 0x4008000000000000
        .align  5
e49: .dword 0x3fd5555555555555, 0x3fd5555555555555, 0x3fd5555555555555, 0x3fd5555555555555
        .align  5
d50_v16: .dword 0x4008000000000000, 0x4008000000000000, 0x4008000000000000, 0x4008000000000000
        .align  5
d50_v8: .dword 0xdeadbeef00000001, 0xdeadbeef00000002, 0xdeadbeef00000003, 0xdeadbeef00000004
        .align  5
e50: .dword 0x3ffbb67ae8584cab, 0x3ffbb67ae8584cab, 0x3ffbb67ae8584cab, 0x3ffbb67ae8584cab
        .align  5
obuf:   .fill 64, 8, 0
        .align  3
scal_16: .dword 0x4010000000000000
        .align  3
scal_17: .dword 0x4008000000000000
        .align  3
scal_18: .dword 0x0
        .align  3
scal_19: .dword 0x4028000000000000
        .align  3
scal_20: .dword 0x3ff0000000000000
        .align  3
scal_21: .dword 0x4028000000000000
        .align  3
scal_37: .dword 0x4000000000000000
        .align  3
scal_38: .dword 0x4018000000000000
        .align  3
scal_48: .dword 0x4020000000000000
