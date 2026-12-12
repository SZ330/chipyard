package chipyard

import org.chipsalliance.cde.config.{Config}

// ---------------------
// CacheFlex Configs (specs/MICROARCH_RTL_SPEC.md §4)
// ---------------------
// Ocelot BOOM + RVV at VLEN = 256 / 512 / 1024 with a single 512 KiB, 8-way, 1024-set, 64 B-line
// InclusiveCache L2 bank whose ways can be repurposed as a software-managed scratchpad.
// No RoCC accelerator is attached (CacheFlex owns custom-0 / custom-1).

class CacheFlexVLEN256Config extends Config(
  new freechips.rocketchip.subsystem.WithCacheFlexL2 ++
  new SmallBobcatConfig)

class CacheFlexVLEN512Config extends Config(
  new freechips.rocketchip.subsystem.WithCacheFlexL2 ++
  new SmallBobcatV512Config)

class CacheFlexVLEN1024Config extends Config(
  new freechips.rocketchip.subsystem.WithCacheFlexL2 ++
  new SmallBobcatV1024Config)
