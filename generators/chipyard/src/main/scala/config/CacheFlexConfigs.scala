package chipyard

import org.chipsalliance.cde.config.{Config}

// ---------------------------------------------------------------------------------------------
// CacheFlex: dynamic L2-way repurposing into software-managed scratchpad (SPM) on BOOM + Ocelot RVV.
// L2: SiFive InclusiveCache, 512 KiB / 8 ways / 1024 sets / 64 B lines (single bank), with the CacheFlex
// engine (way masking, lazy conversion, dedicated SPM port) enabled, plus the BOOM CacheFlex unit / CSRs.
// ---------------------------------------------------------------------------------------------
class WithCacheFlexL2 extends Config(
  new freechips.rocketchip.subsystem.WithInclusiveCache(nWays = 8, capacityKB = 512, cacheflex = true) ++
  new Config((site, here, up) => {
    case freechips.rocketchip.rocket.CacheFlexCSRsKey => true
  }))

class CacheFlexVLEN256Config extends Config(
  new WithCacheFlexL2 ++
  new SmallBobcatConfig)        // VLEN = 256

class CacheFlexVLEN512Config extends Config(
  new WithCacheFlexL2 ++
  new SmallBobcatV512Config)    // VLEN = 512

class CacheFlexVLEN1024Config extends Config(
  new WithCacheFlexL2 ++
  new SmallBobcatV1024Config)   // VLEN = 1024
