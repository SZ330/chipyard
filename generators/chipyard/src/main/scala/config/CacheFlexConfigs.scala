package chipyard

import org.chipsalliance.cde.config.{Config}

// ---------------------------------------------------------------------------------------
// CacheFlex on Ocelot (BOOM + OVI RVV): L2-way repurposing into a software-managed SPM.
//   L2: SiFive InclusiveCache, 512 KiB, 8 ways, 1024 sets, 64 B lines, 1 bank (max 7 SPM ways)
//   Core: 7 CacheFlex instructions + CSRs 0x5C0..0x5CB (contracts/interface_registry.json)
// ---------------------------------------------------------------------------------------
class WithCacheFlexL2 extends Config(
  new boom.common.WithCacheFlex ++                                        // core: decode/execute + CSRs
  new freechips.rocketchip.subsystem.WithInclusiveCacheFlex ++            // L2: SPM window, spill port, control regs
  new freechips.rocketchip.subsystem.WithInclusiveCache(nWays = 8, capacityKB = 512) ++
  new freechips.rocketchip.subsystem.WithNBanks(1))

class CacheFlexVLEN256Config extends Config(
  new WithCacheFlexL2 ++
  new SmallBobcatConfig)

class CacheFlexVLEN512Config extends Config(
  new WithCacheFlexL2 ++
  new SmallBobcatV512Config)

class CacheFlexVLEN1024Config extends Config(
  new WithCacheFlexL2 ++
  new SmallBobcatV1024Config)
