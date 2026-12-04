#!/usr/bin/env python3
"""Generates tests/rvv/vxrm_tests/*.S (RVV 1.0 vxrm / vxsat directed tests).

Expected values come from an independent pure-python model of RVV 1.0
(Table "vxrm rounding", sec. 12). Run:  python3 -I gen_vxrm_tests.py
Every test is also cross-checked on spike by run_spike.sh.
"""
import os
import random

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
METHODS = ["csrwi", "vcsr", "csrw_reg", "vcsr_sat1"]


# ----------------------------------------------------------------- model
def sgn(x, w):
    x &= (1 << w) - 1
    return x - (1 << w) if x >> (w - 1) else x


def rnd(v, d, mode):
    """Rounding increment for value v (python int, two's complement) shifted by d."""
    if d == 0:
        return 0
    half = (v >> (d - 1)) & 1
    lsb = (v >> d) & 1
    low = (v & ((1 << (d - 1)) - 1)) != 0
    anyd = (v & ((1 << d) - 1)) != 0
    if mode == 0:
        return half
    if mode == 1:
        return half & (1 if (low or lsb) else 0)
    if mode == 2:
        return 0
    return (1 - lsb) & (1 if anyd else 0)


def clamp(v, lo, hi):
    if v < lo:
        return lo, 1
    if v > hi:
        return hi, 1
    return v, 0


def elem(op, W, a, b, mode):
    """a=vs2 element (2W bits for vnclip*), b=vs1/rs1/imm. Returns (result_bits, sat)."""
    M = (1 << W) - 1
    if op in ("vaaddu", "vaadd", "vasubu", "vasub"):
        if op == "vaaddu":
            v = (a & M) + (b & M)
        elif op == "vaadd":
            v = sgn(a, W) + sgn(b, W)
        elif op == "vasubu":
            v = (a & M) - (b & M)
        else:
            v = sgn(a, W) - sgn(b, W)
        return (((v >> 1) + rnd(v, 1, mode)) & M), 0
    if op == "vsmul":
        p = sgn(a, W) * sgn(b, W)
        r, s = clamp((p >> (W - 1)) + rnd(p, W - 1, mode), -(1 << (W - 1)), (1 << (W - 1)) - 1)
        return r & M, s
    if op in ("vssrl", "vssra"):
        d = b & (W - 1)
        v = (a & M) if op == "vssrl" else sgn(a, W)
        return (((v >> d) + rnd(v, d, mode)) & M), 0
    if op in ("vnclipu", "vnclip"):
        d = b & (2 * W - 1)
        if op == "vnclipu":
            v = a & ((1 << (2 * W)) - 1)
            r, s = clamp((v >> d) + rnd(v, d, mode), 0, M)
        else:
            v = sgn(a, 2 * W)
            r, s = clamp((v >> d) + rnd(v, d, mode), -(1 << (W - 1)), (1 << (W - 1)) - 1)
        return r & M, s
    if op == "vsaddu":
        r, s = clamp((a & M) + (b & M), 0, M)
        return r, s
    if op == "vsadd":
        r, s = clamp(sgn(a, W) + sgn(b, W), -(1 << (W - 1)), (1 << (W - 1)) - 1)
        return r & M, s
    if op == "vssubu":
        r, s = clamp((a & M) - (b & M), 0, M)
        return r, s
    if op == "vssub":
        r, s = clamp(sgn(a, W) - sgn(b, W), -(1 << (W - 1)), (1 << (W - 1)) - 1)
        return r & M, s
    raise ValueError(op)


NARROW = ("vnclipu", "vnclip")
SHIFTY = ("vssrl", "vssra") + NARROW


def bval(form, W, b):
    """What the instruction effectively sees as b for scalar/imm forms."""
    if form in ("vi", "wi"):
        return b  # already final value (simm5 sign-extended to W bits / uimm5)
    return b


