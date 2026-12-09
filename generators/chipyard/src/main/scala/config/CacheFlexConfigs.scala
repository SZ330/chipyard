package chipyard

import org.chipsalliance.cde.config.{Config}
import freechips.rocketchip.cacheflex.{CacheFlexKey, CacheFlexCoreParams, CacheFlexL2Key, CacheFlexL2Params}

// ---------------------
// CacheFlex configs: Ocelot (BOOM + RVV) with CacheFlex L2 way repurposing (512 KiB / 8-way / 1024-set / 64 B L2)
// ---------------------

/** Enables CacheFlex in the core (CSRs, decode, SPM execution, bridge) and in the InclusiveCache L2 (engine,
  * SPM aperture, masked victim selection). The L2 geometry comes from AbstractConfig's WithInclusiveCache
  * (8 ways, 512 KiB, 1 bank => 1024 sets); the CacheFlex engine checks it at elaboration time. */
class WithCacheFlexL2 extends Config((site, here, up) => {
  case CacheFlexKey   => Some(CacheFlexCoreParams())
  case CacheFlexL2Key => Some(CacheFlexL2Params())
})

class CacheFlexVLEN256Config extends Config(
  new WithCacheFlexL2 ++
  new freechips.rocketchip.subsystem.WithNBanks(1) ++
  new SmallBobcatConfig)

class CacheFlexVLEN512Config extends Config(
  new WithCacheFlexL2 ++
  new freechips.rocketchip.subsystem.WithNBanks(1) ++
  new SmallBobcatV512Config)

class CacheFlexVLEN1024Config extends Config(
  new WithCacheFlexL2 ++
  new freechips.rocketchip.subsystem.WithNBanks(1) ++
  new SmallBobcatV1024Config)
