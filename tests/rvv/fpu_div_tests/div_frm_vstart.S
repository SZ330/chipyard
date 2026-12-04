/* #30 frm latched at instruction start for vfdiv/vfrdiv/vfsqrt; #34 vstart respected (dest + fflags)
 * by vdiv/vdivu/vrem/vremu/vfdiv/vfrdiv/vfsqrt/vfrec7/vfrsqrt7 (e8..e64).
 * #30 cases switch frm (csrwi) + issue another FP op right after the divide: the divide must use the frm
 * at issue.  #34 cases: prestart elements of vd stay untouched and raise no fflags (e.g. prestart 1/0 => no DZ).
 * Failure testnum = 2*case+1 (fflags), 2*case+2 (data).
 * Expected values derived by hand/IEEE model; integer #34 cases are Spike-checkable, FP vstart cases are not
 * (Spike traps illegal on vstart!=0 FP ops).  No trap is tolerated here: a trap => FAIL 0x7ff.
 */
/* Expected-value derivation for the #34 (vstart != 0) cases: Spike traps illegal-instruction on any
 * arithmetic op with vstart != 0, so values are hand-derived from RVV 1.0 semantics: prestart elements
 * (i < vstart) keep the original vd (0xa5.. patterns / the preloaded d*_v8 data), elements vstart <= i < vl
 * hold the vstart=0 result of the same operation (integer/IEEE results computed by hand; the e64/f32
 * fp cases coincide with Spike runs at vstart=0), tail elements (i >= vl) are undisturbed. fflags are
 * raised only by elements with vstart <= i < vl (and active in v0 when vm=0).
 * Signed vdiv/vrem are deliberately not used (known separate bug, out of scope here). */
#include "../common/rvv_test.h"

        .macro RESTORE_FRM
        csrwi frm, 0
        .endm

