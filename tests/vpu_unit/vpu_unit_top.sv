// Minimal Verilator top for the VPU integer datapath unit tests.
// Mirrors how tt_vec.sv decodes an instruction (autogen_v_* decoders from the
// real VPU sources) and drives tt_vec_idp (tt_vec_iadd + tt_vec_imul) directly.
// Timing: operands/controls are presented in stage 0a together with i_instrn;
// the instruction word is delayed one cycle internally (stage 1a) and the
// result appears on o_data_2a / o_sat_csr_2a two clocks after i_en.
module vpu_unit_top #(parameter VLEN = 256, parameter XLEN = 64)
(
  input                 i_clk,
  input                 i_reset_n,
  input                 i_en,          // vex_en_0a
  input  [31:0]         i_instrn,      // RVV instruction encoding
  input  [1:0]          i_vxrm,
  input  [1:0]          i_vsew,
  input  [2:0]          i_lmul,
  input  [VLEN-1:0]     i_src1,
  input  [VLEN-1:0]     i_src2,
  input  [VLEN/8-1:0]   i_mask,        // per-byte active mask (all ones = unmasked)
  input                 i_iter,        // narrowing: iteration (0 = low half result, 1 = high half; selects src1 shift-amount half)
  output                o_vld_2a,
  output                o_sat_2a,
  output [VLEN/8-1:0]   o_sat_elem_2a,   // per destination element saturation (unmasked)
  output [VLEN-1:0]     o_data_2a,
  output                o_vld_1a,      // non-rounding adds (vsadd*, ...) write back from stage 1a in tt_vec
  output [VLEN-1:0]     o_data_1a
);
  wire [6:0] opcode = i_instrn[6:0];
  wire [6:0] funct7 = i_instrn[31:25];
  wire [2:0] funct3 = i_instrn[14:12];
  wire [4:0] addrp0 = i_instrn[19:15];
  wire       vm     = i_instrn[25];

  wire shftop, avg, iaddop, addorsub, issgn1, issgn2, inversesub, src1hw, sat_instrn;
  wire rnden, mulh, imulop, cmpmul, usemask, wrmask, acc_val, nrwop, wdeop, reductop;
  autogen_v_avg        d_avg  (opcode, funct7, funct3, avg);
  autogen_v_iaddop     d_iadd (opcode, funct7, funct3, iaddop);
  autogen_v_addorsub   d_aos  (opcode, funct7, funct3, addorsub);
  autogen_v_issgn_src1 d_is1  (opcode, funct7, funct3, issgn1);
  autogen_v_issgn_src2 d_is2  (opcode, funct7, funct3, issgn2);
  autogen_v_inversesub d_inv  (opcode, funct7, funct3, inversesub);
  autogen_v_src1hw     d_hw   (opcode, funct7, funct3, src1hw);
  autogen_v_sat_instrn d_sat  (opcode, funct7, funct3, sat_instrn);
  autogen_v_rnden      d_rnd  (opcode, funct7, funct3, rnden);
  autogen_v_mulh       d_mulh (opcode, funct7, funct3, mulh);
  autogen_v_imulop     d_imul (opcode, funct7, funct3, imulop);
  autogen_v_cmpmul     d_cmpm (opcode, funct7, funct3, cmpmul);
  autogen_v_usemask    d_usem (opcode, funct7, funct3, vm, usemask);
  autogen_v_wrmask     d_wrm  (opcode, funct7, funct3, wrmask);
  autogen_v_acc_val    d_acc  (opcode, funct7, funct3, acc_val);
  autogen_v_nrwop      d_nrw  (opcode, funct7, funct3, addrp0, nrwop);
  autogen_v_wdeop      d_wde  (opcode, funct7, funct3, addrp0, wdeop);
  autogen_v_shftop     d_shf  (opcode, funct7, funct3, shftop);
  autogen_v_reductop   d_red  (opcode, funct7, funct3, addrp0, reductop);

  logic        en_1a, iter_1a;
  logic [31:0] instrn_1a;
  logic [VLEN/8-1:0][2*XLEN:0] mulsum_1a;
  logic [VLEN/8-1:0][XLEN-1:0] sized_src1_0a, sized_src2_0a;
  always_ff @(posedge i_clk) begin
    iter_1a   <= i_iter;
    en_1a     <= i_en;
    instrn_1a <= i_en ? i_instrn : 32'h0;
  end

  wire vex_en_0a = i_en;
  tt_vec_idp #(.VLEN(VLEN), .XLEN(XLEN)) idp (
    .i_clk(i_clk), .i_reset_n(i_reset_n),
    .i_vex_en_0a(vex_en_0a), .i_vex_en_1a(en_1a),
    .i_vxrm_0a(i_vxrm),
    .i_src1_0a(i_src1), .i_src2_0a(i_src2), .i_src3_0a('0),
    .i_issgn_src1_0a(issgn1), .i_issgn_src2_0a(issgn2),
    .i_adden_0a(vex_en_0a & iaddop), .i_avg_0a(vex_en_0a & avg),
    .i_vsew_0a(i_vsew), .i_lmul_0a(i_lmul),
    .i_addorsub_0a(addorsub), .i_reductop_0a(1'b0), .i_inc_iterate_0a(1'b0),
    .i_wdeop_0a(vex_en_0a & wdeop), .i_src1hw_0a(src1hw), .i_inversesub_0a(inversesub),
    .i_mask_0a(i_mask), .i_vm0_sized_0a({VLEN/8{1'b1}}), .i_vmerge_0a(1'b0),
    .i_usemask_0a(usemask), .i_wrmask_0a(wrmask),
    .i_mulh_0a(mulh), .i_mulen_0a(vex_en_0a & imulop), .i_macc_0a(vex_en_0a & acc_val),
    .i_rnden_0a(vex_en_0a & rnden), .i_cmpmul_0a(cmpmul),
    .i_mulsum_1a(mulsum_1a), .i_nrwop_0a(vex_en_0a & nrwop),
    .i_iterate_0a(1'b0), .i_iterate_1a(1'b0),
    .i_iterate_cnt_1a({7'b0, iter_1a}), .i_vl_cnt_1a('0), .i_iterate_cnt_0a({7'b0, i_iter}),
    .i_vs1_gather_indx_1a('0), .i_reduct_wdeop_1a(1'b0),
    .i_ixv_tov_mv_0a(1'b0), .i_vmvgrp_0a(1'b0), .i_v_tox_mv_0a(1'b0),
    .i_vex_per_0a(1'b0), .i_vex_shft_0a(vex_en_0a & shftop), .i_vex_bitwise_0a(1'b0), .i_vex_vmaskbit_0a(1'b0),
    .i_id_replay_0a(1'b0), .i_mask_only_instrn_1a(1'b0),
    .i_vex_instrn_1a(instrn_1a), .i_lmul_cnt_0a(3'b0), .i_reductop_data_0a('0),
    .i_scalar_imm_slide_1a('0), .i_v_vm_1a(vm), .i_v_vm_0a(vm),
    .i_sat_instrn_0a(vex_en_0a & sat_instrn),
    .o_v_tox_mv_1a(), .o_data_vld_2a(o_vld_2a), .o_sat_csr_2a(o_sat_2a), .o_sat_elem_2a(o_sat_elem_2a), .o_data_2a(o_data_2a),
    .o_data_vld_1a(o_vld_1a), .o_data_1a(o_data_1a), .o_slide_dwn_1a(), .o_slide_shft_amt_1a(),
    .o_sized_src1_0a(sized_src1_0a), .o_sized_src2_0a(sized_src2_0a));

  // shared multiplier (vsmul), wired as in tt_vec.sv
  tt_vec_mul_dp #(.VLEN(VLEN)) mul_dp (
    .o_sum_1a(mulsum_1a), .i_sized_src2_0a(sized_src2_0a), .i_sized_src1_0a(sized_src1_0a),
    .i_issgn_0a(issgn1), .i_issgnsrc2_0a(issgn2), .i_mulen_0a(vex_en_0a & imulop), .i_clk(i_clk));
endmodule
