#!/usr/bin/env python3
"""Generates tests/rvv/fpu_div_tests/fpu_widen_snan_cvt.S (issues #11, #12, #23).
Usage: gen_fpu_widen_snan_cvt.py > ../fpu_widen_snan_cvt.S
Expected values are computed here from IEEE-754 / RVV rules and were cross-checked
by running the generated ELF on Spike (tohost==1)."""
import struct, math
from fractions import Fraction

NV, NX = 0x10, 0x01
out = []
data = []
tid = [0]
def emit(s): out.append("        " + s)
def nid():
    tid[0] += 1
    return tid[0]

FMT = {16: ('e', 'H'), 32: ('f', 'I'), 64: ('d', 'Q')}
QNAN = {16: 0x7e00, 32: 0x7fc00000, 64: 0x7ff8000000000000}
SNAN = {16: 0x7d00, 32: 0x7fa00000, 64: 0x7ff4000000000000}
SNAN_NEG = {16: 0xfd00, 32: 0xffa00000, 64: 0xfff4000000000000}
INF = {16: 0x7c00, 32: 0x7f800000, 64: 0x7ff0000000000000}
NINF = {16: 0xfc00, 32: 0xff800000, 64: 0xfff0000000000000}

def f2b(v, w):
    f, u = FMT[w]
    return struct.unpack('<' + u, struct.pack('<' + f, v))[0]
def b2f(b, w):
    f, u = FMT[w]
    return struct.unpack('<' + f, struct.pack('<' + u, b))[0]

def label(prefix, vals, ew):
    """vals: list of ints (elements of width ew bits). returns label name."""
    nm = "%s%d" % (prefix, len(data))
    n = len(vals)
    data.append((nm, ew, vals))
    return nm

def pad(vals, ew, total_bytes, fill=0):
    n = total_bytes * 8 // ew
    return vals + [fill] * (n - len(vals))

def la_load(reg, lbl, regs, vl_bytes):
    emit("la a0, %s" % lbl)
    emit("vl%dre8.v %s, (a0)" % (regs, reg))

# ---------------- #11 widening arithmetic ----------------
def widen_case(op, sw, vl, snan_pos, snan_vec, masked_bits=None, qnan=False, neg=False, wv=False):
    """sw = source element width (16|32); dest 2*sw. Runs op, checks flags + full dest."""
    dw = 2 * sw
    nel = 256 // sw            # source elements per register
    vs2 = [f2b(float(k % 7 + 1), sw) for k in range(nel)]
    vs1 = [f2b(float(k % 5 + 1) * 0.5, sw) for k in range(nel)]
    # wide vs2 for .wv
    wide2 = [f2b(float(k % 7 + 1), dw) for k in range(nel)]
    vd0 = [f2b(float(100 + k), dw) for k in range(nel)]
    bad = (QNAN if qnan else (SNAN_NEG if neg else SNAN))[sw]
    nanpos = snan_pos
    if snan_vec == 'vs2':
        vs2[nanpos] = bad
    elif snan_vec == 'vs1':
        vs1[nanpos] = bad
    mask = [1] * nel if masked_bits is None else masked_bits
    # expected
    exp = list(vd0)
    nv = False
    for k in range(nel):
        active = k < vl and mask[k]
        if not active:
            continue
        a2 = b2f(wide2[k], dw) if wv else b2f(vs2[k], sw)
        a1 = b2f(vs1[k], sw)
        isnan = (not wv and snan_vec == 'vs2' and k == nanpos) or (snan_vec == 'vs1' and k == nanpos)
        if isnan:
            exp[k] = QNAN[dw]
            nv = nv or not qnan
            continue
        d = b2f(vd0[k], dw)
        if op.startswith('vfwadd'): r = a2 + a1
        elif op.startswith('vfwsub'): r = a2 - a1
        elif op.startswith('vfwmul'): r = a2 * a1
        elif op.startswith('vfwmacc'): r = a1 * a2 + d
        exp[k] = f2b(r, dw)
    flags = NV if nv else 0
    l2 = label("w2_", wide2 if wv else vs2, 64)  # placeholder, replaced below
    data.pop()
    l_vs2 = label("d", pad(wide2 if wv else vs2, dw if wv else sw, 64 if wv else 32), dw if wv else sw)
    l_vs1 = label("d", pad(vs1, sw, 32), sw)
    l_vd = label("d", pad(vd0, dw, 64), dw)
    l_mask = label("d", pad([sum(1 << k for k in range(min(nel, 64)) if mask[k])], 64, 32), 64)
    l_exp = label("d", pad(exp, dw, 64), dw)
    t_flag, t_res = nid(), nid()
    emit("/* %s sw=%d vl=%d nanpos=%s vec=%s mask=%s qnan=%s */" % (op, sw, vl, nanpos, snan_vec,
         'none' if masked_bits is None else 'yes', qnan))
    emit("la a0, %s" % l_mask); emit("vl1re8.v v0, (a0)")
    emit("la a0, %s" % l_vs2); emit("vl%dre8.v v16, (a0)" % (2 if wv else 1))
    emit("la a0, %s" % l_vs1); emit("vl1re8.v v24, (a0)")
    emit("la a0, %s" % l_vd); emit("vl2re8.v v8, (a0)")
    emit("li a3, %d" % vl)
    emit("vsetvli t0, a3, e%d,m1,tu,mu" % sw)
    emit("csrwi frm, 0")
    emit("csrwi fflags, 0")
    m = ", v0.t" if masked_bits is not None else ""
    if op.startswith('vfwmacc'):
        emit("%s v8, v24, v16%s" % (op, m))
    else:
        emit("%s v8, v16, v24%s" % (op, m))
    emit("csrr t5, fflags")
    emit("CHECK_EQ t5, 0x%x, %d" % (flags, t_flag))
    emit("la a1, obuf"); emit("vs2r.v v8, (a1)")
    emit("la a2, %s" % l_exp)
    emit("CHECK_BUF_EQ_D a1, a2, 8, %d" % t_res)

