/* Precise illegal-instruction exceptions for vector arithmetic / config state
 * (specs/VEC_EXCEPTIONS_SPEC.md sec 2, 5).  Every case: CLEAR_TRAP, issue the
 * illegal op, ILL_CHECK (mcause 2, mepc==insn, mtval==0, count==1, vstart
 * unchanged), then the trap handler skips it (mepc+=4).  Valid vector ops are
 * re-run (RECOV) to prove no hang and correct results.
 * Testnum map (FAIL writes (testnum<<1)|1):
 *   1-2   vill via reserved SEW: vadd.vv traps; v8 untouched
 *   3     vill + vstart=3 : vstart stays 3
 *   4-9   vill: vle32 / vse32 / vmand.mm / vmv.v.i / vrgather / vmv.x.s
 *   10    vill, 3 back-to-back illegal ops -> 3 traps
 *   11-13 vmv1r.v / vl1r.v / vs1r.v do NOT trap under vill
 *   14-15 vill via vtype bit63 / e64,mf2 (LMUL<SEW/ELEN)
 *   16-20 unaligned register groups (m2 vd/vs1/vs2, m4, m8)
 *   21    illegal followed by valid younger op (younger completes)
 *   22-24 vm=0 with vd=v0 (m1, m2); vmseq into v0.t is legal
 *   25-30 widening/narrowing: LMUL=8, SEW=64, vd overlap, alignment
 *   31    widening overlap in highest part is legal
 *   32-33 narrowing overlap / widen vd unaligned
 *   34-40 vstart!=0 on vredsum/vcpop/vfirst/viota/vcompress/vmsbf/vmsif
 *   41-43 vxsat / fflags not modified by illegal ops
 *   50    final recovery
 */
#include "exc_common.h"

        .macro RECOV tn
        csrwi   vstart, 0
        li      t0, 8
        vsetvli t0, t0, e32, m2, tu, mu
        la      t1, da
        vle32.v v2, (t1)
        la      t1, db
        vle32.v v4, (t1)
        vadd.vv v6, v2, v4
        la      a1, obuf
        sd      zero, 0(a1)
        sd      zero, 8(a1)
        sd      zero, 16(a1)
        sd      zero, 24(a1)
        vse32.v v6, (a1)
        la      a2, dsum
        CHECK_BUF_EQ_D a1, a2, 4, \tn
        .endm

        .macro SET_VILL
        li      t0, 0x20                /* vsew=0b100 reserved => vill */
        li      a3, 4
        vsetvl  t1, a3, t0
        .endm

        .macro SENT
        li      t0, 0xdeadbeef
        li      a3, 4
        vsetvli t1, a3, e32, m1, tu, mu
        vmv.v.x v8, t0
        .endm

RVV_TEST_BEGIN
        SET_TRAP_SKIP 1
        la      a1, da

        /* ---- 1,2: vill via reserved SEW ---- */
        SENT
        SET_VILL
        csrwi   vstart, 0
        CLEAR_TRAP
i1:     vadd.vv v8, v16, v24
        ILL_CHECK i1, 1, 0
        li      a3, 4
        vsetvli t1, a3, e32, m1, tu, mu
        CHECK_VEC_EQ_W v8, dsent, 4, 2
        RECOV 2

        /* ---- 3: vill, vstart=3 ---- */
        SET_VILL
        csrwi   vstart, 3
        CLEAR_TRAP
i3:     vadd.vv v8, v16, v24
        ILL_CHECK i3, 3, 3

        /* ---- 4-9: other op classes under vill ---- */
        csrwi   vstart, 0
        CLEAR_TRAP
i4:     vle32.v v8, (a1)
        ILL_CHECK i4, 4, 0
        CLEAR_TRAP
i5:     vse32.v v8, (a1)
        ILL_CHECK i5, 5, 0
        CLEAR_TRAP
i6:     vmand.mm v8, v16, v24
        ILL_CHECK i6, 6, 0
        CLEAR_TRAP
i7:     vmv.v.i v8, 5
        ILL_CHECK i7, 7, 0
        CLEAR_TRAP
i8:     vrgather.vv v8, v16, v24
        ILL_CHECK i8, 8, 0
        CLEAR_TRAP
i9:     vmv.x.s t2, v8
        ILL_CHECK i9, 9, 0
        CHECK_MEM_W da, 0, 1, 9         /* vse32 did not modify memory */

        /* ---- 10: three back-to-back illegal ops ---- */
        CLEAR_TRAP
        vadd.vv v8, v16, v24
        vsub.vv v8, v16, v24
