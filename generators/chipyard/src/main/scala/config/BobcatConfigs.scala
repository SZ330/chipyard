package chipyard

import org.chipsalliance.cde.config.{Config}
import freechips.rocketchip.devices.tilelink.{BootROMLocated}

// ---------------------
// Bobcat Configs
// ---------------------
class SmallBobcatV128Config extends Config(
  new boom.common.WithVector(1, vLen = 128) ++
  new boom.common.WithBoomDebugHarness ++
  new WithCustomBootROM ++
  new boom.common.WithNSmallBooms(1) ++
  new chipyard.config.AbstractConfig)

class SmallBobcatConfig extends Config(
  new boom.common.WithVector(1) ++
  new boom.common.WithBoomDebugHarness ++                        // Enable debug harness
  new WithCustomBootROM ++                                       // Use custom BootROM to enable COSIM
  new boom.common.WithNSmallBooms(1) ++                          // small boom config
  new chipyard.config.AbstractConfig)

class SmallBobcatV512Config extends Config(
  new boom.common.WithVector(1, vLen = 512) ++
  new boom.common.WithBoomDebugHarness ++
  new WithCustomBootROM ++
  new boom.common.WithNSmallBooms(1) ++
  new chipyard.config.AbstractConfig)

class SmallBobcatV1024Config extends Config(
  new boom.common.WithVector(1, vLen = 1024) ++
  new boom.common.WithBoomDebugHarness ++
  new WithCustomBootROM ++
  new boom.common.WithNSmallBooms(1) ++
  new chipyard.config.AbstractConfig)

class SmallBobcatV2048Config extends Config(
  new boom.common.WithVector(1, vLen = 2048) ++
  new boom.common.WithBoomDebugHarness ++
  new WithCustomBootROM ++
  new boom.common.WithNSmallBooms(1) ++
  new chipyard.config.AbstractConfig)

class MediumBobcatConfig extends Config(
  new boom.common.WithVector(2) ++
  new boom.common.WithBoomDebugHarness ++                        // Enable debug harness
  new WithCustomBootROM ++                                       // Use custom BootROM to enable COSIM
  new boom.common.WithNMediumBooms(1) ++                          // small boom config
  new chipyard.config.AbstractConfig)

class LargeBobcatConfig extends Config(
  new boom.common.WithVector(3) ++
  new boom.common.WithBoomDebugHarness ++                        // Enable debug harness
  new WithCustomBootROM ++                                       // Use custom BootROM to enable COSIM
  new boom.common.WithNLargeBooms(1) ++                          // small boom config
  new chipyard.config.AbstractConfig)

class MegaBobcatConfig extends Config(
  new boom.common.WithVector(4) ++
  new boom.common.WithBoomDebugHarness ++                        // Enable debug harness
  new WithCustomBootROM ++                                       // Use custom BootROM to enable COSIM
  new boom.common.WithNMegaBooms(1) ++                          // small boom config
  new chipyard.config.AbstractConfig)

