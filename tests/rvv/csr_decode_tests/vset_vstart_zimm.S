/* vset* reset vstart (spec sec 4, #19) and reserved zimm bits (spec sec 5, #20).
 * Testnum map:
 *   1-3   committing vsetivli with vstart=3 -> vstart==0 (+ vl==4, rd==4)
 *   4-6   committing vsetvli  with vstart=3 -> vstart==0
 *   7-9   committing vsetvl   with vstart=3 -> vstart==0
 *   10-12 wrong-path vsetivli must NOT clear vstart (stays 3)
 *   13-15 wrong-path vsetvli  must NOT clear vstart
 *   16-18 wrong-path vsetvl   must NOT clear vstart
 *   20-23 vsetvli zimm=0x110: rd==0, vl==0, vtype==1<<63, vill state
 *   24-27 vsetvli zimm=0x598
 *   28-31 vsetivli zimm=0x110
 *   32-35 vsetvl rs2=0x110 (reference) and vsetvl rs2=0x598
 *   36-37 vsetvli/vsetivli results equal vsetvl results (register compare)
 *   41-43 vsetvl rs2=0x598
 *   38-40 recovery with a valid vsetvli, vector op works
 */
#include "../common/rvv_test.h"

        .macro DIVCHAIN reg
        li      \reg, 1
        li      t1, 1
        .rept   8
        div     \reg, \reg, t1
        .endr
        .endm

        /* valid state: vl=4, e32,m1 */
        .macro BASE
        csrwi   vstart, 0
        li      a0, 4
        vsetvli x0, a0, e32, m1, tu, mu
        .endm

        /* committing vset with vstart=3 */
        .macro CV tn, a
        BASE
        csrwi   vstart, 3
        \a
        CHECK_CSR_EQ vstart, 0, \tn
        CHECK_CSR_EQ vl, 4, (\tn)+1
        CHECK_EQ t3, 4, (\tn)+2
        .endm

        /* wrong-path vset with vstart=3 */
        .macro WP tn, a
        BASE
        csrwi   vstart, 3
        DIVCHAIN t0
        bnez    t0, 1f
        \a
1:
        CHECK_CSR_EQ vstart, 3, \tn
        CHECK_CSR_EQ vl, 4, (\tn)+1
        CHECK_CSR_EQ vtype, 0x10, (\tn)+2
        csrwi   vstart, 0
        .endm

        /* reserved vtype: t3 sentinel must become 0 */
        .macro RSV tn, a
        BASE
        li      t3, 0x1234
        li      a0, 4
        li      a2, 0x110
        \a
        CHECK_EQ t3, 0, \tn
        CHECK_CSR_EQ vl, 0, (\tn)+1
        CHECK_CSR_EQ vtype, 0x8000000000000000, (\tn)+2
        CHECK_CSR_EQ vstart, 0, (\tn)+3
        .endm

RVV_TEST_BEGIN
        SET_TRAP_SKIP 0
        li      a1, 4
        li      a3, 0x10                /* vtype e32,m1 */

        CV      1, "vsetivli t3, 4, e32, m1, tu, mu"
        CV      4, "vsetvli t3, a1, e32, m1, tu, mu"
        CV      7, "vsetvl t3, a1, a3"

        WP      10, "vsetivli t3, 7, e8, m2, tu, mu"
        WP      13, "vsetvli t3, a1, e8, m2, tu, mu"
        WP      16, "vsetvl t3, a1, x0"

        /* vsetvli rd=t3(x28) rs1=a0(x10) zimm */
        RSV     20, ".word (0x110<<20)|(10<<15)|(7<<12)|(28<<7)|0x57"
        RSV     24, ".word (0x598<<20)|(10<<15)|(7<<12)|(28<<7)|0x57"
        /* vsetivli rd=t3 uimm=4 zimm=0x110 (bits 31:30 = 11) */
        RSV     28, ".word (3<<30)|(0x110<<20)|(4<<15)|(7<<12)|(28<<7)|0x57"
        csrr    s4, vtype
        csrr    s5, vl
        RSV     32, "vsetvl t3, a0, a2"
        csrr    s6, vtype
        csrr    s7, vl
        CHECK_EQ_R s4, s6, 36
        CHECK_EQ_R s5, s7, 37
        li      a2, 0x598
        BASE
        li      t3, 0x1234
        vsetvl  t3, a0, a2
        CHECK_EQ t3, 0, 41
        CHECK_CSR_EQ vtype, 0x8000000000000000, 42
        CHECK_CSR_EQ vl, 0, 43

        /* ---- recovery ---- */
        BASE
        li      a0, 4
        vsetvli t3, a0, e32, m1, tu, mu
        CHECK_EQ t3, 4, 38
        CHECK_CSR_EQ vtype, 0x10, 39
        vmv.v.i v1, 5
        vadd.vv v2, v1, v1
        la      a3, obuf
        vse32.v v2, (a3)
        lwu     t4, 12(a3)
        CHECK_EQ t4, 10, 40
        PASS
RVV_TEST_END
        .data
        .align  4
obuf:   .fill 16, 4, 0
