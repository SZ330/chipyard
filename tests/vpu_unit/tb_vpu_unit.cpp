// Verilator unit testbench: drives vpu_unit_top (tt_vec_idp) against rvv_fx_ref.h.
//
// Ops driven (vv / wv forms; vx/vi use the same datapath with a different src1 source):
//   vaaddu vaadd vasubu vasub vsmul vssrl vssra vnclipu vnclip vsaddu vsadd vssubu vssub
// For every op x vxrm 0..3 x SEW the result data AND the saturation flag (o_sat_2a, a single
// OR over all lanes of one instruction) are compared with rvv_fx_ref.h.  Saturating ops are
// additionally run one element at a time (rotating the lane) so a per-lane sat bug cannot hide
// behind another lane's flag.  Narrowing ops (SEW = destination width) are run for both
// iterations (i_iter = 0/1: shift amounts come from the low/high half of vs1).
#include <cstdio>
#include <cstdint>
#include <cstdlib>
#include <vector>
#include <functional>
#include <map>
#include <string>
#include "Vvpu_unit_top.h"
#include "verilated.h"
#include "rvv_fx_ref.h"

static const int VLEN = 256;
static Vvpu_unit_top* top;
static unsigned long passed = 0, failed = 0, skipped = 0;
static std::map<std::string, unsigned long> fail_by;
static unsigned long maxprint = 40;
static int cur_lane;

static void tick() {
  top->i_clk = 0; top->eval();
  top->i_clk = 1; top->eval();
}

static void set_elem(uint32_t* w, int width, int i, u128 v) {
  int bit = i * width;
  for (int b = 0; b < width; b += 8) {
    int pos = bit + b;
    w[pos / 32] = (w[pos / 32] & ~(0xffu << (pos % 32))) | (((uint32_t)(v >> b) & 0xff) << (pos % 32));
  }
}
static uint64_t get_elem(const uint32_t* w, int sew, int i) {
  uint64_t v = 0;
  int bit = i * sew;
  for (int b = 0; b < sew; b += 8) {
    int pos = bit + b;
    v |= (uint64_t)((w[pos / 32] >> (pos % 32)) & 0xff) << b;
  }
  return v;
}


struct Case { u128 a; uint64_t b; };   // a = vs2 element (2*SEW wide for narrowing), b = vs1 element
typedef FxResult (*RefFn)(int, u128, uint64_t, int);
enum Kind { ARITH, SHIFT, NCLIP };

#define W64(f) [](int s, u128 a, uint64_t b, int x) { return f(s, (uint64_t)a, b, x); }
struct Op {
  const char* name;
  uint32_t funct6, funct3;                      // vv-form encoding
  RefFn ref;
  Kind kind;
  unsigned vxrm_mask;                           // vxrm modes enabled for this op (bit i = vxrm i)
  unsigned sew_mask;                            // bit i = SEW 8<<i enabled (SEW = destination SEW)
  bool single_lane;                             // also run one element at a time (sat ops)
  bool data_1a;                                 // result is taken from stage 1a (non-rounding adds), else 2a
};

// a = vs2, b = vs1 (RVV operand order).
static const Op kOps[] = {
  { "vaaddu",  0x08, 2, W64(ref_vaaddu),  ARITH, 0xf, 0xf, false , false },
  { "vaadd",   0x09, 2, W64(ref_vaadd),   ARITH, 0xf, 0xf, false , false },
  { "vasubu",  0x0a, 2, W64(ref_vasubu),  ARITH, 0xf, 0xf, false , false },
  { "vasub",   0x0b, 2, W64(ref_vasub),   ARITH, 0xf, 0xf, false , false },
  { "vsmul",   0x27, 0, W64(ref_vsmul),   ARITH, 0xf, 0xf, true  , false },
  { "vssrl",   0x2a, 0, W64(ref_vssrl),   SHIFT, 0xf, 0xf, false , false },
  { "vssra",   0x2b, 0, W64(ref_vssra),   SHIFT, 0xf, 0xf, false , false },
  { "vnclipu", 0x2e, 0, ref_vnclipu,      NCLIP, 0xf, 0x7, true  , false },
  { "vnclip",  0x2f, 0, ref_vnclip,       NCLIP, 0xf, 0x7, true  , false },
  { "vsaddu",  0x20, 0, W64(ref_vsaddu),  ARITH, 0xf, 0xf, true  , true  },
  { "vsadd",   0x21, 0, W64(ref_vsadd),   ARITH, 0xf, 0xf, true  , true  },
  { "vssubu",  0x22, 0, W64(ref_vssubu),  ARITH, 0xf, 0xf, true  , true  },
  { "vssub",   0x23, 0, W64(ref_vssub),   ARITH, 0xf, 0xf, true  , true  },
};