def widen_vf_case(op, sw, vl, snan_scalar):
    dw = 2 * sw
    nel = 256 // sw
    vs2 = [f2b(float(k % 7 + 1), sw) for k in range(nel)]
    vd0 = [f2b(float(100 + k), dw) for k in range(nel)]
    sc = SNAN[sw] if snan_scalar else QNAN[sw]
    scv = b2f(sc, sw) if False else None
    sval = 0.5
    exp = list(vd0)
    for k in range(nel):
        if k >= vl: continue
        if snan_scalar or sc == QNAN[sw]:
            exp[k] = QNAN[dw]; continue
    flags = NV if snan_scalar else 0
    l_vs2 = label("d", pad(vs2, sw, 32), sw)
    l_vd = label("d", pad(vd0, dw, 64), dw)
    l_exp = label("d", pad(exp, dw, 64), dw)
    t_flag, t_res = nid(), nid()
    emit("/* %s.vf sw=%d snan_scalar=%s */" % (op, sw, snan_scalar))
    emit("la a0, %s" % l_vs2); emit("vl1re8.v v16, (a0)")
    emit("la a0, %s" % l_vd); emit("vl2re8.v v8, (a0)")
    emit("li a4, 0x%x" % (sc | (0xffffffff << 16 if sw == 16 else 0) if sw == 16 else sc))
    emit("fmv.w.x fa0, a4" if sw == 16 else "fmv.w.x fa0, a4")
    emit("li a3, %d" % vl)
    emit("vsetvli t0, a3, e%d,m1,tu,mu" % sw)
    emit("csrwi frm, 0"); emit("csrwi fflags, 0")
    emit("%s.vf v8, v16, fa0" % op)
    emit("csrr t5, fflags"); emit("CHECK_EQ t5, 0x%x, %d" % (flags, t_flag))
    emit("la a1, obuf"); emit("vs2r.v v8, (a1)"); emit("la a2, %s" % l_exp)
    emit("CHECK_BUF_EQ_D a1, a2, 8, %d" % t_res)

