/* #22: vcpop.m / vfirst.m must write the full 64-bit scalar rd and leave
 * v[rd] (v9 for x9/s1) untouched (pre-filled with 0x55).
 * Failure testnum = 3*case+1 (vcpop), +2 (vfirst), +3 (v9 changed).
 */
#include "../common/rvv_test.h"

/* src: vs2 mask data, m0: v0 mask data, mk: 0 unmasked / 1 masked,
 * avl: vl (e8/m8), ec: expected vcpop, ef: expected vfirst, n: base testnum */
        .macro VC_CASE src, m0, mk, avl, ec, ef, n
        la      a0, \src
        li      a3, 32
        vsetvli t0, a3, e8,m1,ta,ma
        vle8.v  v2, (a0)
        la      a0, \m0
        vle8.v  v0, (a0)
        la      a0, pat55
        vle8.v  v9, (a0)
        li      a3, \avl
        li      s1, 0x1234567812345678
        vsetvli t0, a3, e8,m8,ta,ma
        .if \mk
        vcpop.m s1, v2, v0.t
        .else
        vcpop.m s1, v2
        .endif
        CHECK_EQ s1, \ec, (\n)
        li      s1, 0x1234567812345678
        .if \mk
        vfirst.m s1, v2, v0.t
        .else
        vfirst.m s1, v2
        .endif
        CHECK_EQ s1, \ef, ((\n)+1)
        li      a3, 32
        vsetvli t0, a3, e8,m1,ta,ma
        la      a1, obuf
        la      a2, pat55
        vse8.v  v9, (a1)
        CHECK_BUF_EQ_D a1, a2, 4, ((\n)+2)
        .endm

RVV_TEST_BEGIN
        VC_CASE m_zero,  m_ones, 0, 256, 0,   -1,  1
        VC_CASE m_b0,    m_ones, 0, 256, 1,   0,   4
        VC_CASE m_b31,   m_ones, 0, 256, 1,   31,  7
        VC_CASE m_b255,  m_ones, 0, 256, 1,   255, 10
        VC_CASE m_ones,  m_ones, 0, 256, 256, 0,   13
        VC_CASE m_aa,    m_ones, 0, 256, 128, 1,   16
        VC_CASE m_ones,  m_ones, 0, 100, 100, 0,   19
        VC_CASE m_b100,  m_ones, 0, 255, 1,   100, 22
        /* masked: v0 selects bits 100 and 200 only */
        VC_CASE m_ones,  m_v0,   1, 256, 2,   100, 25
        /* masked: vs2 has only bit 5, v0 has not -> none active */
        VC_CASE m_b5,    m_v0,   1, 256, 0,   -1,  28
        /* masked: vs2 bits 100 and 255 set; v0 bits 100,200 -> only 100 */
        VC_CASE m_b100_255, m_v0, 1, 256, 1,  100, 31
        /* masked, vs2 zero */
        VC_CASE m_zero,  m_ones, 1, 256, 0,   -1,  34
PASS
RVV_TEST_END

        .data
        .align 4
pat55:   .fill 32, 1, 0x55
m_zero:  .fill 32, 1, 0x00
m_ones:  .fill 32, 1, 0xFF
m_aa:    .fill 32, 1, 0xAA
m_b0:    .byte 0x01
         .fill 31, 1, 0
m_b5:    .byte 0x20
         .fill 31, 1, 0
m_b31:   .fill 3, 1, 0
         .byte 0x80
         .fill 28, 1, 0
m_b100:  .fill 12, 1, 0
         .byte 0x10          /* bit 100 = byte 12 bit 4 */
         .fill 19, 1, 0
m_b255:  .fill 31, 1, 0
         .byte 0x80
m_b100_255: .fill 12, 1, 0
         .byte 0x10
         .fill 18, 1, 0
         .byte 0x80
m_v0:    .fill 12, 1, 0
         .byte 0x10          /* bit 100 */
         .fill 12, 1, 0      /* bytes 13..24 */
         .byte 0x01          /* byte 25: bit 200 */
         .fill 6, 1, 0
        .align 4
obuf:    .fill 32, 1, 0
