// ============================================================
// func_coverage.sv — Simulation-only functional coverage bins
// ------------------------------------------------------------
// Tracks 44 functional coverage bins across instruction classes,
// hazards, branch predictor, exceptions, cache, and TLB using:
//   1. Verilator `cover()` statements (for `--coverage-user`).
//   2. 32-bit hit counters printed at simulation end by tb_core.sv
//      (so a Python/Makefile report can merge across all tests).
// Guarded by `ifndef SYNTHESIS so zero logic enters synthesis.
// ============================================================
`ifndef SYNTHESIS
module func_coverage import rv32i_pkg::*; #(
    parameter int BP_DYNAMIC  = 1,
    parameter int CACHE_ASSOC = 1
) (
    input  logic        clk,
    input  logic        rst_n,

    // Instruction retirement (MEM/WB)
    input  logic        memwb_valid_q,
    input  ctrl_t       memwb_ctrl_q,
    input  logic [4:0]  memwb_rd_addr_q,

    // Hazards (EX / ID)
    input  logic        idex_valid_q,
    input  ctrl_t       idex_ctrl_q,
    input  logic [1:0]  fwd_a_sel,
    input  logic [1:0]  fwd_b_sel,
    input  logic        stall_if,
    input  logic        stall_id,
    input  logic        bubble_ex,

    // Branch predictor (IF / EX)
    input  logic        bp_update_en,
    input  logic        idex_pred_taken_q,
    input  logic        ex_branch_taken,
    input  logic        ex_branch_mispred,
    input  logic        if_btb_hit,
    input  logic        if_btb_alias,
    input  logic [1:0]  ex_bht_state,

    // Exceptions (EX / trap state)
    input  logic        trap_ex,
    input  logic        fetch_misaligned_ex,
    input  logic        trap_taken_ex,
    input  logic        trap_taken_q,
    input  logic [31:0] mepc_q,
    input  logic [31:0] mcause_q,

    // Cache / TLB / stall (MEM)
    input  logic        mem_stall,
    input  logic        exmem_valid_q,
    input  ctrl_t       exmem_ctrl_q,
    input  logic        cache_hit,
    input  logic        cache_miss_start,
    input  logic        cache_evict,
    input  logic        cache_lru_evict_2way,
    input  logic        tlb_req_hit_done,
    input  logic        tlb_miss_start,
    input  logic        tlb_evict,
    input  logic        ptw_active_q
);

  // Track consecutive EX/MEM forwarding cycles for back-to-back dependency bin
  logic prev_fwd_exmem_q;
  // Track last misaligned-fetch mepc to detect repeated misaligned branch
  logic        seen_misaligned_fetch_q;
  logic [31:0] last_misaligned_mepc_q;

  // Individual bin condition wires (44 bins total)
  logic b_r_type, b_i_alu, b_load, b_store, b_branch, b_jal, b_jalr, b_lui, b_auipc, b_ecall, b_ebreak;
  logic b_fwd_exmem, b_fwd_memwb, b_load_use, b_b2b_dep, b_write_x0;
  logic b_br_t_hit, b_br_t_miss, b_br_nt_hit, b_br_nt_miss;
  logic b_btb_hit, b_btb_miss, b_btb_alias;
  logic b_bht_00, b_bht_01, b_bht_10, b_bht_11;
  logic b_exc_c0, b_exc_c2, b_exc_c4, b_exc_c6, b_exc_c11, b_exc_stall, b_exc_br_repeat;
  logic b_c_ld_hit, b_c_ld_miss, b_c_st_hit, b_c_st_miss, b_c_evict, b_c_lru_2way;
  logic b_t_hit, b_t_miss_refill, b_t_evict, b_t_miss_exc;

  // ---- Instruction classes (11) ----
  assign b_r_type = memwb_valid_q && memwb_ctrl_q.reg_write && (memwb_ctrl_q.wb_sel == WB_ALU) &&
                    (memwb_ctrl_q.opa_sel == OP_A_RS1) && (memwb_ctrl_q.opb_sel == OP_B_RS2);
  assign b_i_alu  = memwb_valid_q && memwb_ctrl_q.reg_write && (memwb_ctrl_q.wb_sel == WB_ALU) &&
                    (memwb_ctrl_q.opa_sel == OP_A_RS1) && (memwb_ctrl_q.opb_sel == OP_B_IMM) &&
                    (memwb_ctrl_q.alu_op != ALU_LUI);
  assign b_load   = memwb_valid_q && memwb_ctrl_q.mem_read;
  assign b_store  = memwb_valid_q && memwb_ctrl_q.mem_write;
  assign b_branch = memwb_valid_q && memwb_ctrl_q.is_branch;
  assign b_jal    = memwb_valid_q && memwb_ctrl_q.is_jump && (memwb_ctrl_q.opa_sel == OP_A_PC);
  assign b_jalr   = memwb_valid_q && memwb_ctrl_q.is_jump && (memwb_ctrl_q.opa_sel == OP_A_RS1);
  assign b_lui    = memwb_valid_q && memwb_ctrl_q.reg_write && (memwb_ctrl_q.alu_op == ALU_LUI);
  assign b_auipc  = memwb_valid_q && memwb_ctrl_q.reg_write && (memwb_ctrl_q.wb_sel == WB_ALU) &&
                    (memwb_ctrl_q.opa_sel == OP_A_PC) && (memwb_ctrl_q.opb_sel == OP_B_IMM);
  assign b_ecall  = trap_ex && !mem_stall && idex_ctrl_q.is_ecall;
  // Sample EBREAK one stage early (EX/MEM) because tb_core calls $finish on MEM/WB EBREAK
  assign b_ebreak = exmem_valid_q && exmem_ctrl_q.is_ebreak && !mem_stall;

  // ---- Hazards (5) ----
  assign b_fwd_exmem = idex_valid_q && !mem_stall && ((fwd_a_sel == 2'b01) || (fwd_b_sel == 2'b01));
  assign b_fwd_memwb = idex_valid_q && !mem_stall && ((fwd_a_sel == 2'b10) || (fwd_b_sel == 2'b10));
  assign b_load_use  = stall_if && stall_id && bubble_ex && !mem_stall;
  assign b_b2b_dep   = b_fwd_exmem && prev_fwd_exmem_q;
  assign b_write_x0  = memwb_valid_q && memwb_ctrl_q.reg_write && (memwb_rd_addr_q == 5'd0);

  // ---- Branch predictor (11) ----
  assign b_br_t_hit   = bp_update_en &&  ex_branch_taken && !ex_branch_mispred;
  assign b_br_t_miss  = bp_update_en &&  ex_branch_taken &&  ex_branch_mispred;
  assign b_br_nt_hit  = bp_update_en && !ex_branch_taken && !ex_branch_mispred;
  assign b_br_nt_miss = bp_update_en && !ex_branch_taken &&  ex_branch_mispred;
  assign b_btb_hit    = (BP_DYNAMIC != 0) && if_btb_hit;
  assign b_btb_miss   = (BP_DYNAMIC != 0) && !if_btb_hit && bp_update_en;
  assign b_btb_alias  = (BP_DYNAMIC != 0) && if_btb_alias;
  assign b_bht_00     = bp_update_en && (ex_bht_state == 2'b00);
  assign b_bht_01     = bp_update_en && (ex_bht_state == 2'b01);
  assign b_bht_10     = bp_update_en && (ex_bht_state == 2'b10);
  assign b_bht_11     = bp_update_en && (ex_bht_state == 2'b11);

  // ---- Exceptions (7) ----
  assign b_exc_c0        = trap_taken_q && (mcause_q == 32'd0);
  assign b_exc_c2        = trap_taken_q && (mcause_q == 32'd2);
  assign b_exc_c4        = trap_taken_q && (mcause_q == 32'd4);
  assign b_exc_c6        = trap_taken_q && (mcause_q == 32'd6);
  assign b_exc_c11       = trap_taken_q && (mcause_q == 32'd11);
  assign b_exc_stall     = (trap_ex || fetch_misaligned_ex) && mem_stall;
  assign b_exc_br_repeat = trap_taken_q && (mcause_q == 32'd0) &&
                           seen_misaligned_fetch_q && (mepc_q == last_misaligned_mepc_q);

  // ---- Cache (6) ----
  assign b_c_ld_hit   = exmem_valid_q && exmem_ctrl_q.mem_read  && cache_hit;
  assign b_c_ld_miss  = exmem_valid_q && exmem_ctrl_q.mem_read  && cache_miss_start;
  assign b_c_st_hit   = exmem_valid_q && exmem_ctrl_q.mem_write && cache_hit;
  assign b_c_st_miss  = exmem_valid_q && exmem_ctrl_q.mem_write && cache_miss_start;
  assign b_c_evict    = cache_evict;
  assign b_c_lru_2way = (CACHE_ASSOC == 2) && cache_lru_evict_2way;

  // ---- TLB (4) ----
  assign b_t_hit         = tlb_req_hit_done;
  assign b_t_miss_refill = tlb_miss_start;
  assign b_t_evict       = tlb_evict;
  assign b_t_miss_exc    = ptw_active_q && (trap_ex || fetch_misaligned_ex);

  // 44-bit packed bin vector (also drives hit-seen sticky register for clean reporting)
  localparam int NUM_BINS = 44;
  logic [NUM_BINS-1:0] bin_vec;
  logic [NUM_BINS-1:0] bins_seen_q;

  assign bin_vec = {
    b_r_type, b_i_alu, b_load, b_store, b_branch, b_jal, b_jalr, b_lui, b_auipc, b_ecall, b_ebreak,
    b_fwd_exmem, b_fwd_memwb, b_load_use, b_b2b_dep, b_write_x0,
    b_br_t_hit, b_br_t_miss, b_br_nt_hit, b_br_nt_miss,
    b_btb_hit, b_btb_miss, b_btb_alias,
    b_bht_00, b_bht_01, b_bht_10, b_bht_11,
    b_exc_c0, b_exc_c2, b_exc_c4, b_exc_c6, b_exc_c11, b_exc_stall, b_exc_br_repeat,
    b_c_ld_hit, b_c_ld_miss, b_c_st_hit, b_c_st_miss, b_c_evict, b_c_lru_2way,
    b_t_hit, b_t_miss_refill, b_t_evict, b_t_miss_exc
  };

  /* verilator lint_off UNUSEDSIGNAL */
  logic unused_pred_taken;
  assign unused_pred_taken = idex_pred_taken_q ^ trap_taken_ex;
  /* verilator lint_on UNUSEDSIGNAL */

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      prev_fwd_exmem_q        <= 1'b0;
      seen_misaligned_fetch_q <= 1'b0;
      last_misaligned_mepc_q  <= 32'd0;
      bins_seen_q             <= '0;
    end else begin
      if (!mem_stall)
        prev_fwd_exmem_q <= b_fwd_exmem;

      if (trap_taken_q && (mcause_q == 32'd0)) begin
        seen_misaligned_fetch_q <= 1'b1;
        last_misaligned_mepc_q  <= mepc_q;
      end

      bins_seen_q <= bins_seen_q | bin_vec;

      // User coverage points (collected by --coverage-user)
      cover (b_r_type);
      cover (b_i_alu);
      cover (b_load);
      cover (b_store);
      cover (b_branch);
      cover (b_jal);
      cover (b_jalr);
      cover (b_lui);
      cover (b_auipc);
      cover (b_ecall);
      cover (b_ebreak);

      cover (b_fwd_exmem);
      cover (b_fwd_memwb);
      cover (b_load_use);
      cover (b_b2b_dep);
      cover (b_write_x0);

      cover (b_br_t_hit);
      cover (b_br_t_miss);
      cover (b_br_nt_hit);
      cover (b_br_nt_miss);
      cover (b_btb_hit);
      cover (b_btb_miss);
      cover (b_btb_alias);
      cover (b_bht_00);
      cover (b_bht_01);
      cover (b_bht_10);
      cover (b_bht_11);

      cover (b_exc_c0);
      cover (b_exc_c2);
      cover (b_exc_c4);
      cover (b_exc_c6);
      cover (b_exc_c11);
      cover (b_exc_stall);
      cover (b_exc_br_repeat);

      cover (b_c_ld_hit);
      cover (b_c_ld_miss);
      cover (b_c_st_hit);
      cover (b_c_st_miss);
      cover (b_c_evict);
      cover (b_c_lru_2way);

      cover (b_t_hit);
      cover (b_t_miss_refill);
      cover (b_t_evict);
      cover (b_t_miss_exc);
    end
  end

endmodule : func_coverage
`endif