RVV_TEST_BEGIN
        /* case 0: #30 vfdiv.vv 1/3 frm=RDN, frm->RNE right after (fail 1=fflags, 2=data) */
        li      a3, 8
        vsetvli t0, a3, e32,m1,tu,mu
        la      a0, d0_v16
        vle32.v v16, (a0)
        la      a0, d0_v8
        vle32.v v8, (a0)
        la      a0, d0_v24
        vle32.v v24, (a0)
        li      a3, 4
        vsetvli t0, a3, e32,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 2
        vfdiv.vv v8, v16, v24
        csrwi   frm, 0
        vfadd.vv v20, v16, v16
        CHECK_CSR_EQ fflags, 0x1, 1
        li      a3, 8
        vsetvli t0, a3, e32,m1,tu,mu
        la      a5, obuf
        vse32.v v8, (a5)
        la      a1, obuf
        la      a2, e0
        CHECK_BUF_EQ_D a1, a2, 4, 2
        /* case 1: #30 vfdiv.vv 1/3 frm=RNE, frm->RDN right after (fail 3=fflags, 4=data) */
        li      a3, 8
        vsetvli t0, a3, e32,m1,tu,mu
        la      a0, d1_v16
        vle32.v v16, (a0)
        la      a0, d1_v8
        vle32.v v8, (a0)
        la      a0, d1_v24
        vle32.v v24, (a0)
        li      a3, 4
        vsetvli t0, a3, e32,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 0
        vfdiv.vv v8, v16, v24
        csrwi   frm, 2
        vfadd.vv v20, v16, v16
        CHECK_CSR_EQ fflags, 0x1, 3
        li      a3, 8
        vsetvli t0, a3, e32,m1,tu,mu
        la      a5, obuf
        vse32.v v8, (a5)
        la      a1, obuf
        la      a2, e1
        CHECK_BUF_EQ_D a1, a2, 4, 4
        /* case 2: #30 vfdiv.vv 1/3 frm=RTZ, frm->RUP right after (fail 5=fflags, 6=data) */
        li      a3, 8
        vsetvli t0, a3, e32,m1,tu,mu
        la      a0, d2_v16
        vle32.v v16, (a0)
        la      a0, d2_v8
        vle32.v v8, (a0)
        la      a0, d2_v24
        vle32.v v24, (a0)
        li      a3, 4
        vsetvli t0, a3, e32,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 1
        vfdiv.vv v8, v16, v24
        csrwi   frm, 3
        vfadd.vv v20, v16, v16
        CHECK_CSR_EQ fflags, 0x1, 5
        li      a3, 8
        vsetvli t0, a3, e32,m1,tu,mu
        la      a5, obuf
        vse32.v v8, (a5)
        la      a1, obuf
        la      a2, e2
        CHECK_BUF_EQ_D a1, a2, 4, 6
        /* case 3: #30 vfdiv.vv 1/3 frm=RUP, frm->RTZ right after (fail 7=fflags, 8=data) */
        li      a3, 8
        vsetvli t0, a3, e32,m1,tu,mu
        la      a0, d3_v16
        vle32.v v16, (a0)
        la      a0, d3_v8
        vle32.v v8, (a0)
        la      a0, d3_v24
        vle32.v v24, (a0)
        li      a3, 4
        vsetvli t0, a3, e32,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 3
        vfdiv.vv v8, v16, v24
        csrwi   frm, 1
        vfadd.vv v20, v16, v16
        CHECK_CSR_EQ fflags, 0x1, 7
        li      a3, 8
        vsetvli t0, a3, e32,m1,tu,mu
        la      a5, obuf
        vse32.v v8, (a5)
        la      a1, obuf
        la      a2, e3
        CHECK_BUF_EQ_D a1, a2, 4, 8
        /* case 4: #30 vfsqrt.v sqrt(3) frm=RUP, frm->RNE right after (fail 9=fflags, 10=data) */
        li      a3, 8
        vsetvli t0, a3, e32,m1,tu,mu
        la      a0, d4_v16
        vle32.v v16, (a0)
        la      a0, d4_v8
        vle32.v v8, (a0)
        li      a3, 4
        vsetvli t0, a3, e32,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 3
        vfsqrt.v v8, v16
        csrwi   frm, 0
        vfadd.vv v20, v16, v16
        CHECK_CSR_EQ fflags, 0x1, 9
        li      a3, 8
        vsetvli t0, a3, e32,m1,tu,mu
        la      a5, obuf
        vse32.v v8, (a5)
        la      a1, obuf
        la      a2, e4
        CHECK_BUF_EQ_D a1, a2, 4, 10
        /* case 5: #30 vfsqrt.v sqrt(3) frm=RNE, frm->RUP right after (fail 11=fflags, 12=data) */
        li      a3, 8
        vsetvli t0, a3, e32,m1,tu,mu
        la      a0, d5_v16
        vle32.v v16, (a0)
        la      a0, d5_v8
        vle32.v v8, (a0)
        li      a3, 4
        vsetvli t0, a3, e32,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 0
        vfsqrt.v v8, v16
        csrwi   frm, 3
        vfadd.vv v20, v16, v16
        CHECK_CSR_EQ fflags, 0x1, 11
        li      a3, 8
        vsetvli t0, a3, e32,m1,tu,mu
        la      a5, obuf
        vse32.v v8, (a5)
        la      a1, obuf
        la      a2, e5
        CHECK_BUF_EQ_D a1, a2, 4, 12
        /* case 6: #30 vfsqrt.v sqrt(3) frm=RDN, frm->RUP right after (fail 13=fflags, 14=data) */
        li      a3, 8
        vsetvli t0, a3, e32,m1,tu,mu
        la      a0, d6_v16
        vle32.v v16, (a0)
        la      a0, d6_v8
        vle32.v v8, (a0)
        li      a3, 4
        vsetvli t0, a3, e32,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 2
        vfsqrt.v v8, v16
        csrwi   frm, 3
        vfadd.vv v20, v16, v16
        CHECK_CSR_EQ fflags, 0x1, 13
        li      a3, 8
        vsetvli t0, a3, e32,m1,tu,mu
        la      a5, obuf
        vse32.v v8, (a5)
        la      a1, obuf
        la      a2, e6
        CHECK_BUF_EQ_D a1, a2, 4, 14
        /* case 7: #30 vfdiv.vf 1/3 frm=RDN, frm->RNE right after (fail 15=fflags, 16=data) */
        li      a3, 8
        vsetvli t0, a3, e32,m1,tu,mu
        la      a0, d7_v16
        vle32.v v16, (a0)
        la      a0, d7_v8
        vle32.v v8, (a0)
        li      a3, 4
        vsetvli t0, a3, e32,m1,tu,mu
        la a0, scal_7
        flw fa0, 0(a0)
        csrwi   fflags, 0
        csrwi   frm, 2
        vfdiv.vf v8, v16, fa0
        csrwi   frm, 0
        vfadd.vv v20, v16, v16
        CHECK_CSR_EQ fflags, 0x1, 15
        li      a3, 8
        vsetvli t0, a3, e32,m1,tu,mu
        la      a5, obuf
        vse32.v v8, (a5)
        la      a1, obuf
        la      a2, e7
        CHECK_BUF_EQ_D a1, a2, 4, 16
        /* case 8: #30 vfrdiv.vf 1/3 frm=RDN, frm->RNE right after (fail 17=fflags, 18=data) */
        li      a3, 8
        vsetvli t0, a3, e32,m1,tu,mu
        la      a0, d8_v16
        vle32.v v16, (a0)
        la      a0, d8_v8
        vle32.v v8, (a0)
        li      a3, 4
        vsetvli t0, a3, e32,m1,tu,mu
        la a0, scal_8
        flw fa0, 0(a0)
        csrwi   fflags, 0
        csrwi   frm, 2
        vfrdiv.vf v8, v16, fa0
        csrwi   frm, 0
        vfadd.vv v20, v16, v16
        CHECK_CSR_EQ fflags, 0x1, 17
        li      a3, 8
        vsetvli t0, a3, e32,m1,tu,mu
        la      a5, obuf
        vse32.v v8, (a5)
        la      a1, obuf
        la      a2, e8
        CHECK_BUF_EQ_D a1, a2, 4, 18
        /* case 9: #34 vdivu.vv e8 vstart=1 (prestart /0 untouched) (fail 19=fflags, 20=data) */
        li      a3, 32
        vsetvli t0, a3, e8,m1,tu,mu
        la      a0, d9_v16
        vle8.v v16, (a0)
        la      a0, d9_v24
        vle8.v v24, (a0)
        la      a0, d9_v8
        vle8.v v8, (a0)
        li      a3, 8
        vsetvli t0, a3, e8,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 0
        csrwi   vstart, 1
        vdivu.vv v8, v16, v24
        CHECK_CSR_EQ fflags, 0x0, 19
        li      a3, 32
        vsetvli t0, a3, e8,m1,tu,mu
        la      a5, obuf
        vse8.v v8, (a5)
        la      a1, obuf
        la      a2, e9
        CHECK_BUF_EQ_D a1, a2, 4, 20
        /* case 10: #34 vdivu.vv e8 vstart=3 vl=7 (fail 21=fflags, 22=data) */
        li      a3, 32
        vsetvli t0, a3, e8,m1,tu,mu
        la      a0, d10_v16
        vle8.v v16, (a0)
        la      a0, d10_v24
        vle8.v v24, (a0)
        la      a0, d10_v8
        vle8.v v8, (a0)
        li      a3, 7
        vsetvli t0, a3, e8,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 0
        csrwi   vstart, 3
        vdivu.vv v8, v16, v24
        CHECK_CSR_EQ fflags, 0x0, 21
        li      a3, 32
        vsetvli t0, a3, e8,m1,tu,mu
        la      a5, obuf
        vse8.v v8, (a5)
        la      a1, obuf
        la      a2, e10
        CHECK_BUF_EQ_D a1, a2, 4, 22
        /* case 11: #34 vremu.vv e32 vstart=2 (prestart /0 untouched, post /0 -> dividend) (fail 23=fflags, 24=data) */
        li      a3, 8
        vsetvli t0, a3, e32,m1,tu,mu
        la      a0, d11_v16
        vle32.v v16, (a0)
        la      a0, d11_v24
        vle32.v v24, (a0)
        la      a0, d11_v8
        vle32.v v8, (a0)
        li      a3, 4
        vsetvli t0, a3, e32,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 0
        csrwi   vstart, 2
        vremu.vv v8, v16, v24
        CHECK_CSR_EQ fflags, 0x0, 23
        li      a3, 8
        vsetvli t0, a3, e32,m1,tu,mu
        la      a5, obuf
        vse32.v v8, (a5)
        la      a1, obuf
        la      a2, e11
        CHECK_BUF_EQ_D a1, a2, 4, 24
        /* case 12: #34 vdivu.vv e32 vstart=1 (fail 25=fflags, 26=data) */
        li      a3, 8
        vsetvli t0, a3, e32,m1,tu,mu
        la      a0, d12_v16
        vle32.v v16, (a0)
        la      a0, d12_v24
        vle32.v v24, (a0)
        la      a0, d12_v8
        vle32.v v8, (a0)
        li      a3, 4
        vsetvli t0, a3, e32,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 0
        csrwi   vstart, 1
        vdivu.vv v8, v16, v24
        CHECK_CSR_EQ fflags, 0x0, 25
        li      a3, 8
        vsetvli t0, a3, e32,m1,tu,mu
        la      a5, obuf
        vse32.v v8, (a5)
        la      a1, obuf
        la      a2, e12
        CHECK_BUF_EQ_D a1, a2, 4, 26
        /* case 13: #34 vremu.vv e64 vstart=1 (fail 27=fflags, 28=data) */
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a0, d13_v16
        vle64.v v16, (a0)
        la      a0, d13_v24
        vle64.v v24, (a0)
        la      a0, d13_v8
        vle64.v v8, (a0)
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 0
        csrwi   vstart, 1
        vremu.vv v8, v16, v24
        CHECK_CSR_EQ fflags, 0x0, 27
        li      a3, 4
        vsetvli t0, a3, e64,m1,tu,mu
        la      a5, obuf
        vse64.v v8, (a5)
        la      a1, obuf
        la      a2, e13
        CHECK_BUF_EQ_D a1, a2, 4, 28
        /* case 14: #34 vdivu.vv e32 vstart=1 vm=0 (fail 29=fflags, 30=data) */
        li      a3, 8
        vsetvli t0, a3, e32,m1,tu,mu
        la      a0, d14_v16
        vle32.v v16, (a0)
        la      a0, d14_v24
        vle32.v v24, (a0)
        la      a0, d14_v8
        vle32.v v8, (a0)
        vmv.v.i v0, 0
        li      a4, 13
        vmv.s.x v0, a4
        li      a3, 4
        vsetvli t0, a3, e32,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 0
        csrwi   vstart, 1
        vdivu.vv v8, v16, v24, v0.t
        CHECK_CSR_EQ fflags, 0x0, 29
        li      a3, 8
        vsetvli t0, a3, e32,m1,tu,mu
        la      a5, obuf
        vse32.v v8, (a5)
        la      a1, obuf
        la      a2, e14
        CHECK_BUF_EQ_D a1, a2, 4, 30
        /* case 15: #34 vfdiv.vv e32 vstart=2: prestart 1/0 and 0/0 -> no DZ/NV, elems untouched (fail 31=fflags, 32=data) */
        li      a3, 8
        vsetvli t0, a3, e32,m1,tu,mu
        la      a0, d15_v16
        vle32.v v16, (a0)
        la      a0, d15_v8
        vle32.v v8, (a0)
        la      a0, d15_v24
        vle32.v v24, (a0)
        li      a3, 4
        vsetvli t0, a3, e32,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 0
        csrwi   vstart, 2
        vfdiv.vv v8, v16, v24
        CHECK_CSR_EQ fflags, 0x0, 31
        li      a3, 8
        vsetvli t0, a3, e32,m1,tu,mu
        la      a5, obuf
        vse32.v v8, (a5)
        la      a1, obuf
        la      a2, e15
        CHECK_BUF_EQ_D a1, a2, 4, 32
        /* case 16: #34 vfdiv.vv e32 vstart=1: post-vstart 1/0 -> DZ (fail 33=fflags, 34=data) */
        li      a3, 8
        vsetvli t0, a3, e32,m1,tu,mu
        la      a0, d16_v16
        vle32.v v16, (a0)
        la      a0, d16_v8
        vle32.v v8, (a0)
        la      a0, d16_v24
        vle32.v v24, (a0)
        li      a3, 4
        vsetvli t0, a3, e32,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 0
        csrwi   vstart, 1
        vfdiv.vv v8, v16, v24
        CHECK_CSR_EQ fflags, 0x8, 33
        li      a3, 8
        vsetvli t0, a3, e32,m1,tu,mu
        la      a5, obuf
        vse32.v v8, (a5)
        la      a1, obuf
        la      a2, e16
        CHECK_BUF_EQ_D a1, a2, 4, 34
        /* case 17: #34 vfdiv.vv e32 vstart=1 vm=0: masked-off 1/0 no DZ (fail 35=fflags, 36=data) */
        li      a3, 8
        vsetvli t0, a3, e32,m1,tu,mu
        la      a0, d17_v16
        vle32.v v16, (a0)
        la      a0, d17_v8
        vle32.v v8, (a0)
        la      a0, d17_v24
        vle32.v v24, (a0)
        vmv.v.i v0, 0
        li      a4, 9
        vmv.s.x v0, a4
        li      a3, 4
        vsetvli t0, a3, e32,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 0
        csrwi   vstart, 1
        vfdiv.vv v8, v16, v24, v0.t
        CHECK_CSR_EQ fflags, 0x0, 35
        li      a3, 8
        vsetvli t0, a3, e32,m1,tu,mu
        la      a5, obuf
        vse32.v v8, (a5)
        la      a1, obuf
        la      a2, e17
        CHECK_BUF_EQ_D a1, a2, 4, 36
        /* case 18: #34 vfdiv.vf e32 vstart=1 (fail 37=fflags, 38=data) */
        li      a3, 8
        vsetvli t0, a3, e32,m1,tu,mu
        la      a0, d18_v16
        vle32.v v16, (a0)
        la      a0, d18_v8
        vle32.v v8, (a0)
        li      a3, 4
        vsetvli t0, a3, e32,m1,tu,mu
        la a0, scal_18
        flw fa0, 0(a0)
        csrwi   fflags, 0
        csrwi   frm, 0
        csrwi   vstart, 1
        vfdiv.vf v8, v16, fa0
        CHECK_CSR_EQ fflags, 0x0, 37
        li      a3, 8
        vsetvli t0, a3, e32,m1,tu,mu
        la      a5, obuf
        vse32.v v8, (a5)
        la      a1, obuf
        la      a2, e18
        CHECK_BUF_EQ_D a1, a2, 4, 38
        /* case 19: #34 vfrdiv.vf e32 vstart=1: prestart x=0 (DZ) untouched (fail 39=fflags, 40=data) */
        li      a3, 8
        vsetvli t0, a3, e32,m1,tu,mu
        la      a0, d19_v16
        vle32.v v16, (a0)
        la      a0, d19_v8
        vle32.v v8, (a0)
        li      a3, 4
        vsetvli t0, a3, e32,m1,tu,mu
        la a0, scal_19
        flw fa0, 0(a0)
        csrwi   fflags, 0
        csrwi   frm, 0
        csrwi   vstart, 1
        vfrdiv.vf v8, v16, fa0
        CHECK_CSR_EQ fflags, 0x0, 39
        li      a3, 8
        vsetvli t0, a3, e32,m1,tu,mu
        la      a5, obuf
        vse32.v v8, (a5)
        la      a1, obuf
        la      a2, e19
        CHECK_BUF_EQ_D a1, a2, 4, 40
        /* case 20: #34 vfsqrt.v e32 vstart=1: prestart sqrt(-1) -> no NV (fail 41=fflags, 42=data) */
        li      a3, 8
        vsetvli t0, a3, e32,m1,tu,mu
        la      a0, d20_v16
        vle32.v v16, (a0)
        la      a0, d20_v8
        vle32.v v8, (a0)
        li      a3, 4
        vsetvli t0, a3, e32,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 0
        csrwi   vstart, 1
        vfsqrt.v v8, v16
        CHECK_CSR_EQ fflags, 0x0, 41
        li      a3, 8
        vsetvli t0, a3, e32,m1,tu,mu
        la      a5, obuf
        vse32.v v8, (a5)
        la      a1, obuf
        la      a2, e20
        CHECK_BUF_EQ_D a1, a2, 4, 42
        /* case 21: #34 vfsqrt.v e32 vstart=2: post-vstart sqrt(-1) -> NV (fail 43=fflags, 44=data) */
        li      a3, 8
        vsetvli t0, a3, e32,m1,tu,mu
        la      a0, d21_v16
        vle32.v v16, (a0)
        la      a0, d21_v8
        vle32.v v8, (a0)
        li      a3, 4
        vsetvli t0, a3, e32,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 0
        csrwi   vstart, 2
        vfsqrt.v v8, v16
        CHECK_CSR_EQ fflags, 0x10, 43
        li      a3, 8
        vsetvli t0, a3, e32,m1,tu,mu
        la      a5, obuf
        vse32.v v8, (a5)
        la      a1, obuf
        la      a2, e21
        CHECK_BUF_EQ_D a1, a2, 4, 44
        /* case 22: #34 vfrec7.v e32 vstart=1: prestart 1/0 -> no DZ (fail 45=fflags, 46=data) */
        li      a3, 8
        vsetvli t0, a3, e32,m1,tu,mu
        la      a0, d22_v16
        vle32.v v16, (a0)
        la      a0, d22_v8
        vle32.v v8, (a0)
        li      a3, 4
        vsetvli t0, a3, e32,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 0
        csrwi   vstart, 1
        vfrec7.v v8, v16
        CHECK_CSR_EQ fflags, 0x0, 45
        li      a3, 8
        vsetvli t0, a3, e32,m1,tu,mu
        la      a5, obuf
        vse32.v v8, (a5)
        la      a1, obuf
        la      a2, e22
        CHECK_BUF_EQ_D a1, a2, 4, 46
        /* case 23: #34 vfrsqrt7.v e32 vstart=1: prestart -1 -> no NV (fail 47=fflags, 48=data) */
        li      a3, 8
        vsetvli t0, a3, e32,m1,tu,mu
        la      a0, d23_v16
        vle32.v v16, (a0)
        la      a0, d23_v8
        vle32.v v8, (a0)
        li      a3, 2
        vsetvli t0, a3, e32,m1,tu,mu
        csrwi   fflags, 0
        csrwi   frm, 0
        csrwi   vstart, 1
        vfrsqrt7.v v8, v16
        CHECK_CSR_EQ fflags, 0x0, 47
        li      a3, 8
        vsetvli t0, a3, e32,m1,tu,mu
        la      a5, obuf
        vse32.v v8, (a5)
        la      a1, obuf
        la      a2, e23
        CHECK_BUF_EQ_D a1, a2, 4, 48
        PASS