def gen_widen():
    for sw in (16, 32):
        nel = 256 // sw
        hi = nel // 2
        poss = [0, hi - 1, hi, nel - 1]
        for op in ("vfwadd.vv", "vfwsub.vv", "vfwmul.vv", "vfwmacc.vv"):
            widen_case(op, sw, nel, None, None)  # control: no NaN
            for p in poss:
                widen_case(op, sw, nel, p, 'vs2')
                widen_case(op, sw, nel, p, 'vs1')
            widen_case(op, sw, nel, 1, 'vs2', neg=True)
            widen_case(op, sw, nel, 1, 'vs1', neg=True)
            # qNaN: no NV
            widen_case(op, sw, nel, 1, 'vs2', qnan=True)
            widen_case(op, sw, nel, hi + 1, 'vs1', qnan=True)
            # tail: vl in lo pass, sNaN in lo-pass tail and hi pass
            widen_case(op, sw, 2, 5 % nel if sw == 16 else 3, 'vs2')
            widen_case(op, sw, hi, hi + 1, 'vs1')
            widen_case(op, sw, hi, nel - 1, 'vs2')
            # masked-off (vm=0)
            alt = [k % 2 for k in range(nel)]                  # odd active
            widen_case(op, sw, nel, 2, 'vs2', masked_bits=alt)  # even idx masked off
            widen_case(op, sw, nel, hi + 2, 'vs1', masked_bits=alt)
            widen_case(op, sw, nel, 3, 'vs2', masked_bits=alt)  # active -> NV
        # .wv forms: sNaN in narrow vs1
        for op in ("vfwadd.wv", "vfwsub.wv"):
            widen_case(op, sw, nel, 1, 'vs1', wv=True)
            widen_case(op, sw, nel, hi + 1, 'vs1', wv=True)
            widen_case(op, sw, nel, 1, 'vs1', qnan=True, wv=True)
            widen_case(op, sw, hi, hi + 1, 'vs1', wv=True)
        # .vf forms
        for op in ("vfwadd", "vfwmul"):
            widen_vf_case(op, sw, nel, True)
            widen_vf_case(op, sw, nel, False)

# ---------------- #12 FP -> int conversions ----------------
def to_int(val, signed, dw, rm):
    """val: python float (finite) ; returns (res, flags) per RISC-V. rm 0 rne,1 rtz,2 rdn,3 rup"""
    x = Fraction(val)
    fl = math.floor(x); fr = x - fl
    if rm == 1: r = int(x)  # trunc toward 0
    elif rm == 2: r = fl
    elif rm == 3: r = fl + (1 if fr else 0)
    else:
        if fr > Fraction(1, 2): r = fl + 1
        elif fr < Fraction(1, 2): r = fl
        else: r = fl if fl % 2 == 0 else fl + 1
    lo, hi = (-(1 << (dw - 1)), (1 << (dw - 1)) - 1) if signed else (0, (1 << dw) - 1)
    if r < lo: return lo & ((1 << dw) - 1), NV
    if r > hi: return hi, NV
    return r & ((1 << dw) - 1), (NX if r != x else 0)

def cvt_value(bits, w, signed, dw, rm):
    v = b2f(bits, w)
    if math.isnan(v):
        return ((1 << (dw - 1)) - 1 if signed else (1 << dw) - 1), NV
    if math.isinf(v):
        if v > 0: return ((1 << (dw - 1)) - 1 if signed else (1 << dw) - 1), NV
        return ((1 << (dw - 1)) if signed else 0), NV
    return to_int(v, signed, dw, rm)

def src_values(w):
    vals = [INF[w], NINF[w], QNAN[w], SNAN[w]]
    cand = [1.5, 2.5, -1.5, 2.0, -0.0, -1.0, 128.0, -129.0, 32768.0, 40000.0, 65504.0,
            3e9, -3e9, 2147483648.0, 1e10, 1.8e19, 1e20, -1e20]
    for c in cand:
        try:
            b = f2b(c, w)
        except (OverflowError, struct.error):
            continue
        if math.isinf(b2f(b, w)): continue
        if b not in vals: vals.append(b)
    return vals

def sext(v, w):
    v &= (1 << w) - 1
    return v - (1 << w) if v >> (w - 1) else v

