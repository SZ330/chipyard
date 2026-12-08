package chipyard

import org.chipsalliance.cde.config.{Config}
import _root_.cacheflex.{CacheFlexParams => P}

// ---------------------------------------------------------------------------------------------
// CacheFlex named profiles (specs/MICROARCH_RTL_SPEC.md §4, contracts/interface_registry.json
// `profiles`). L2 geometry from the registry: 512 KiB, 8 ways, 1024 sets, 64 B lines, 1 bank.
// No RoCC accelerator anywhere (ISA_ABI_SPEC.md §1: CacheFlex owns custom-0 / custom-1).
// ---------------------------------------------------------------------------------------------

/** The CacheFlex fragment (core SPM unit + CSRs/counters + L2 SPM engine) on a 512 KiB 8-way 1-bank L2.
  * WithNBanks(1) sits to the RIGHT of WithInclusiveCache so that WithInclusiveCache's
  * `up(BankedL2Key).nBanks` sees 1 when it derives sets = capacity / (64 B * ways * nBanks) = 1024. */
class WithCacheFlexL2 extends Config(
  new freechips.rocketchip.cacheflex.WithCacheFlex ++
  new freechips.rocketchip.subsystem.WithInclusiveCache(nWays = P.L2_WAYS, capacityKB = P.L2_SIZE_BYTES / 1024) ++
  new freechips.rocketchip.subsystem.WithNBanks(1))

/** VLEN = 256 (vlenb = 32 B, 32 B sub-slot spm_ld / spm_st) */
class CacheFlexVLEN256Config extends Config(
  new WithCacheFlexL2 ++
  new SmallBobcatConfig)

/** VLEN = 512 (vlenb = 64 B, one slot) */
class CacheFlexVLEN512Config extends Config(
  new WithCacheFlexL2 ++
  new SmallBobcatV512Config)

/** VLEN = 1024 (vlenb = 128 B, two contiguous slots) */
class CacheFlexVLEN1024Config extends Config(
  new WithCacheFlexL2 ++
  new SmallBobcatV1024Config)
