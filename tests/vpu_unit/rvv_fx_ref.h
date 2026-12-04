// Exact C++ reference model for RVV 1.0 fixed-point operations (specs/VXRM_SPEC.md §2).
// Values are carried as 128-bit two's-complement patterns so every intermediate
// (SEW+1 sums, 2*SEW products, 2*SEW narrowing sources) is exact for SEW<=64.
#pragma once
#include <cstdint>

typedef unsigned __int128 u128;
typedef __int128 s128;

struct FxResult { uint64_t val; bool sat; };

static inline uint64_t sew_mask(int sew) { return sew == 64 ? ~0ull : ((1ull << sew) - 1); }

// sign-extend the low `sew` bits of x
static inline s128 sext(uint64_t x, int sew) {
  x &= sew_mask(sew);
  return (s128)(int64_t)(sew == 64 ? x : ((x ^ (1ull << (sew - 1))) - (1ull << (sew - 1))));
}

static inline unsigned bit_at(u128 v, int i) { return i < 0 ? 0 : (unsigned)((v >> i) & 1); }
// OR-reduction of v[hi:0]; 0 when hi < 0
static inline unsigned or_low(u128 v, int hi) {
  if (hi < 0) return 0;
  u128 m = (hi >= 127) ? ~(u128)0 : (((u128)1 << (hi + 1)) - 1);
  return (v & m) != 0;
}

// Rounding increment r for (v >> d), RVV 1.0 Table 4 / VXRM_SPEC §2.
//   vxrm 0 rnu: v[d-1]
//   vxrm 1 rne: v[d-1] & (|v[d-2:0] | v[d])
//   vxrm 2 rdn: 0
//   vxrm 3 rod: ~v[d] & |v[d-1:0]
static inline unsigned round_inc(u128 v, int d, int vxrm) {
  if (d == 0) return 0;
  unsigned vd = bit_at(v, d), vdm1 = bit_at(v, d - 1), lower = or_low(v, d - 2), all = or_low(v, d - 1);
  switch (vxrm & 3) {
    case 0: return vdm1;
    case 1: return vdm1 & (lower | vd);
    case 2: return 0;
    default: return (~vd & 1) & all;
  }
}

// (v >> d) + r, arithmetic shift of the signed 128-bit value v (use for signed ops;
// for unsigned ops pass a non-negative v so the arithmetic shift equals the logical one).
static inline s128 shift_round(s128 v, int d, int vxrm) {
  return (v >> d) + (s128)round_inc((u128)v, d, vxrm);
}

// ---- averaging (d = 1) ------------------------------------------------------
static inline FxResult ref_vaaddu(int sew, uint64_t a, uint64_t b, int vxrm) {
  s128 s = (s128)(a & sew_mask(sew)) + (s128)(b & sew_mask(sew));
  return { (uint64_t)shift_round(s, 1, vxrm) & sew_mask(sew), false };
}
static inline FxResult ref_vaadd(int sew, uint64_t a, uint64_t b, int vxrm) {
  s128 s = sext(a, sew) + sext(b, sew);
  return { (uint64_t)shift_round(s, 1, vxrm) & sew_mask(sew), false };
}
// vasubu: result is (vs2 - vs1) with vs2=a, vs1=b; wraps modulo 2^SEW, never clamps
static inline FxResult ref_vasubu(int sew, uint64_t a, uint64_t b, int vxrm) {
  s128 s = (s128)(a & sew_mask(sew)) - (s128)(b & sew_mask(sew));
  return { (uint64_t)shift_round(s, 1, vxrm) & sew_mask(sew), false };
}
static inline FxResult ref_vasub(int sew, uint64_t a, uint64_t b, int vxrm) {
  s128 s = sext(a, sew) - sext(b, sew);
  return { (uint64_t)shift_round(s, 1, vxrm) & sew_mask(sew), false };
}