i10:    vxor.vv v8, v16, v24
        CHECK_TRAP 2, i10, 10
        CHECK_TRAP_COUNT 3, 10

        /* ---- 11-13: whole-register ops ignore vill ---- */
        li      a3, 4
        vsetvli t1, a3, e32, m1, tu, mu
        la      a1, da
        vle32.v v16, (a1)
        vmv.v.i v9, 0
        vmv.v.i v8, 0
        SET_VILL
        la      a2, obuf
        sd      zero, 0(a2)
        sd      zero, 8(a2)
        CLEAR_TRAP
#ifndef SPIKE_REF               /* spike traps vmv<nr>r under vill */
        vmv1r.v v8, v16
#endif
        vl1r.v  v9, (a1)
        vs1r.v  v9, (a2)
        NO_TRAP 11
        li      a3, 4
        vsetvli t1, a3, e32, m1, tu, mu
#ifndef SPIKE_REF
        CHECK_VEC_EQ_W v8, da, 4, 12
#endif
        la      a2, obuf
        la      a1, da
        CHECK_BUF_EQ_D a2, a1, 2, 13
        RECOV 13

        /* ---- 14: vill via vtype bit 63 ---- */
        li      t0, 1
        slli    t0, t0, 63
        li      a3, 4
        vsetvl  t1, a3, t0
        csrwi   vstart, 0
        CLEAR_TRAP
i14:    vadd.vv v8, v16, v24
        ILL_CHECK i14, 14, 0
        /* ---- 15: e64,mf2 is reserved (LMUL < SEW/ELEN) ---- */
        li      a3, 4
        vsetvli t1, a3, e64, mf2, tu, mu
        CLEAR_TRAP
i15:    vadd.vv v8, v16, v24
        ILL_CHECK i15, 15, 0
        RECOV 15

        /* ---- 16-20: unaligned register groups ---- */
        li      a3, 8
        vsetvli t1, a3, e32, m2, tu, mu
        CLEAR_TRAP
i16:    vadd.vv v1, v2, v4
        ILL_CHECK i16, 16, 0
        CLEAR_TRAP
i17:    vadd.vv v2, v4, v7
        ILL_CHECK i17, 17, 0
        CLEAR_TRAP
i18:    vadd.vv v2, v5, v4
        ILL_CHECK i18, 18, 0
        li      a3, 16
        vsetvli t1, a3, e32, m4, tu, mu
        CLEAR_TRAP
i19:    vadd.vv v8, v16, v26
        ILL_CHECK i19, 19, 0
        li      a3, 32
        vsetvli t1, a3, e32, m8, tu, mu
        CLEAR_TRAP
i20:    vadd.vv v8, v16, v20
        ILL_CHECK i20, 20, 0

        /* ---- 21: illegal then valid younger op ---- */
        li      a3, 8
        vsetvli t1, a3, e32, m2, tu, mu
        la      t1, da
        vle32.v v2, (t1)
        la      t1, db
        vle32.v v4, (t1)
        vmv.v.i v6, 0
        CLEAR_TRAP
i21:    vadd.vv v1, v2, v4
        vadd.vv v6, v2, v4
        ILL_CHECK i21, 21, 0
        la      a1, obuf
        sd      zero, 0(a1)
        sd      zero, 8(a1)
        sd      zero, 16(a1)
        sd      zero, 24(a1)
        vse32.v v6, (a1)
        la      a2, dsum
        CHECK_BUF_EQ_D a1, a2, 4, 21

        /* ---- 22-24: mask overlap ---- */
        li      a3, 4
        vsetvli t1, a3, e32, m1, tu, mu
        CLEAR_TRAP
i22:    vadd.vv v0, v2, v4, v0.t
        ILL_CHECK i22, 22, 0
        li      a3, 8
        vsetvli t1, a3, e32, m2, tu, mu
        CLEAR_TRAP
i23:    vadd.vv v0, v2, v4, v0.t
        ILL_CHECK i23, 23, 0
        CLEAR_TRAP
        vmseq.vv v0, v2, v4, v0.t       /* mask-producing op: legal */
        NO_TRAP 24
        RECOV 24

        /* ---- 25-33: widening / narrowing ---- */
        li      a3, 8
        vsetvli t1, a3, e8, m8, tu, mu
        CLEAR_TRAP