RVV_TEST_END
        .data
        .align  5
d0_v16: .word 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000
        .align  5
d0_v8: .word 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef
        .align  5
d0_v24: .word 0x40400000, 0x40400000, 0x40400000, 0x40400000, 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000
        .align  5
e0: .word 0x3eaaaaaa, 0x3eaaaaaa, 0x3eaaaaaa, 0x3eaaaaaa, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef
        .align  5
d1_v16: .word 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000
        .align  5
d1_v8: .word 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef
        .align  5
d1_v24: .word 0x40400000, 0x40400000, 0x40400000, 0x40400000, 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000
        .align  5
e1: .word 0x3eaaaaab, 0x3eaaaaab, 0x3eaaaaab, 0x3eaaaaab, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef
        .align  5
d2_v16: .word 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000
        .align  5
d2_v8: .word 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef
        .align  5
d2_v24: .word 0x40400000, 0x40400000, 0x40400000, 0x40400000, 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000
        .align  5
e2: .word 0x3eaaaaaa, 0x3eaaaaaa, 0x3eaaaaaa, 0x3eaaaaaa, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef
        .align  5
d3_v16: .word 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000
        .align  5
d3_v8: .word 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef
        .align  5
d3_v24: .word 0x40400000, 0x40400000, 0x40400000, 0x40400000, 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000
        .align  5