// ---- vsmul / scaling shifts / narrowing clips ----
// vsmul: signed SEWxSEW -> 2*SEW product, >> (SEW-1), rounded, saturated on (-2^(SEW-1))^2 only
static inline FxResult ref_vsmul(int sew, uint64_t a, uint64_t b, int vxrm) {
  s128 p = sext(a, sew) * sext(b, sew);
  s128 r = shift_round(p, sew - 1, vxrm);
  s128 mx = ((s128)1 << (sew - 1)) - 1;
  if (r > mx) return { (uint64_t)mx & sew_mask(sew), true };
  return { (uint64_t)r & sew_mask(sew), false };
}
// vssrl / vssra: shift amount masked to log2(SEW) bits
static inline FxResult ref_vssrl(int sew, uint64_t a, uint64_t sh, int vxrm) {
  int d = (int)(sh & (uint64_t)(sew - 1));
  return { (uint64_t)shift_round((s128)(a & sew_mask(sew)), d, vxrm) & sew_mask(sew), false };
}
static inline FxResult ref_vssra(int sew, uint64_t a, uint64_t sh, int vxrm) {
  int d = (int)(sh & (uint64_t)(sew - 1));
  return { (uint64_t)shift_round(sext(a, sew), d, vxrm) & sew_mask(sew), false };
}
// vnclipu / vnclip: `wide` is the 2*SEW-bit source (low 2*SEW bits of the pattern), shift masked to log2(2*SEW) bits.
// Rounding happens before the saturation check.
static inline FxResult ref_vnclipu(int sew, u128 wide, uint64_t sh, int vxrm) {
  int d = (int)(sh & (uint64_t)(2 * sew - 1));
  u128 w = wide & ((sew == 64) ? ~(u128)0 : (((u128)1 << (2 * sew)) - 1));
  s128 r = shift_round((s128)w, d, vxrm);
  if (r > (s128)sew_mask(sew)) return { sew_mask(sew), true };
  return { (uint64_t)r, false };
}
static inline FxResult ref_vnclip(int sew, u128 wide, uint64_t sh, int vxrm) {
  int d = (int)(sh & (uint64_t)(2 * sew - 1));
  int w2 = 2 * sew;
  s128 sw = (w2 == 128) ? (s128)wide : (s128)(((wide & (((u128)1 << w2) - 1)) ^ ((u128)1 << (w2 - 1))) - ((u128)1 << (w2 - 1)));
  s128 r = shift_round(sw, d, vxrm);
  s128 mx = ((s128)1 << (sew - 1)) - 1, mn = -((s128)1 << (sew - 1));
  if (r > mx) return { (uint64_t)mx & sew_mask(sew), true };
  if (r < mn) return { (uint64_t)mn & sew_mask(sew), true };
  return { (uint64_t)r & sew_mask(sew), false };
}

// ---- single-width saturating add/sub (no vxrm). vs2 = a, vs1 = b; sub is vs2 - vs1 ----
static inline FxResult ref_vsaddu(int sew, uint64_t a, uint64_t b, int) {
  s128 s = (s128)(a & sew_mask(sew)) + (s128)(b & sew_mask(sew));
  if (s > (s128)sew_mask(sew)) return { sew_mask(sew), true };
  return { (uint64_t)s, false };
}
static inline FxResult ref_vssubu(int sew, uint64_t a, uint64_t b, int) {
  s128 s = (s128)(a & sew_mask(sew)) - (s128)(b & sew_mask(sew));
  if (s < 0) return { 0, true };
  return { (uint64_t)s, false };
}
static inline FxResult sat_signed(int sew, s128 s) {
  s128 mx = ((s128)1 << (sew - 1)) - 1, mn = -((s128)1 << (sew - 1));
  if (s > mx) return { (uint64_t)mx & sew_mask(sew), true };
  if (s < mn) return { (uint64_t)mn & sew_mask(sew), true };
  return { (uint64_t)s & sew_mask(sew), false };
}
static inline FxResult ref_vsadd(int sew, uint64_t a, uint64_t b, int) { return sat_signed(sew, sext(a, sew) + sext(b, sew)); }
static inline FxResult ref_vssub(int sew, uint64_t a, uint64_t b, int) { return sat_signed(sew, sext(a, sew) - sext(b, sew)); }