static uint64_t xs_state;
static uint64_t xs() { xs_state ^= xs_state << 13; xs_state ^= xs_state >> 7; xs_state ^= xs_state << 17; return xs_state; }
static u128 xs128() { return ((u128)xs() << 64) | xs(); }

static std::vector<Case> gen_arith(int sew) {
  uint64_t M = sew_mask(sew), msb = 1ull << (sew - 1);
  std::vector<uint64_t> iv = { 0, 1, 2, 3, M, M - 1, msb, msb - 1, msb + 1, msb - 2, 0x55 & M, 0xaa & M, 5, 7, M - 2 };
  std::vector<Case> out;
  for (uint64_t a : iv) for (uint64_t b : iv) out.push_back({a, b});
  // exact-tie products for vsmul: a * 2^k
  for (uint64_t a : iv) for (int k = 0; k < sew; k++) { out.push_back({a, (1ull << k) & M}); out.push_back({(1ull << k) & M, a}); }
  xs_state = 0x9e3779b97f4a7c15ull ^ (uint64_t)sew;
  for (int i = 0; i < 256; i++) { uint64_t a = xs() & M; out.push_back({a, xs() & M}); }
  return out;
}

// (t << d) + frac patterns around rounding ties and saturation boundaries.
// width = value width (SEW for vssr*, 2*SEW for vnclip*); k_fixed > 0 pins the retained-bit
// count to the destination SEW (vnclip), else k = width - d.
static std::vector<Case> gen_shift(int sew, bool wide) {
  int W = wide ? 2 * sew : sew, lg = wide ? __builtin_ctz(2 * sew) : __builtin_ctz(sew);
  u128 WM = (W == 128) ? ~(u128)0 : (((u128)1 << W) - 1);
  std::vector<Case> out;
  xs_state = 0x1234567899abcdefull ^ (uint64_t)W;
  for (int d = 0; d < W; d++) {
    int k = wide ? sew : (W - d);
    if (k < 1) k = 1;
    s128 P = (s128)1 << k, H = (s128)1 << (k - 1);
    std::vector<s128> ts = { 0, 1, 2, 3, -1, -2, P - 1, P - 2, P, P + 1, H - 1, H, H + 1, -H, -H - 1, -H + 1, -P, -P + 1 };
    u128 tie = d ? ((u128)1 << (d - 1)) : 0, low = d ? (((u128)1 << d) - 1) : 0;
    std::vector<u128> fr = { 0, 1 & low, tie, tie + (d >= 2 ? 1 : 0), tie - (d >= 1 ? 1 : 0), low, low - (d >= 1 ? 1 : 0), (u128)xs() & low };
    for (s128 t : ts) for (u128 f : fr) {
      u128 v = (((u128)t << d) + (f & low)) & WM;
      uint64_t hi = (xs() & 1) ? ((xs() << lg) & sew_mask(sew)) : 0;     // upper (ignored) shift-amount bits
      out.push_back({v, ((uint64_t)d | hi) & sew_mask(sew)});
    }
  }
  for (int i = 0; i < 256; i++) out.push_back({xs128() & WM, xs() & sew_mask(sew)});
  return out;
}

static void report(const Op& op, const char* tag, int sew, int vxrm, int iter, u128 a, uint64_t b, const char* what,
                   unsigned long long exp, unsigned long long got) {
  failed++;
  { char k[96]; snprintf(k, sizeof k, "%s%s e%d vxrm=%d %s", op.name, tag, sew, vxrm, what); fail_by[k]++; }
  if (failed <= maxprint)
    printf("FAIL %s%s e%d vxrm=%d iter=%d lane=%d vs2=0x%016llx%016llx vs1=0x%llx %s expected=0x%llx got=0x%llx\n", op.name, tag, sew, vxrm, iter, cur_lane,
           (unsigned long long)(a >> 64), (unsigned long long)a, (unsigned long long)b, what, exp, got);
}