e3: .word 0x3eaaaaab, 0x3eaaaaab, 0x3eaaaaab, 0x3eaaaaab, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef
        .align  5
d4_v16: .word 0x40400000, 0x40400000, 0x40400000, 0x40400000, 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000
        .align  5
d4_v8: .word 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef
        .align  5
e4: .word 0x3fddb3d8, 0x3fddb3d8, 0x3fddb3d8, 0x3fddb3d8, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef
        .align  5
d5_v16: .word 0x40400000, 0x40400000, 0x40400000, 0x40400000, 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000
        .align  5
d5_v8: .word 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef
        .align  5
e5: .word 0x3fddb3d7, 0x3fddb3d7, 0x3fddb3d7, 0x3fddb3d7, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef
        .align  5
d6_v16: .word 0x40400000, 0x40400000, 0x40400000, 0x40400000, 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000
        .align  5
d6_v8: .word 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef
        .align  5
e6: .word 0x3fddb3d7, 0x3fddb3d7, 0x3fddb3d7, 0x3fddb3d7, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef
        .align  5
d7_v16: .word 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000
        .align  5
d7_v8: .word 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef
        .align  5
e7: .word 0x3eaaaaaa, 0x3eaaaaaa, 0x3eaaaaaa, 0x3eaaaaaa, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef
        .align  5