# ----------------------------------------------------------------- data gen
rng = random.Random(0x5eed)


def vals(W):
    M = (1 << W) - 1
    h = 1 << (W - 1)
    s = {0, 1, 2, 3, 5, 6, 7, 15, h - 1, h, h + 1, M, M - 1, M - 2,
         (0x5555555555555555 & M), (0xAAAAAAAAAAAAAAAA & M), 1 << (W - 2), h - 2, M - 7}
    return sorted(s)


def pack(elems, W):
    out = b""
    for e in elems:
        out += (e & ((1 << W) - 1)).to_bytes(W // 8, "little")
    return out


def dwords(bs):
    assert len(bs) % 8 == 0, len(bs)
    return ", ".join("0x%016x" % int.from_bytes(bs[i:i + 8], "little") for i in range(0, len(bs), 8))


TIE = [(1, 2), (2, 3), (0, 1), (3, 4), (2, 2), (1, 1), (1, 0), (5, 6), (0, 0)]


def gen_ab(op, W, n, form, cs):
    """Generate a, b element lists (a: vs2, b: vs1 elems or [scalar]*n)."""
    M = (1 << W) - 1
    V = vals(W)
    a = [rng.choice(V) if rng.random() < 0.7 else rng.getrandbits(W) for _ in range(n)]
    b = [rng.choice(V) if rng.random() < 0.7 else rng.getrandbits(W) for _ in range(n)]
    if op in ("vaaddu", "vaadd", "vasubu", "vasub", "vsmul"):
        for i in range(min(n, 4)):
            t = TIE[(cs + i) % len(TIE)]
            if rng.random() < 0.5:
                t = ((-t[0]) & M, (-t[1]) & M)  # negative version
            a[i], b[i] = t
        if op == "vsmul" and cs % 3 == 0:
            a[n - 1], b[n - 1] = 1 << (W - 1), 1 << (W - 1)
    return a, b


def gen_shift(op, W, n, form, cs):
    """Structured (hi<<d)|low data hitting every rounding class. Returns (a, shamt)."""
    nar = op in NARROW
    WW = 2 * W if nar else W
    MW = (1 << WW) - 1
    D = [0, 1, 2, 3, W - 1, WW - 1, WW - 2, rng.randrange(WW), rng.randrange(WW), W if nar else 1]
    a, b = [], []
    for i in range(n):
        d = D[(i + cs) % len(D)]
        dd = d & (WW - 1)
        raw = d
        if rng.random() < 0.25:
            raw = d | (rng.choice([1, 3]) << (WW.bit_length() - 1))  # high junk bits, must be masked
            if form in ("vi", "wi"):
                raw = d
        low = rng.choice([0, (1 << (dd - 1)) if dd else 0, ((1 << (dd - 1)) | 1) if dd else 0,
                          ((1 << (dd - 1)) - 1) if dd else 0, (1 << dd) - 1,
                          rng.getrandbits(dd) if dd else 0])
        if nar:
            hi = rng.choice([0, 1, (1 << W) - 1, (1 << W) - 2, (1 << (W - 1)) - 1, (1 << (W - 1)),
                             -1, -2, -(1 << (W - 1)), -(1 << (W - 1)) - 1, (1 << (W - 1)) - 2,
                             rng.getrandbits(W)])
        else:
            hi = rng.choice([0, 1, ((1 << (W - dd)) - 1), -1, rng.getrandbits(max(W - dd, 1))])
        a.append(((hi << dd) | low) & MW)
        b.append(raw)
    return a, b


# ----------------------------------------------------------------- emitter
class Emit:
    def __init__(self, fname, desc):
        self.fname = fname
        self.desc = desc
        self.code = []
        self.data = []
        self.idx = 0
        self.sat_state = 0
        self.mode_cnt = {}

    def meth(self, op, mode):
        c = self.mode_cnt.get((op, mode), 0)
        self.mode_cnt[(op, mode)] = c + 1
        return METHODS[c % 4]

    def case(self, steps, W, form_of, vs2, vs1, scalar=None, Ld=1, vl=None, mask=None,
             vstart=0, preload=None, clear=True, desc="", garbage=False):
        """steps: list of (op, mode, method). form_of: dict-less -> same form for steps.
        vs2/vs1: element lists (a:W or 2W for narrow). scalar: value for vx/vi forms."""
        form = form_of
        nar = steps[0][0] in NARROW
        DB = int(16 * Ld)
        nel = DB // (W // 8)
        WA = 2 * W if nar else W
        vl = nel if vl is None else vl
        idx = self.idx
        self.idx += 1
        tn = 3 * idx + 1
        assert 3 * idx + 3 < 2000
        ldesc = {1: "m1", 2: "m2", 4: "m4", 0.5: "mf2"}[Ld]
        vt = "e%d,%s,tu,mu" % (W, ldesc)
        c = self.code
        c.append("        /* case %d: %s %s.%s e%d %s */" % (idx, desc, steps[0][0], form, W, ldesc))
        c.append("        la      a0, c%d" % idx)
        # mask
        if mask is not None:
            c.append("        vsetivli zero, 1, e64, m1, ta, ma")
            c.append("        li      t0, 0x%x" % mask)
            c.append("        vmv.s.x v0, t0")
        c.append("        li      a3, %d" % nel)
        c.append("        vsetvli t0, a3, %s" % vt)
        ew2 = WA
        VB = len(pack(vs2, WA))
        c.append("        vle%d.v v16, (a0)" % ew2)
        c.append("        addi    a0, a0, %d" % VB)
        vv = form in ("vv", "wv")
        if vv:
            c.append("        vle%d.v v24, (a0)" % W)
            c.append("        addi    a0, a0, %d" % DB)
        if preload is not None:
            for k in range(len(steps)):
                c.append("        vle%d.v v%d, (a0)" % (W, 8 + k * (1 if Ld <= 1 else int(Ld))))
            c.append("        addi    a0, a0, %d" % DB)
        if form in ("vx", "wx"):
            sv = scalar & ((1 << W) - 1)
            ext = sgn(sv, W) & ((1 << 64) - 1)
            if garbage and W < 64:
                ext = (ext & ((1 << W) - 1)) | (rng.getrandbits(64 - W) << W)
            c.append("        li      a4, 0x%x" % ext)
        if vl != nel:
            c.append("        li      a3, %d" % vl)
            c.append("        vsetvli t0, a3, %s" % vt)
        if clear:
            c.append("        csrwi   vxsat, 0")
            self.sat_state = 0
        state = self.sat_state
        self.sat_state_pre = 0
        results = []
        # expected data
        for k, (op, mode, method) in enumerate(steps):
            if method == "csrwi":
                c.append("        csrwi   vxrm, %d" % mode)
            elif method == "csrw_reg":
                c.append("        li      s2, %d" % mode)
                c.append("        csrw    vxrm, s2")
            elif method == "vcsr":
                c.append("        li      s2, %d" % (mode << 1))
                c.append("        csrw    vcsr, s2")
                state = 0
            elif method == "vcsr_sat1":
                c.append("        csrwi   vcsr, %d" % ((mode << 1) | 1))
                state = 1
            if vstart and k == 0:
                c.append("        csrwi   vstart, %d" % vstart)
            vd = 8 + k * (1 if Ld <= 1 else int(Ld))
            if form in ("vv", "wv"):
                opnd = "v24"
            elif form in ("vx", "wx"):
                opnd = "a4"
            else:
                opnd = str(scalar)
            c.append("        %s.%s v%d, v16, %s%s" % (op, form, vd, opnd, ", v0.t" if mask is not None else ""))
            # model
            res = list(preload) if preload is not None else [0] * nel
            sat = 0
            for i in range(nel):
                act = vstart <= i < vl and (mask is None or (mask >> i) & 1)
                if not act:
                    continue
                bb = vs1[i] if vv else scalar
                r, s = elem(op, W, vs2[i], bb, mode)
                res[i] = r
                sat |= s
            results.append(pack(res, W))
            state |= sat
            lastmode = mode
        if vstart:
            # vstart!=0 on arith ops is implementation-defined (spike: illegal-instr trap).
            # Trap handler is in skip mode: if the op trapped, drop this case's checks.
            c.append("        la      t5, trap_count")
            c.append("        ld      t5, 0(t5)")
            c.append("        bnez    t5, 6f")
        # CSR checks
        c.append("        CHECK_CSR_EQ vxsat, %d, %d" % (state, tn + 1))
        c.append("        CHECK_CSR_EQ vcsr, %d, %d" % ((lastmode << 1) | state, tn + 2))
        self.sat_state = state
        if vl != nel:
            c.append("        li      a3, %d" % nel)
            c.append("        vsetvli t0, a3, %s" % vt)
        c.append("        la      a5, obuf")
        for k in range(len(steps)):
            vd = 8 + k * (1 if Ld <= 1 else int(Ld))
            c.append("        vse%d.v v%d, (a5)" % (W, vd))
            c.append("        addi    a5, a5, %d" % DB)
        c.append("        la      a1, obuf")
        c.append("        CHECK_BUF_EQ_D a1, a0, %d, %d" % (len(steps) * DB // 8, tn))
        if vstart:
            c.append("        j       5f")
            c.append("6:      csrwi   vstart, 0")
            c.append("        la      t5, trap_count")
            c.append("        sd      zero, 0(t5)")
            c.append("        csrwi   vxsat, 0")
            c.append("5:")
        # data block
        d = ["        .align 4", "c%d:" % idx, "        .dword " + dwords(pack(vs2, WA))]
        if vv:
            d.append("        .dword " + dwords(pack(vs1, W)))
        if preload is not None:
            d.append("        .dword " + dwords(pack(preload, W)))
        d.append("        .dword " + dwords(b"".join(results)))
        self.data += d
        return sum(1 for _ in results)

    def write(self):
        path = os.path.join(OUT, self.fname)
        with open(path, "w") as f:
            f.write("/* %s\n * GENERATED by gen/gen_vxrm_tests.py -- do not edit by hand.\n"
                    " * Failure testnum = 3*case+1 (data), +2 (vxsat), +3 (vcsr).\n */\n" % self.desc)
            f.write('#include "../common/rvv_test.h"\n\nRVV_TEST_BEGIN\n')
            f.write("\n".join(self.code))
            f.write("\n        PASS\nRVV_TEST_END\n\n        .data\n")
            f.write("\n".join(self.data))
            f.write("\n        .align 4\nobuf:   .fill 512, 1, 0\n")
        print("wrote", path, "cases=", self.idx)


# ----------------------------------------------------------------- generators
def sweep(fname, desc, ops, forms_of, sews_of, Ld=1):
    E = Emit(fname, desc)
    cs = 0
    for op in ops:
        for W in sews_of(op):
            for form in forms_of(op):
                for mode in range(4):
                    cs += 1
                    nar = op in NARROW
                    nel = int(16 * (0.5 if nar else 1)) // (W // 8)
                    if nar:
                        nel = 8 // (W // 8)
                    method = E.meth(op, mode)
                    if op in SHIFTY:
                        a, b = gen_shift(op, W, nel, form, cs)
                    else:
                        a, b = gen_ab(op, W, nel, form, cs)
                    scalar = None
                    if form in ("vx", "wx", "vi", "wi"):
                        if form in ("vi", "wi"):
                            scalar = rng.choice([0, 1, 2, 5, 7, 13, 15, 16, 31]) if op in SHIFTY else rng.randrange(-16, 16)
                            # ops with simm5: vsaddu/vsadd vi only
                        elif op in SHIFTY:
                            scalar = b[0]
                        else:
                            scalar = b[0]
                        b = [scalar] * nel
                        if form in ("vi", "wi") and op not in SHIFTY:
                            b = [scalar & ((1 << W) - 1)] * nel
                    # model needs vs2 elements; for vi forms with simm: model uses b elements
                    LdD = 0.5 if nar else 1
                    E.case_vi(op, form, W, mode, method, a, b, scalar, LdD)
    E.write()


def _case_vi(self, op, form, W, mode, method, a, b, scalar, Ld):
    # for vi/vx forms the model reads `scalar`; emit imm text through scalar
    if form in ("vi", "wi") and op not in SHIFTY:
        self.case([(op, mode, method)], W, form, a, b, scalar=scalar, Ld=Ld, desc="m%d" % mode)
    else:
        self.case([(op, mode, method)], W, form, a, b, scalar=scalar, Ld=Ld, desc="m%d" % mode,
                  garbage=(form in ("vx", "wx") and rng.random() < 0.4))


Emit.case_vi = _case_vi


def main():
    S4 = lambda op: [8, 16, 32, 64]
    S3 = lambda op: [8, 16, 32]
    vvx = lambda op: ["vv", "vx"]
    vvxi = lambda op: ["vv", "vx", "vi"]
    wvxi = lambda op: ["wv", "wx", "wi"]
    sweep("vxrm_aadd.S", "vaaddu/vaadd .vv/.vx, e8..e64, all 4 vxrm modes, set via csrwi vxrm / csrw vxrm / csrw vcsr.",
          ["vaaddu", "vaadd"], vvx, S4)
    sweep("vxrm_asub.S", "vasubu/vasub .vv/.vx, e8..e64, all 4 vxrm modes, set via csrwi vxrm / csrw vxrm / csrw vcsr.",
          ["vasubu", "vasub"], vvx, S4)
    sweep("vxrm_smul.S", "vsmul .vv/.vx, e8..e64, all 4 vxrm modes (incl. min*min saturation).",
          ["vsmul"], vvx, S4)
    sweep("vxrm_ssr.S", "vssrl/vssra .vv/.vx/.vi, e8..e64, all 4 vxrm modes, structured rounding data.",
          ["vssrl", "vssra"], vvxi, S4)
    sweep("vxrm_nclip.S", "vnclipu/vnclip .wv/.wx/.wi, dest e8/e16/e32, all 4 vxrm modes, round-into-saturation.",
          list(NARROW), wvxi, S3)
    gen_sat()
    gen_b2b()


def sat_vec(op, W, form, n, want, scalar_hint=None):
    """Return (a, b, scalar) with element i saturating iff want[i]. mode fixed 0 for sat check."""
    nar = op in NARROW
    WA = 2 * W if nar else W
    V = vals(W)
    VA = vals(WA)
    if nar:
        # structured candidates
        def cand_a():
            d = rng.randrange(2 * W)
            hi = rng.choice([0, 1, (1 << W) - 1, (1 << (W - 1)) - 1, (1 << (W - 1)), -1, -(1 << (W - 1)), rng.getrandbits(W)])
            return ((hi << d) | rng.getrandbits(d) if d else hi) & ((1 << WA) - 1)
    else:
        def cand_a():
            return rng.choice(V) if rng.random() < 0.8 else rng.getrandbits(W)
    scalar_forms = form in ("vx", "vi", "wx", "wi")
    for _ in range(100000):
        if scalar_forms:
            if form in ("vi", "wi"):
                sc = rng.randrange(-16, 16) if op not in SHIFTY else rng.randrange(32)
                bsc = sc & ((1 << W) - 1) if op not in SHIFTY else sc
            else:
                sc = rng.choice(V) if op not in NARROW else rng.randrange(2 * W)
                bsc = sc
        a, b = [], []
        ok = True
        for i in range(n):
            for _t in range(5000):
                x = cand_a()
                if nar and not scalar_forms:
                    y = rng.randrange(2 * W)
                else:
                    y = None if scalar_forms else rng.choice(V)
                bb = bsc if scalar_forms else y
                s = elem(op, W, x, bb, 0)[1]
                if s == want[i]:
                    break
            else:
                ok = False
                break
            a.append(x)
            b.append(bb)
        if ok:
            return a, b, (sc if scalar_forms else None)
    raise RuntimeError("no sat vec %s %s %d" % (op, form, W))


def gen_sat():
    E = Emit("vxsat_sat.S", "vxsat set on saturation / sticky / cleared by csr writes for all saturating ops; vcsr/vxsat CSR semantics.")
    E2 = Emit("vxsat_mask_tail.S", "vxsat NOT set by saturation in masked-off or tail elements; LMUL>1 accumulation.")
    E3 = Emit("vxsat_vstart.S", "vxsat NOT set by saturation in elements < vstart (trap-tolerant: vstart!=0 on arith may be illegal).")
    E3.code.append("        SET_TRAP_SKIP 1")
    E4 = Emit("vxsat_nclip_hi.S", "vnclip/vnclipu: saturation only in an UPPER-half destination element (2nd narrowing iteration) sets vxsat; same element masked off / beyond vl does not.")
    SOPS = [("vsaddu", ["vv", "vx", "vi"]), ("vsadd", ["vv", "vx", "vi"]), ("vssubu", ["vv", "vx"]),
            ("vssub", ["vv", "vx"]), ("vsmul", ["vv", "vx"]), ("vnclipu", ["wv", "wx", "wi"]),
            ("vnclip", ["wv", "wx", "wi"])]

    def nelof(op, W):
        return (8 if op in NARROW else 16) // (W // 8)

    def run(op, W, form, want, EE=None, **kw):
        EE = EE or E
        n = nelof(op, W)
        a, b, sc = sat_vec(op, W, form, n, want)
        Ld = 0.5 if op in NARROW else 1
        mode = rng.randrange(4)
        return EE.case([(op, mode, kw.pop("method", "csrwi"))], W, form, a, b, scalar=sc, Ld=Ld, **kw)

    cs = 0
    for op, forms in SOPS:
        for W in ([8, 16, 32] if op in NARROW else [8, 16, 32, 64]):
            n = nelof(op, W)
            for form in forms:
                nv = (form in ("vv", "wv"))
                # all-saturate -> sat=1 ; none -> sat=0 (clear first) ; then sticky across non-sat
                want_all = [1] * n
                want_some = [1 if i % 2 else 0 for i in range(n)]
                want_none = [0] * n
                run(op, W, form, want_some, desc="sat-some", method="csrwi")
                run(op, W, form, want_none, desc="nosat-clear", method="csrw_reg")
                run(op, W, form, want_some, desc="sat-vcsr", method="vcsr")
                # sticky: previous case left vxsat=1; do not clear, non-saturating op, still 1
                run(op, W, form, want_none, desc="sticky", clear=False, method="csrwi")
    # masked / tail / vstart: saturating elements only in inactive positions -> vxsat stays 0
    for op, forms in SOPS:
        for W in ([8, 16, 32] if op in NARROW else [8, 16, 32, 64]):
            form = forms[0]
            n = nelof(op, W)
            Wd = W
            pre = [(0x1111111111111111 * (i + 1)) & ((1 << W) - 1) for i in range(n)]
            # mask: even elements active, odd saturate
            want = [i % 2 for i in range(n)]
            msk = sum(1 << i for i in range(n) if i % 2 == 0)
            run(op, W, form, want, E2, desc="masked-off sat", mask=msk, preload=pre)
            # same data, complementary mask -> saturating active -> sat=1
            want2 = [i % 2 for i in range(n)]
            run(op, W, form, want2, E2, desc="masked-on sat", mask=(~msk) & ((1 << n) - 1), preload=pre)
            # tail: elements >= vl saturate. vl = n//2
            vlh = n // 2
            want3 = [1 if i >= vlh else 0 for i in range(n)]
            run(op, W, form, want3, E2, desc="tail sat", vl=vlh, preload=pre)
            # vl includes saturation -> 1
            want4 = [1 if i == vlh - 1 else 0 for i in range(n)]
            run(op, W, form, want4, E2, desc="in-vl sat", vl=vlh, preload=pre)
            # vstart: elements < vstart saturate
            vs = n // 2
            want5 = [1 if i < vs else 0 for i in range(n)]
            run(op, W, form, want5, E3, desc="prestart sat", vstart=vs, preload=pre)
            want6 = [1 if i == vs else 0 for i in range(n)]
            run(op, W, form, want6, E3, desc="post-vstart sat", vstart=vs, preload=pre)
    # LMUL>1: saturation only in the high part (multi-uop accumulation) and masked off / tail
    for op in ("vsaddu", "vsadd", "vssub", "vsmul"):
        for Ld in (2, 4):
            for W in (8, 32, 64):
                n = int(16 * Ld) // (W // 8)
                want = [1 if i == n - 1 else 0 for i in range(n)]
                a, b, sc = sat_vec(op, W, "vv", n, want)
                E2.case([(op, 1, "csrwi")], W, "vv", a, b, Ld=Ld, desc="lmul hi-elem sat")
                # same data, last element masked off -> no sat
                msk = ((1 << n) - 1) & ~(1 << (n - 1)) if n <= 64 else None
                pre = [(0x0101010101010101 * 3 * (i + 1)) & ((1 << W) - 1) for i in range(n)]
                E2.case([(op, 2, "csrwi")], W, "vv", a, b, Ld=Ld, mask=msk, preload=pre, desc="lmul hi-elem masked")
                E2.case([(op, 3, "csrwi")], W, "vv", a, b, Ld=Ld, vl=n - 1, preload=pre, desc="lmul hi-elem tail")
    for W in (8, 16, 32):
        for Ld in (1, 2):
            op = "vnclipu"
            n = int(16 * Ld) // (W // 8)
            want = [1 if i == n - 1 else 0 for i in range(n)]
            # narrow: dest LMUL Ld, wide 2*Ld
            a, b, sc = sat_vec(op, W, "wv", n, want)
            E2.case([(op, 0, "csrwi")], W, "wv", a, b, Ld=Ld, desc="narrow lmul hi sat")
            E2.case([(op, 0, "csrwi")], W, "wv", a, b, Ld=Ld, vl=n - 1,
                   preload=[1] * n, desc="narrow lmul tail")
    # vnclip[u] regression (upper-half destination elements, second narrowing iteration):
    # dest m1, source m2 -> elements [0, n/2) come from iteration 0, [n/2, n) from iteration 1.
    for op in ("vnclipu", "vnclip"):
        for W in (8, 16, 32):
            n = 16 // (W // 8)
            half = n // 2
            pre = [(0x1111111111111111 * (i + 1)) & ((1 << W) - 1) for i in range(n)]
            full = (1 << n) - 1
            for el in sorted({half, n - 1}):
                want = [1 if i == el else 0 for i in range(n)]
                a, b, sc = sat_vec(op, W, "wv", n, want)
                E4.case([(op, 0, "csrwi")], W, "wv", a, b, Ld=1, desc="upper-only sat el%d" % el)
                # same data, that element masked off, everything else active -> vxsat stays 0
                E4.case([(op, 1, "csrwi")], W, "wv", a, b, Ld=1, mask=full & ~(1 << el), preload=pre,
                        desc="upper-only sat el%d masked-off" % el)
                # only that element active -> vxsat = 1
                E4.case([(op, 2, "csrwi")], W, "wv", a, b, Ld=1, mask=1 << el, preload=pre,
                        desc="upper-only sat el%d only-active" % el)
                # lower half active only (upper half masked) -> 0
                E4.case([(op, 3, "csrwi")], W, "wv", a, b, Ld=1, mask=(1 << half) - 1, preload=pre,
                        desc="upper-only sat el%d upper-half masked" % el)
                # element beyond vl (tail) -> 0
                E4.case([(op, 0, "csrwi")], W, "wv", a, b, Ld=1, vl=el, preload=pre,
                        desc="upper-only sat el%d tail" % el)
    # explicit CSR semantics
    raw = E.code
    raw.append("        /* explicit vxsat / vxrm / vcsr CSR semantics */")
    raw += [
        "        csrwi   vxsat, 1", "        CHECK_CSR_EQ vcsr, 1, 2001",
        "        csrwi   vxrm, 3", "        CHECK_CSR_EQ vcsr, 7, 2002",
        "        CHECK_CSR_EQ vxsat, 1, 2003", "        CHECK_CSR_EQ vxrm, 3, 2004",
        "        csrwi   vxsat, 0", "        CHECK_CSR_EQ vcsr, 6, 2005",
        "        csrwi   vcsr, 5", "        CHECK_CSR_EQ vxrm, 2, 2006", "        CHECK_CSR_EQ vxsat, 1, 2007",
        "        csrwi   vxrm, 1", "        CHECK_CSR_EQ vcsr, 3, 2008",
        "        li      t0, 0", "        csrw    vcsr, t0", "        CHECK_CSR_EQ vxsat, 0, 2009",
        "        CHECK_CSR_EQ vxrm, 0, 2010",
    ]
    E.write()
    E2.write()
    E3.write()
    E4.write()


def gen_b2b():
    E = Emit("vxrm_b2b.S", "Back-to-back vxrm switching (csrwi/csrw vcsr) between consecutive vector ops, no fences.")
    seqs = [[0, 1, 2, 3], [3, 2, 1, 0], [0, 1, 2, 3, 0, 1, 2, 3], [2, 2, 0, 3, 3, 1, 0, 2]]
    items = [("vaaddu", "vv", 8), ("vaaddu", "vx", 32), ("vaadd", "vv", 16), ("vasubu", "vv", 64),
             ("vasub", "vx", 8), ("vsmul", "vv", 32), ("vsmul", "vx", 16), ("vssrl", "vi", 16),
             ("vssra", "vx", 64), ("vssra", "vi", 8), ("vssrl", "vv", 32),
             ("vnclipu", "wi", 16), ("vnclip", "wx", 8), ("vnclip", "wv", 32), ("vnclipu", "wv", 8)]
    cs = 0
    for (op, form, W) in items:
        for si, seq in enumerate(seqs):
            cs += 1
            nar = op in NARROW
            n = (8 if nar else 16) // (W // 8)
            if op in SHIFTY:
                a, b = gen_shift(op, W, n, form, cs)
            else:
                a, b = gen_ab(op, W, n, form, cs)
            sc = None
            if form in ("vx", "wx"):
                sc = b[0]
                b = [sc] * n
            elif form in ("vi", "wi"):
                sc = rng.choice([1, 2, 3, 5, 7, 13, 31])
                b = [sc] * n
            # methods: csrwi for even seqs, vcsr for odd, alternate within seq 2
            steps = []
            for k, m in enumerate(seq):
                method = "csrwi" if (si % 2 == 0 and k % 3 != 2) else "vcsr"
                if si == 3 and k % 2:
                    method = "csrw_reg"
                steps.append((op, m, method))
            E.case(steps, W, form, a, b, scalar=sc, Ld=0.5 if nar else 1, desc="b2b seq%d" % si)
    E.write()


if __name__ == "__main__":
    main()