// Drive one instruction with the cases[idx[0..n)) in consecutive lanes and check data + sat flag.
static void run_batch(const Op& op, int sewi, int vxrm, int iter, const std::vector<Case>& cs, const std::vector<int>& lane_of,
                      const std::vector<size_t>& idx, const char* tag) {
  int sew = 8 << sewi, nrw = op.kind == NCLIP;
  int lanes = nrw ? VLEN / (2 * sew) : VLEN / sew;
  uint32_t instr = (op.funct6 << 26) | (1u << 25) | (2u << 20) | (1u << 15) | (op.funct3 << 12) | (3u << 7) | 0x57;
  top->i_en = 1; top->i_instrn = instr; top->i_vxrm = vxrm; top->i_vsew = sewi; top->i_lmul = 0; top->i_iter = iter;
  top->i_mask = ~0u;
  for (int w = 0; w < VLEN / 32; w++) { top->i_src1[w] = 0; top->i_src2[w] = 0; }
  if (nrw)   // the half of vs1 not selected by this iteration holds junk shift amounts
    for (int l = 0; l < lanes; l++) set_elem(top->i_src1, sew, (1 - iter) * lanes + l, xs() & sew_mask(sew));
  for (size_t j = 0; j < idx.size(); j++) {
    int l = lane_of[j];
    set_elem(top->i_src2, nrw ? 2 * sew : sew, l, cs[idx[j]].a);
    set_elem(top->i_src1, sew, nrw ? iter * lanes + l : l, cs[idx[j]].b);
  }
  tick();            // 0a -> 1a
  top->i_en = 0;
  top->eval();
  uint32_t d1a[VLEN / 32];
  for (int w = 0; w < VLEN / 32; w++) d1a[w] = top->o_data_1a[w];
  tick();            // 1a -> 2a
  top->eval();
  bool exp_sat = false;
  for (size_t j = 0; j < idx.size(); j++) {
    const Case& c = cs[idx[j]];
    FxResult exp = op.ref(sew, c.a, c.b, vxrm);
    exp_sat |= exp.sat;
    cur_lane = lane_of[j];
    uint64_t got = (uint64_t)get_elem(op.data_1a ? d1a : top->o_data_2a, sew, lane_of[j]);
    unsigned got_sat = (top->o_sat_elem_2a >> lane_of[j]) & 1;
    if (got_sat == (unsigned)exp.sat) passed++; else report(op, tag, sew, vxrm, iter, c.a, c.b, "sat_elem", exp.sat, got_sat);
    if (got == exp.val) passed++; else report(op, tag, sew, vxrm, iter, c.a, c.b, "data", exp.val, got);
  }
  { unsigned long long extra = 0; for (int l = 0; l < VLEN / sew; l++) { bool used = false; for (size_t j = 0; j < idx.size(); j++) used |= lane_of[j] == l; if (!used) extra |= (unsigned long long)((top->o_sat_elem_2a >> l) & 1) << l; }
    if (extra) report(op, tag, sew, vxrm, iter, cs[idx[0]].a, cs[idx[0]].b, "sat_elem_unused", 0, extra); else passed++; }
  if ((bool)top->o_sat_2a == exp_sat) passed++;
  else report(op, tag, sew, vxrm, iter, cs[idx[0]].a, cs[idx[0]].b, "sat", exp_sat, top->o_sat_2a);
  tick(); tick();    // drain
}

static void run_op(const Op& op, int sewi, int vxrm) {
  int sew = 8 << sewi;
  int nrw = op.kind == NCLIP;
  int lanes = nrw ? VLEN / (2 * sew) : VLEN / sew;
  std::vector<Case> cs = op.kind == ARITH ? gen_arith(sew) : gen_shift(sew, nrw);
  for (int iter = 0; iter < (nrw ? 2 : 1); iter++)
    for (size_t base = 0; base < cs.size(); base += lanes) {
      std::vector<size_t> idx; std::vector<int> ln;
      for (int l = 0; l < lanes && base + l < cs.size(); l++) { idx.push_back(base + l); ln.push_back(l); }
      run_batch(op, sewi, vxrm, iter, cs, ln, idx, "");
    }
  if (op.single_lane)
    for (size_t i = 0; i < cs.size(); i++)
      run_batch(op, sewi, vxrm, (int)(i / lanes) & nrw, cs, {(int)(i % lanes)}, {i}, "[1lane]");
}

int main(int argc, char** argv) {
  Verilated::commandArgs(argc, argv);
  for (int i = 1; i < argc; i++) if (sscanf(argv[i], "+maxprint=%lu", &maxprint) == 1) {}   // e.g. make UT_ARGS=+maxprint=100000
  top = new Vvpu_unit_top;
  top->i_en = 0; top->i_reset_n = 0; top->i_clk = 0; top->i_iter = 0;
  for (int i = 0; i < 4; i++) tick();
  top->i_reset_n = 1;
  for (int i = 0; i < 4; i++) tick();

  for (const Op& op : kOps)
    for (int vxrm = 0; vxrm < 4; vxrm++) {
      if (!(op.vxrm_mask & (1u << vxrm))) { skipped++; continue; }
      for (int s = 0; s < 4; s++) {
        if (!(op.sew_mask & (1u << s))) continue;
        run_op(op, s, vxrm);
      }
    }
  printf("(%lu op/vxrm combinations skipped)\n", skipped);
  for (auto& kv : fail_by) printf("  failures: %-40s %lu\n", kv.first.c_str(), kv.second);
  printf("TESTS passed=%lu failed=%lu\n", passed, failed);
  delete top;
  return failed ? 1 : 0;
}