d8_v16: .word 0x40400000, 0x40400000, 0x40400000, 0x40400000, 0x40400000, 0x40400000, 0x40400000, 0x40400000
        .align  5
d8_v8: .word 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef
        .align  5
e8: .word 0x3eaaaaaa, 0x3eaaaaaa, 0x3eaaaaaa, 0x3eaaaaaa, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef
        .align  5
d9_v16: .byte 0x64, 0x64, 0x64, 0x64, 0x64, 0x64, 0x64, 0x64, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1
        .align  5
d9_v24: .byte 0x0, 0x3, 0x3, 0x3, 0x3, 0x3, 0x3, 0x3, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1
        .align  5
d9_v8: .byte 0xa5, 0xa4, 0xa7, 0xa6, 0xa1, 0xa0, 0xa3, 0xa2, 0xad, 0xac, 0xaf, 0xae, 0xa9, 0xa8, 0xab, 0xaa, 0xb5, 0xb4, 0xb7, 0xb6, 0xb1, 0xb0, 0xb3, 0xb2, 0xbd, 0xbc, 0xbf, 0xbe, 0xb9, 0xb8, 0xbb, 0xba
        .align  5
e9: .byte 0xa5, 0x21, 0x21, 0x21, 0x21, 0x21, 0x21, 0x21, 0xad, 0xac, 0xaf, 0xae, 0xa9, 0xa8, 0xab, 0xaa, 0xb5, 0xb4, 0xb7, 0xb6, 0xb1, 0xb0, 0xb3, 0xb2, 0xbd, 0xbc, 0xbf, 0xbe, 0xb9, 0xb8, 0xbb, 0xba
        .align  5
