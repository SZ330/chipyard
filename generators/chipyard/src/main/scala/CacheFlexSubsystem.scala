// CacheFlex (TASK-8, Phase 2 Stage A, L2-001 v1.5.0 SB-2 / SB-4): binds the core's SPM sideband
// source (BoomTile.spmNode) to the L2's SPM sink. Mixed into ChipyardSubsystem; inert (elaborates
// nothing) when CacheFlexKey is None, so BL / SmallBobcat* builds are unaffected.

package chipyard

import chisel3._
import org.chipsalliance.cde.config.Parameters
import freechips.rocketchip.diplomacy._
import freechips.rocketchip.subsystem._
import freechips.rocketchip.cacheflex._
import boom.common.BoomTile

trait CanHaveCacheFlexSpm { this: BaseSubsystem with InstantiatesTiles =>
  p(CacheFlexKey).foreach { cf =>
    // Registered by CacheFlexL2.coherenceManager (the L2 is built before the tiles, R6).
    val l2Sink = anyLocationMap.optional[BundleBridgeSink[SpmL2Port]](CacheFlexSpmL2Location).getOrElse(
      throw new Exception("CacheFlex: CacheFlexKey is set but the L2 did not register its SPM sink " +
                          "(the coherence manager must be WithInclusiveCache)"))

    // SB-2: tile-PRCI crossing of the sideband. Identity node in the tile's PRCI domain: no clock
    // crossing and no reset blocking (BundleBridgeBlockDuringReset is one-directional); valid only for
    // a synchronous tile crossing (L2-001 R5).
    val spmSources = tile_prci_domains.zip(tileCrossingTypes).flatMap { case (domain, crossing) =>
      domain.tile match {
        case b: BoomTile => b.spmNode.map { tileNode =>
          require(crossing.isInstanceOf[SynchronousCrossing],
            s"CacheFlex: the SPM sideband needs a synchronous tile crossing, got $crossing (L2-001 R5)")
          val xing = domain { BundleBridgeNameNode[SpmL2Port]("cacheflex_spm") }
          domain { xing := tileNode }
          xing
        }
        case _ => None
      }
    }
    require(spmSources.size <= 1, "CacheFlex (Stage A): at most one tile may drive the SPM sideband")

    // SB-4: bind (or tie off when no core SPM unit exists, e.g. the injector-only test config)
    spmSources.headOption match {
      case Some(src) => l2Sink := src
      case None =>
        val tieOff = BundleBridgeSource(() => new SpmL2Port(cf))
        l2Sink := tieOff
        InModuleBody {
          val b = tieOff.bundle
          b.req.valid := false.B
          b.req.bits  := DontCare
          b.resp.ready := true.B
          b.wayMap := 0.U
        }
    }
  }
}