i25:    vwaddu.vv v0, v8, v16           /* LMUL=8 widening */
        ILL_CHECK i25, 25, 0
        li      a3, 2
        vsetvli t1, a3, e64, m1, tu, mu
        CLEAR_TRAP
i26:    vwaddu.vv v8, v16, v24          /* SEW=64 widening (ELEN=64) */
        ILL_CHECK i26, 26, 0
        CLEAR_TRAP
i27:    vnsrl.wv v8, v16, v24           /* SEW=64 narrowing */
        ILL_CHECK i27, 27, 0
        li      a3, 8
        vsetvli t1, a3, e8, m1, tu, mu
        CLEAR_TRAP
i28:    vwaddu.vv v8, v8, v16           /* vd overlaps lowest part of vs2 */
        ILL_CHECK i28, 28, 0
        CLEAR_TRAP
i29:    vwaddu.vv v8, v16, v8           /* vd overlaps lowest part of vs1 */
        ILL_CHECK i29, 29, 0
        CLEAR_TRAP
i30:    vwaddu.vv v9, v16, v24          /* wide vd unaligned */
        ILL_CHECK i30, 30, 0
        CLEAR_TRAP
        vwaddu.vv v8, v16, v9           /* overlap in highest part: legal */
        NO_TRAP 31
        CLEAR_TRAP
i32:    vnsrl.wv v9, v8, v16            /* vd overlaps highest part of wide vs2 */
        ILL_CHECK i32, 32, 0
        CLEAR_TRAP
i33:    vnsrl.wv v8, v17, v24           /* wide vs2 unaligned */
        ILL_CHECK i33, 33, 0
        RECOV 33

        /* ---- 34-40: vstart != 0 on ops that require vstart==0 ---- */
        li      a3, 4
        vsetvli t1, a3, e32, m1, tu, mu
        CLEAR_TRAP
        csrwi   vstart, 1
i34:    vredsum.vs v8, v16, v24
        ILL_CHECK i34, 34, 1
        CLEAR_TRAP
        csrwi   vstart, 1
i35:    vcpop.m t2, v16
        ILL_CHECK i35, 35, 1
        CLEAR_TRAP
        csrwi   vstart, 1
i36:    vfirst.m t2, v16
        ILL_CHECK i36, 36, 1
        CLEAR_TRAP
        csrwi   vstart, 2
i37:    viota.m v8, v16
        ILL_CHECK i37, 37, 2
        CLEAR_TRAP
        csrwi   vstart, 1
i38:    vcompress.vm v8, v16, v24
        ILL_CHECK i38, 38, 1
        CLEAR_TRAP
        csrwi   vstart, 1
i39:    vmsbf.m v8, v16
        ILL_CHECK i39, 39, 1
        CLEAR_TRAP
        csrwi   vstart, 3
i40:    vmsif.m v8, v16
        ILL_CHECK i40, 40, 3
        RECOV 40

        /* ---- 41-43: vxsat/fflags untouched by illegal ops ---- */
        csrwi   vxsat, 1
        csrwi   fflags, 0x15
        SET_VILL
        csrwi   vstart, 0
        CLEAR_TRAP
i41:    vsaddu.vv v8, v16, v24
        ILL_CHECK i41, 41, 0
        CLEAR_TRAP
i42:    vfadd.vv v8, v16, v24
        ILL_CHECK i42, 42, 0
        li      a3, 8
        vsetvli t1, a3, e32, m2, tu, mu
        CLEAR_TRAP
i43:    vsaddu.vv v1, v2, v4
        ILL_CHECK i43, 43, 0
        CHECK_CSR_EQ vxsat, 1, 41
        CHECK_CSR_EQ fflags, 0x15, 42
        CHECK_CSR_EQ vcsr, 1, 43
        csrwi   vxsat, 0
        csrwi   fflags, 0

        RECOV 50
        PASS
RVV_EXC_TEST_END

        .data
        .align  4
da:     .word 1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16
db:     .word 100,200,300,400,500,600,700,800,900,1000,1100,1200,1300,1400,1500,1600
dsum:   .word 101,202,303,404,505,606,707,808,909,1010,1111,1212,1313,1414,1515,1616
dsent:  .word 0xdeadbeef,0xdeadbeef,0xdeadbeef,0xdeadbeef
        .align  4
obuf:   .fill 32, 4, 0
