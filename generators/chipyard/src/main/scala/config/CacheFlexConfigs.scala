package chipyard

import org.chipsalliance.cde.config.{Config}

// ---------------------------------------------------------------------------------------------
// CacheFlex named profiles (MICROARCH_HW_SPEC.md §2, TASK-8 Phase 2 Stage A, Milestone M1).
// Both are derived from SmallBobcatV128Config with the ratified L2 geometry (L2-001 §2: 512 KiB,
// 8 ways, 64 B lines, nBanks = 1). The SPM event-counter CSR block is part of the common base of
// every named profile (ISA_ABI_SPEC.md §4), so BL reads real zeros; the CF profile differs from its
// BL partner ONLY by the CacheFlex fragment (WithCacheFlex).
// ---------------------------------------------------------------------------------------------

/** Common base of the VLEN=128 named profiles. */
class CacheFlexBaseV128Config extends Config(
  new freechips.rocketchip.cacheflex.WithSpmCounters ++
  new freechips.rocketchip.subsystem.WithInclusiveCache(nWays = 8, capacityKB = 512) ++ // L2-001 geometry (same values as AbstractConfig)
  new SmallBobcatV128Config)

/** BL: OcelotReference128. */
class OcelotReference128Config extends Config(
  new CacheFlexBaseV128Config)

/** CF: U50CacheFlexVLEN128 = OcelotReference128 + the CacheFlex fragment. */
class U50CacheFlexVLEN128Config extends Config(
  new freechips.rocketchip.cacheflex.WithCacheFlex ++
  new CacheFlexBaseV128Config)

/** CacheFlex (TASK-8) TEST-ONLY: U50CacheFlexVLEN128 + the L2 MMIO sideband injector (L2 ctl space
  * 0x0201_0800..0x0201_09ff) used by tests/rtl_cf/l2_injector. NOT a named profile: an MMIO path to
  * SPM slots would violate IC-004. TASK-22: also carries the simulation-only first-touch conversion
  * monitor (WithCacheFlexConvTrace, CF_CONV lines on stderr). */
class U50CacheFlexVLEN128DebugConfig extends Config(
  new freechips.rocketchip.cacheflex.WithCacheFlexConvTrace ++
  new freechips.rocketchip.cacheflex.WithCacheFlexDebugInjector ++
  new U50CacheFlexVLEN128Config)