d10_v16: .byte 0x64, 0x64, 0x64, 0xc8, 0x32, 0x7, 0x9, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1
        .align  5
d10_v24: .byte 0x7, 0x7, 0x7, 0x5, 0x2, 0x0, 0x3, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1, 0x1
        .align  5
d10_v8: .byte 0xa5, 0xa4, 0xa7, 0xa6, 0xa1, 0xa0, 0xa3, 0xa2, 0xad, 0xac, 0xaf, 0xae, 0xa9, 0xa8, 0xab, 0xaa, 0xb5, 0xb4, 0xb7, 0xb6, 0xb1, 0xb0, 0xb3, 0xb2, 0xbd, 0xbc, 0xbf, 0xbe, 0xb9, 0xb8, 0xbb, 0xba
        .align  5
e10: .byte 0xa5, 0xa4, 0xa7, 0x28, 0x19, 0xff, 0x3, 0xa2, 0xad, 0xac, 0xaf, 0xae, 0xa9, 0xa8, 0xab, 0xaa, 0xb5, 0xb4, 0xb7, 0xb6, 0xb1, 0xb0, 0xb3, 0xb2, 0xbd, 0xbc, 0xbf, 0xbe, 0xb9, 0xb8, 0xbb, 0xba
        .align  5
d11_v16: .word 0x64, 0x65, 0x66, 0x67, 0x1, 0x1, 0x1, 0x1
        .align  5