def cvt_checks():
    # kind: 'n' same-width, 'w' widening (src w, dst 2w), 'nr' narrowing (src 2w, dst w)
    for kind, srcw_list in (('n', (16, 32, 64)), ('w', (16, 32)), ('nr', (16, 32, 64))):
        for sw in srcw_list:
            dw = sw if kind == 'n' else (2 * sw if kind == 'w' else sw // 2)
            if dw < 8: continue
            for signed in (True, False):
                for rtz in (False, True):
                    mn = {('n'): "vfcvt", ('w'): "vfwcvt", ('nr'): "vfncvt"}[kind]
                    nm = mn + (".rtz" if rtz else "") + (".x" if signed else ".xu") + (".f.w" if kind == 'nr' else ".f.v")
                    for frm in ((3,) if rtz else (0, 2)):
                        rm = 1 if rtz else frm
                        for bits in src_values(sw):
                            res, fl = cvt_value(bits, sw, signed, dw, rm)
                            tf = nid()
                            emit("/* %s src%d=0x%x frm=%d */" % (nm, sw, bits, frm))
                            vlq = 8
                            # splat source at its own element width
                            if kind == 'nr':
                                emit("li a3, %d" % vlq); emit("vsetvli t0, a3, e%d,m2,tu,mu" % sw)
                            else:
                                emit("li a3, %d" % vlq); emit("vsetvli t0, a3, e%d,m1,tu,mu" % sw)
                            emit("li a0, 0x%x" % (bits if sw < 64 else bits))
                            emit("vmv.v.x v16, a0")
                            if kind == 'n':
                                pass
                            elif kind == 'w':
                                emit("vsetvli t0, a3, e%d,m1,tu,mu" % sw)
                            else:
                                emit("vsetvli t0, a3, e%d,m1,tu,mu" % dw)
                            emit("csrwi frm, %d" % frm); emit("csrwi fflags, 0")
                            emit("%s v8, v16" % nm)
                            emit("csrr t5, fflags")
                            emit("CHECK_EQ t5, 0x%x, %d" % (fl, tf))
                            if fl != NV:
                                tr = nid()
                                if kind == 'w':
                                    emit("vsetvli t0, a3, e%d,m2,tu,mu" % dw)
                                emit("vmv.x.s a1, v8")
                                emit("CHECK_EQ a1, %d, %d" % (sext(res, dw), tr))

# ---------------- #23 tininess after rounding ----------------
def tininess():
    cases = [(16, 0x3c01, 0x03ff, 0x0400), (32, 0x3f800001, 0x007fffff, 0x00800000),
             (64, 0x3ff0000000000001, 0x000fffffffffffff, 0x0010000000000000)]
    for w, a, b, r in cases:
        for rev in (False, True):
            x, y = (b, a) if rev else (a, b)
            tf, tr = nid(), nid()
            emit("/* vfmul.vv e%d 0x%x * 0x%x -> 0x%x NX only (tininess after rounding) */" % (w, x, y, r))
            emit("li a3, 4"); emit("vsetvli t0, a3, e%d,m1,tu,mu" % w)
            emit("li a0, 0x%x" % x); emit("vmv.v.x v16, a0")
            emit("li a0, 0x%x" % y); emit("vmv.v.x v24, a0")
            emit("csrwi frm, 0"); emit("csrwi fflags, 0")
            emit("vfmul.vv v8, v16, v24")
            emit("csrr t5, fflags"); emit("CHECK_EQ t5, 0x1, %d" % tf)
            emit("vmv.x.s a1, v8"); emit("CHECK_EQ a1, %d, %d" % (sext(r, w), tr))
        # also vfmacc / vfadd style path: a*b+0 via fma
        tf, tr = nid(), nid()
        emit("/* vfmacc.vv e%d same product */" % w)
        emit("li a3, 4"); emit("vsetvli t0, a3, e%d,m1,tu,mu" % w)
        emit("li a0, 0x%x" % a); emit("vmv.v.x v16, a0")
        emit("li a0, 0x%x" % b); emit("vmv.v.x v24, a0")
        emit("vmv.v.i v8, 0")
        emit("csrwi frm, 0"); emit("csrwi fflags, 0")
        emit("vfmacc.vv v8, v16, v24")
        emit("csrr t5, fflags"); emit("CHECK_EQ t5, 0x1, %d" % tf)
        emit("vmv.x.s a1, v8"); emit("CHECK_EQ a1, %d, %d" % (sext(r, w), tr))

import sys
groups = sys.argv[1:] or ['widen', 'cvt', 'tin']   # subsets only for debugging
if 'widen' in groups: gen_widen()
if 'cvt' in groups: cvt_checks()
if 'tin' in groups: tininess()

print("""/* Issues #11 (widening FP sNaN -> NV), #12 (recFNToIN fflags mapping), #23 (tininess after rounding).
 * GENERATED by gen/gen_fpu_widen_snan_cvt.py -- do not edit by hand.
 * Every check has a unique FAIL testnum (1..%d); tohost==1 => PASS. fflags is cleared
 * (csrwi fflags,0) before every op and read via csrr right after; frm is set explicitly. */
#include "../common/rvv_test.h"

RVV_TEST_BEGIN""" % tid[0])
print("\n".join(out))
print("        PASS")
print("RVV_TEST_END")
print("        .data")
print("        .align 6")
print("obuf:   .fill 64, 1, 0")
for nm, ew, vals in data:
    print("        .align 5")
    d = {8: ".byte", 16: ".half", 32: ".word", 64: ".dword"}[ew]
    print("%s:" % nm)
    for i in range(0, len(vals), 8):
        print("        %s %s" % (d, ", ".join("0x%x" % v for v in vals[i:i+8])))
