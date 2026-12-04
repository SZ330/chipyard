/* mstatus.VS == Off must make every vector instruction a precise illegal-
 * instruction exception (specs/CSR_DECODE_SPEC.md sec 1, 7.1; issue #13).
 *
 * Handler note: the shared RVV_TEST_END / RVV_EXC_TEST_END handlers read the
 * vstart CSR, which itself traps illegal while VS==Off (infinite trap loop).
 * So this test uses its own minimal handler (no vector CSR access) that records
 * mcause/mepc/mtval/count and skips the instruction (mepc+=4).  State
 * (rd, vl, vtype, vstart, v8, memory) is checked AFTER each trap by turning VS
 * back on (Initial) and reading the CSRs / registers / memory.
 *
 * Testnum map (FAIL writes (testnum<<1)|1):
 *   n = 1..6 : vsetivli, vsetvli, vsetvl, vadd.vv, vle32.v, vse32.v with VS=Off
 *     10n+1 mcause==2 and mepc==insn   10n+2 mtval==0   10n+3 exactly 1 trap
 *     10n+4 rd unchanged  10n+5 vl  10n+6 vtype  10n+7 vstart  (unchanged)
 *     10n+8 v8 unchanged  10n+9 memory unchanged
 *   100v+k, v = VS in {1,2,3} (Initial, Clean, Dirty): same insns succeed
 *     k=0..2 vsetivli (rd,vl,vtype)  3..4 vsetvli (rd,vtype)  5 vsetvl (rd,vtype)
 *     6 vle32+vadd.vv+vse32 results (vector)  7 memory result  8 no trap
 * Define SPIKE_REF to skip the mtval==0 check (spike reports insn bits).
 */
#include "../exc_tests/exc_common.h"

        /* VS field (bits 10:9) := val, FS/MPP untouched */
        .macro SET_VS val
        li      t5, 0x600
        csrc    mstatus, t5
        li      t5, (\val)<<9
        csrs    mstatus, t5
        .endm

        /* Establish sentinel state with VS on, then turn VS Off */
        .macro ARM
        SET_VS  1
        li      t0, 4
        vsetvli x0, t0, e32, m1, tu, mu         /* vl=4, vtype=0x10 */
        li      t0, 0xdeadbeef
        vmv.v.x v8, t0
        vmv.v.i v9, 1
        vmv.v.i v10, 2
        li      a1, 0x1234                      /* rd sentinel */
        li      a2, 2
        li      a3, 0x8                         /* vtype e16,m1 */
        la      a4, dbuf
        la      a5, mbuf
        li      t0, 0x11111111
        sw      t0, 0(a5)
        sw      t0, 4(a5)
        sw      t0, 8(a5)
        sw      t0, 12(a5)
        csrwi   vstart, 1
        SET_VS  0
        CLEAR_TRAP
        .endm

        .macro OFFCASE n, insn:vararg
        ARM
L\n:    \insn
        CHECK_TRAP 2, L\n, \n*10+1
        CHECK_MTVAL0 \n*10+2
        CHECK_TRAP_COUNT 1, \n*10+3
        SET_VS  1
        CHECK_EQ a1, 0x1234, \n*10+4
        CHECK_CSR_EQ vl, 4, \n*10+5
        CHECK_CSR_EQ vtype, 0x10, \n*10+6
        CHECK_CSR_EQ vstart, 1, \n*10+7
        csrwi   vstart, 0
        CHECK_VEC_EQ_W v8, dsent, 4, \n*10+8
        CHECK_MEM_W mbuf, 0, 0x11111111, \n*10+9
        CHECK_MEM_W mbuf, 12, 0x11111111, \n*10+9
        .endm

        .macro OKPHASE v
        SET_VS  \v
        CLEAR_TRAP
        csrwi   vstart, 0
        li      a2, 2
        li      a3, 0x10
        li      a1, 0
        vsetivli a1, 3, e16, m1, tu, mu
        CHECK_EQ a1, 3, 100*\v+0
        CHECK_CSR_EQ vl, 3, 100*\v+1
        CHECK_CSR_EQ vtype, 0x8, 100*\v+2
        li      a1, 0
        vsetvli a1, a2, e8, m1, tu, mu
        CHECK_EQ a1, 2, 100*\v+3
        CHECK_CSR_EQ vtype, 0x0, 100*\v+4
        li      a1, 0
        vsetvl  a1, a2, a3
        CHECK_EQ a1, 2, 100*\v+5
        CHECK_CSR_EQ vtype, 0x10, 100*\v+5
        li      t0, 4
        vsetvli t0, t0, e32, m1, tu, mu
        la      a4, dbuf
        la      a5, mbuf
        sw      zero, 12(a5)
        vle32.v v1, (a4)
        vadd.vv v2, v1, v1
        vse32.v v2, (a5)
        CHECK_VEC_EQ_W v2, dsum, 4, 100*\v+6
        CHECK_MEM_W mbuf, 12, 8, 100*\v+7
        CHECK_TRAP_COUNT 0, 100*\v+8
        .endm

RVV_TEST_BEGIN
        OFFCASE 1, vsetivli a1, 3, e16, m1, tu, mu
        OFFCASE 2, vsetvli a1, a2, e8, m1, tu, mu
        OFFCASE 3, vsetvl a1, a2, a3
        OFFCASE 4, vadd.vv v8, v9, v10
        OFFCASE 5, vle32.v v8, (a4)
        OFFCASE 6, vse32.v v8, (a5)

        OKPHASE 1
        OKPHASE 2
        OKPHASE 3
        PASS

/* Custom handler: never touches vector CSRs (they trap while VS==Off). */
        .section .text
        .align  2
rvv_trap_handler:
        csrrw   t0, mscratch, t0
        sd      t1, 0(t0)
        sd      t2, 8(t0)
        csrr    t1, mcause
        la      t2, trap_mcause
        sd      t1, 0(t2)
        csrr    t1, mepc
        la      t2, trap_mepc
        sd      t1, 0(t2)
        csrr    t1, mtval
        la      t2, trap_mtval
        sd      t1, 0(t2)
        la      t2, trap_count
        ld      t1, 0(t2)
        addi    t1, t1, 1
        sd      t1, 0(t2)
        csrr    t1, mepc
        addi    t1, t1, 4
        csrw    mepc, t1
        ld      t1, 0(t0)
        ld      t2, 8(t0)
        csrrw   t0, mscratch, t0
        mret

write_tohost:
        sw      gp, tohost, t5
_exit:
        j       write_tohost

        .section .data
        .align  6
        .global tohost
tohost:   .dword 0
        .align  6
        .global fromhost
fromhost: .dword 0
        .align  4
trap_scratch: .dword 0, 0
trap_mcause:  .dword 0
trap_mepc:    .dword 0
trap_mtval:   .dword 0
trap_vstart:  .dword 0
trap_count:   .dword 0
        .align  4
vec_store_buf: .fill 16, 4, 0
dbuf:   .word 1, 2, 3, 4
dsum:   .word 2, 4, 6, 8
dsent:  .word 0xdeadbeef, 0xdeadbeef, 0xdeadbeef, 0xdeadbeef
mbuf:   .word 0x11111111, 0x11111111, 0x11111111, 0x11111111