d11_v24: .word 0x7, 0x0, 0x7, 0x0, 0x1, 0x1, 0x1, 0x1
        .align  5
d11_v8: .word 0xa5a5a5a5, 0xa5a5a5a4, 0xa5a5a5a7, 0xa5a5a5a6, 0xa5a5a5a1, 0xa5a5a5a0, 0xa5a5a5a3, 0xa5a5a5a2
        .align  5
e11: .word 0xa5a5a5a5, 0xa5a5a5a4, 0x4, 0x67, 0xa5a5a5a1, 0xa5a5a5a0, 0xa5a5a5a3, 0xa5a5a5a2
        .align  5
d12_v16: .word 0x64, 0x64, 0x63, 0x7, 0x1, 0x1, 0x1, 0x1
        .align  5
d12_v24: .word 0x0, 0x7, 0x5, 0x2, 0x1, 0x1, 0x1, 0x1
        .align  5
d12_v8: .word 0xa5a5a5a5, 0xa5a5a5a4, 0xa5a5a5a7, 0xa5a5a5a6, 0xa5a5a5a1, 0xa5a5a5a0, 0xa5a5a5a3, 0xa5a5a5a2
        .align  5
e12: .word 0xa5a5a5a5, 0xe, 0x13, 0x3, 0xa5a5a5a1, 0xa5a5a5a0, 0xa5a5a5a3, 0xa5a5a5a2
        .align  5
