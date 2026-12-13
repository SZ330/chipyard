package chipyard

import org.chipsalliance.cde.config.{Config, Parameters}
import freechips.rocketchip.diplomacy.LazyModule
import freechips.rocketchip.subsystem.{CacheFlexL2Key, InSubsystem, TilesLocated, WithInclusiveCache}
import freechips.rocketchip.tile.{BuildRoCC, OpcodeSet}
import boom.common.BoomTileAttachParams
import cacheflex.{CacheFlexParams => CF}

// ---------------------------------------------------------------------------------------------
// CacheFlex: dynamic L2-way repurposing into a software-managed scratchpad on Ocelot (BOOM + RVV)
//  - 512 KiB / 8-way / 1024-set / 64 B-line SiFive InclusiveCache extended with the CacheFlex engine
//  - CacheFlex core unit (CSRs 0x5C0..0x5CB, spm_config/allocate/deallocate/cp/wb) as a RoCC-attached unit
//  - spm_ld / spm_st decoded by BOOM and executed by the Ocelot VPU through the SPM aperture
// ---------------------------------------------------------------------------------------------
class WithCacheFlexL2 extends Config((site, here, up) => {
  case CacheFlexL2Key => Some(sifive.blocks.inclusivecache.CacheFlexL2Params(CF.spmApertureBase, CF.spmApertureSize))
  case BuildRoCC => up(BuildRoCC) ++ Seq((p: Parameters) => {
    implicit val valName = freechips.rocketchip.diplomacy.ValName("cacheflex")
    LazyModule(new boom.cacheflex.CacheFlexRoCC(OpcodeSet.custom0 | OpcodeSet.custom1)(p))
  })
  case TilesLocated(InSubsystem) => up(TilesLocated(InSubsystem), site) map {
    case tp: BoomTileAttachParams => tp.copy(tileParams = tp.tileParams.copy(core = tp.tileParams.core.copy(
      enableCacheFlex = true)))
    case other => other
  }
})

class WithCacheFlexL2Geometry extends WithInclusiveCache(nWays = CF.l2Ways, capacityKB = CF.l2SizeBytes / 1024)

class CacheFlexVLEN256Config extends Config(
  new WithCacheFlexL2 ++
  new WithCacheFlexL2Geometry ++
  new SmallBobcatConfig)

class CacheFlexVLEN512Config extends Config(
  new WithCacheFlexL2 ++
  new WithCacheFlexL2Geometry ++
  new SmallBobcatV512Config)

class CacheFlexVLEN1024Config extends Config(
  new WithCacheFlexL2 ++
  new WithCacheFlexL2Geometry ++
  new SmallBobcatV1024Config)