d13_v16: .dword 0x9c, 0x9c, 0x5, 0x5
        .align  5
d13_v24: .dword 0x0, 0x7, 0x3, 0x3
        .align  5
d13_v8: .dword 0xa5a5a5a5a5a5a5a5, 0xa5a5a5a5a5a5a5a4, 0xa5a5a5a5a5a5a5a7, 0xa5a5a5a5a5a5a5a6
        .align  5
e13: .dword 0xa5a5a5a5a5a5a5a5, 0x2, 0x2, 0x2
        .align  5
d14_v16: .word 0x64, 0x64, 0x64, 0x64, 0x1, 0x1, 0x1, 0x1
        .align  5
d14_v24: .word 0x0, 0x5, 0x5, 0x5, 0x1, 0x1, 0x1, 0x1
        .align  5
d14_v8: .word 0xa5a5a5a5, 0xa5a5a5a4, 0xa5a5a5a7, 0xa5a5a5a6, 0xa5a5a5a1, 0xa5a5a5a0, 0xa5a5a5a3, 0xa5a5a5a2
        .align  5
e14: .word 0xa5a5a5a5, 0xa5a5a5a4, 0x14, 0x14, 0xa5a5a5a1, 0xa5a5a5a0, 0xa5a5a5a3, 0xa5a5a5a2
        .align  5
d15_v16: .word 0x3f800000, 0x0, 0x40c00000, 0x41000000, 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000
        .align  5
d15_v8: .word 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef
        .align  5
d15_v24: .word 0x0, 0x0, 0x40400000, 0x40000000, 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000
        .align  5
e15: .word 0xdeadbeef, 0xdeadbeef, 0x40000000, 0x40800000, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef
        .align  5
d16_v16: .word 0x3f800000, 0x40c00000, 0x3f800000, 0x41000000, 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000
        .align  5
d16_v8: .word 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef
        .align  5
d16_v24: .word 0x0, 0x40400000, 0x0, 0x40000000, 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000
        .align  5
e16: .word 0xdeadbeef, 0x40000000, 0x7f800000, 0x40800000, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef
        .align  5
d17_v16: .word 0x3f800000, 0x40c00000, 0x3f800000, 0x41000000, 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000
        .align  5
d17_v8: .word 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef
        .align  5
d17_v24: .word 0x0, 0x40400000, 0x0, 0x40000000, 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000
        .align  5
e17: .word 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0x40800000, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef
        .align  5
d18_v16: .word 0x0, 0x40c00000, 0x41100000, 0xc0400000, 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000
        .align  5
d18_v8: .word 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef
        .align  5
e18: .word 0xdeadbeef, 0x40000000, 0x40400000, 0xbf800000, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef
        .align  5
d19_v16: .word 0x0, 0x40400000, 0x40000000, 0x40c00000, 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000
        .align  5
d19_v8: .word 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef
        .align  5
e19: .word 0xdeadbeef, 0x40000000, 0x40400000, 0x3f800000, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef
        .align  5
d20_v16: .word 0xbf800000, 0x41100000, 0x40800000, 0x41800000, 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000
        .align  5
d20_v8: .word 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef
        .align  5
e20: .word 0xdeadbeef, 0x40400000, 0x40000000, 0x40800000, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef
        .align  5
d21_v16: .word 0xbf800000, 0x41100000, 0xbf800000, 0x41800000, 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000
        .align  5
d21_v8: .word 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef
        .align  5
e21: .word 0xdeadbeef, 0xdeadbeef, 0x7fc00000, 0x40800000, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef
        .align  5
d22_v16: .word 0x0, 0x40000000, 0x40800000, 0x3f000000, 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000
        .align  5
d22_v8: .word 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef
        .align  5
e22: .word 0xdeadbeef, 0x3eff0000, 0x3e7f0000, 0x3fff0000, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef
        .align  5
d23_v16: .word 0xbf800000, 0x40800000, 0x41800000, 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000
        .align  5
d23_v8: .word 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef
        .align  5
e23: .word 0xdeadbeef, 0x3eff0000, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef
        .align  5
obuf:   .fill 64, 8, 0
        .align  2
scal_7: .word 0x40400000
        .align  2
scal_8: .word 0x3f800000
        .align  2
scal_18: .word 0x40400000
        .align  2
scal_19: .word 0x40c00000
