// ============================================================
// core_top.sv — 5-stage in-order RV32I pipeline top level.
//
// Retirement is observed by tb/tb_core.sv via hierarchical
// references into the MEM/WB registers (memwb_*_q). Do not
// rename those signals without updating tb/tb_core.sv.
// ============================================================
module core_top import rv32i_pkg::*; #(
    parameter int CACHE_SETS    = 16,
    parameter int CACHE_BLOCK   = 16,
    parameter int CACHE_ASSOC   = 1,
    parameter int MEM_LAT       = 4,
    parameter int TLB_ENABLE    = 1,
    parameter int TLB_ENTRIES   = 8,
    parameter int TLB_PAGE_BITS = 12,
    parameter int PTW_LAT       = 4,
    parameter logic [31:0] TRAP_VECTOR = 32'h0000_0100, // default matches Makefile & sw/run_test.py
    parameter int BP_ENTRIES  = 64,
    parameter int BP_DYNAMIC  = 1,
    parameter int ENABLE_ASSERTIONS = 1
) (
    input logic clk,
    input logic rst_n
);

  // ================= IF =================
  logic [31:0] if_pc, if_instr;
  logic        stall_if, stall_id, bubble_ex;
  logic        mem_stall;
  logic        jump_taken_ex;
  logic        trap_ex;        // exception on the instruction currently in EX
  logic        fetch_misaligned_ex; // taken jump/branch target not word-aligned
  logic        ex_misaligned;  // load/store address misaligned (from ex_stage)
  logic        redirect_ex;    // PC must change: jump/branch taken OR trap
  logic [31:0] redirect_pc_ex; // where the PC goes (jump target or trap vector)
  logic [31:0] jump_target_ex;

  // Branch predictor wires
  logic        if_pred_taken;
  logic [31:0] if_pred_target;
  logic        bp_update_en;
  logic        ex_branch_taken;
  logic [31:0] ex_branch_target;
  logic        ex_branch_mispred;

  if_stage if_stage_inst (
      .clk           (clk),
      .rst_n         (rst_n),
      .stall         (stall_if || mem_stall),
      .pc_sel_jump   (redirect_ex && !mem_stall),
      .pc_jump_target(redirect_pc_ex),
      .pred_taken    (if_pred_taken),
      .pred_target   (if_pred_target),
      .pc_out        (if_pc),
      .instr_out     (if_instr)
  );

  // ============== IF/ID register ==============
  logic        ifid_valid_q;
  logic [31:0] ifid_pc_q, ifid_instr_q;
  logic        ifid_pred_taken_q;
  logic [31:0] ifid_pred_target_q;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      ifid_valid_q       <= 1'b0;
      ifid_pc_q          <= 32'd0;
      ifid_instr_q       <= 32'h0000_0013; // NOP
      ifid_pred_taken_q  <= 1'b0;
      ifid_pred_target_q <= 32'd0;
    end else if (mem_stall) begin
      // Freeze IF/ID during cache miss
    end else if (redirect_ex) begin
      ifid_valid_q       <= 1'b0;
      ifid_pc_q          <= 32'd0;
      ifid_instr_q       <= 32'h0000_0013;
      ifid_pred_taken_q  <= 1'b0;
      ifid_pred_target_q <= 32'd0;
    end else if (!stall_id) begin
      ifid_valid_q       <= 1'b1;
      ifid_pc_q          <= if_pc;
      ifid_instr_q       <= if_instr;
      ifid_pred_taken_q  <= if_pred_taken;
      ifid_pred_target_q <= if_pred_target;
    end
  end

  // ================= ID =================
  logic [4:0]  id_rs1_addr, id_rs2_addr, id_rd_addr;
  logic [31:0] id_rs1_data, id_rs2_data, id_imm;
  ctrl_t       id_ctrl;

  logic [4:0]  wb_rd_addr;
  logic [31:0] wb_rd_data;
  logic        wb_rd_we;

  id_stage id_stage_inst (
      .clk       (clk),
      .instr     (ifid_instr_q),
      .wb_rd_addr(wb_rd_addr),
      .wb_rd_data(wb_rd_data),
      .wb_rd_we  (wb_rd_we),
      .rs1_addr  (id_rs1_addr),
      .rs2_addr  (id_rs2_addr),
      .rd_addr   (id_rd_addr),
      .rs1_data  (id_rs1_data),
      .rs2_data  (id_rs2_data),
      .imm       (id_imm),
      .ctrl      (id_ctrl)
  );

  // Exception cause tag decided in ID (illegal / ecall). 0 = none.
  // Misaligned load/store is only known in EX and completes the tag there.
  logic [3:0] id_exc_cause;
  always_comb begin
    if      (id_ctrl.illegal)  id_exc_cause = 4'd2;
    else if (id_ctrl.is_ecall) id_exc_cause = 4'd11;
    else                       id_exc_cause = 4'd0;
  end

  // ============== ID/EX register ==============
  logic        idex_valid_q;
  logic [31:0] idex_pc_q, idex_rs1_q, idex_rs2_q, idex_imm_q;
  logic [4:0]  idex_rs1_addr_q, idex_rs2_addr_q, idex_rd_addr_q;
  ctrl_t       idex_ctrl_q;
  logic [3:0]  idex_exc_cause_q;   // cause tag travelling with the instruction
  logic        idex_pred_taken_q;
  logic [31:0] idex_pred_target_q;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      idex_valid_q       <= 1'b0;
      idex_ctrl_q        <= '0;
      idex_exc_cause_q   <= 4'd0;
      idex_pc_q          <= 32'd0;
      idex_rs1_q         <= 32'd0;
      idex_rs2_q         <= 32'd0;
      idex_imm_q         <= 32'd0;
      idex_rs1_addr_q    <= 5'd0;
      idex_rs2_addr_q    <= 5'd0;
      idex_rd_addr_q     <= 5'd0;
      idex_pred_taken_q  <= 1'b0;
      idex_pred_target_q <= 32'd0;
    end else if (mem_stall) begin
      // Hold ID/EX steady, but capture any retiring MEM/WB value before WB bubbles out
      if (wb_rd_we && (wb_rd_addr != 5'd0)) begin
        if (idex_rs1_addr_q == wb_rd_addr) idex_rs1_q <= wb_rd_data;
        if (idex_rs2_addr_q == wb_rd_addr) idex_rs2_q <= wb_rd_data;
      end
    end else if (redirect_ex || bubble_ex) begin
      idex_valid_q       <= 1'b0;
      idex_ctrl_q        <= '0;
      idex_exc_cause_q   <= 4'd0;
      idex_pc_q          <= 32'd0;
      idex_rs1_q         <= 32'd0;
      idex_rs2_q         <= 32'd0;
      idex_imm_q         <= 32'd0;
      idex_rs1_addr_q    <= 5'd0;
      idex_rs2_addr_q    <= 5'd0;
      idex_rd_addr_q     <= 5'd0;
      idex_pred_taken_q  <= 1'b0;
      idex_pred_target_q <= 32'd0;
    end else begin
      idex_valid_q       <= ifid_valid_q;
      idex_ctrl_q        <= ifid_valid_q ? id_ctrl : '0;
      idex_exc_cause_q   <= ifid_valid_q ? id_exc_cause : 4'd0;
      idex_pc_q          <= ifid_pc_q;
      idex_rs1_q         <= id_rs1_data;
      idex_rs2_q         <= id_rs2_data;
      idex_imm_q         <= id_imm;
      idex_rs1_addr_q    <= id_rs1_addr;
      idex_rs2_addr_q    <= id_rs2_addr;
      idex_rd_addr_q     <= id_rd_addr;
      idex_pred_taken_q  <= ifid_valid_q ? ifid_pred_taken_q  : 1'b0;
      idex_pred_target_q <= ifid_valid_q ? ifid_pred_target_q : 32'd0;
    end
  end

  // ================= EX =================
  logic [31:0] ex_alu_result, ex_store_data;
  logic [1:0]  fwd_a_sel, fwd_b_sel;
  logic [31:0] exmem_alu_result_q, exmem_pc4_q, exmem_fwd_data, memwb_wb_data_q;
  ctrl_t       exmem_ctrl_q;

  // Update predictor once per resolved non-trapping conditional branch (not during mem_stall)
  assign bp_update_en = idex_valid_q && idex_ctrl_q.is_branch
                        && !trap_ex && !fetch_misaligned_ex && !mem_stall;

  // Forward PC+4 for JAL/JALR, otherwise ALU result
  assign exmem_fwd_data = (exmem_ctrl_q.wb_sel == WB_PC4) ? exmem_pc4_q : exmem_alu_result_q;

  ex_stage ex_stage_inst (
      .ctrl             (idex_ctrl_q),
      .pc               (idex_pc_q),
      .rs1_data         (idex_rs1_q),
      .rs2_data         (idex_rs2_q),
      .imm              (idex_imm_q),
      .fwd_a_sel        (fwd_a_sel),
      .fwd_b_sel        (fwd_b_sel),
      .fwd_exmem_data   (exmem_fwd_data),
      .fwd_memwb_data   (memwb_wb_data_q),
      .pred_taken       (idex_pred_taken_q),
      .pred_target      (idex_pred_target_q),
      .alu_result       (ex_alu_result),
      .store_data       (ex_store_data),
      .jump_target      (jump_target_ex),
      .jump_taken       (jump_taken_ex),
      .misaligned       (ex_misaligned),
      .branch_taken_out (ex_branch_taken),
      .branch_target_out(ex_branch_target),
      .branch_mispred   (ex_branch_mispred)
  );

  // Branch Predictor (queried in IF, updated in EX)
  branch_predictor #(
      .ENTRIES       (BP_ENTRIES),
      .ENABLE_DYNAMIC(BP_DYNAMIC)
  ) bp_inst (
      .clk          (clk),
      .rst_n        (rst_n),
      .fetch_pc     (if_pc),
      .pred_taken   (if_pred_taken),
      .pred_target  (if_pred_target),
      .update_en    (bp_update_en),
      .update_pc    (idex_pc_q),
      .update_taken (ex_branch_taken),
      .update_target(ex_branch_target)
  );

  // Branch predictor performance counters (observed by tb_core)
  logic [31:0] bp_branch_count;
  logic [31:0] bp_mispred_count;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      bp_branch_count  <= 32'd0;
      bp_mispred_count <= 32'd0;
    end else if (bp_update_en) begin
      bp_branch_count <= bp_branch_count + 32'd1;
      if (ex_branch_mispred)
        bp_mispred_count <= bp_mispred_count + 32'd1;
    end
  end

  // ---------------- Precise exceptions (taken in EX) ----------------
  // illegal / ecall are flagged by id_stage and travel in idex_ctrl_q.
  // A flushed (wrong-path) instruction has ctrl = '0, so it can never trap.
  assign trap_ex = idex_valid_q && (idex_ctrl_q.illegal || idex_ctrl_q.is_ecall || ex_misaligned);

  // A taken jump/branch to a non word-aligned target: the jump itself retires
  // (it is NOT killed like trap_ex), but the fetch of the target traps, so the
  // PC goes to the handler. Check actual taken transfer, NOT jump_taken_ex
  // (which is 0 when the BTB predicted a taken branch correctly).
  assign fetch_misaligned_ex = idex_valid_q && (
      (idex_ctrl_q.is_jump && (jump_target_ex[1:0] != 2'b00)) ||
      (ex_branch_taken     && (ex_branch_target[1:0] != 2'b00))
  );

  assign redirect_ex    = jump_taken_ex || trap_ex || fetch_misaligned_ex;
  assign redirect_pc_ex = (trap_ex || fetch_misaligned_ex) ? TRAP_VECTOR : jump_target_ex;

  // ---------------- Trap state (internal, no CSR instructions) ----------------
  // Saved once, when the trap is actually taken (not while stalled by a cache miss).
  logic [31:0] mepc_q, mcause_q, exc_cause_ex;
  logic        trap_taken_ex;

  assign trap_taken_ex = (trap_ex || fetch_misaligned_ex) && !mem_stall;

  always_comb begin
    if (trap_ex) begin
      if (idex_exc_cause_q != 4'd0)   exc_cause_ex = {28'd0, idex_exc_cause_q}; // tag from ID
      else if (idex_ctrl_q.mem_write) exc_cause_ex = 32'd6;                     // store address misaligned (EX)
      else                            exc_cause_ex = 32'd4;                     // load address misaligned (EX)
    end else begin
      exc_cause_ex = 32'd0;                                                     // instruction address misaligned
    end
  end

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      mepc_q   <= 32'd0;
      mcause_q <= 32'd0;
    end else if (trap_taken_ex) begin
      mepc_q   <= trap_ex ? idex_pc_q : (ex_branch_taken ? ex_branch_target : jump_target_ex);  // faulting address
      mcause_q <= exc_cause_ex;
    end
  end

  // ============== EX/MEM register ==============
  logic        exmem_valid_q;
  logic [31:0] exmem_store_data_q;
  logic [4:0]  exmem_rd_addr_q;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      exmem_valid_q      <= 1'b0;
      exmem_ctrl_q       <= '0;
      exmem_alu_result_q <= 32'd0;
      exmem_store_data_q <= 32'd0;
      exmem_pc4_q        <= 32'd0;
      exmem_rd_addr_q    <= 5'd0;
    end else if (!mem_stall) begin
      exmem_valid_q      <= idex_valid_q && !trap_ex;   // trapping instr must not retire
      exmem_ctrl_q       <= trap_ex ? ctrl_t'('0) : idex_ctrl_q;
      exmem_alu_result_q <= ex_alu_result;
      exmem_store_data_q <= ex_store_data;
      exmem_pc4_q        <= idex_pc_q + 32'd4;
      exmem_rd_addr_q    <= idex_rd_addr_q;
    end
  end

  // ================= MEM =================
  logic [31:0] mem_rdata;

  mem_stage #(
      .CACHE_SETS   (CACHE_SETS),
      .CACHE_BLOCK  (CACHE_BLOCK),
      .CACHE_ASSOC  (CACHE_ASSOC),
      .MEM_LAT      (MEM_LAT),
      .TLB_ENABLE   (TLB_ENABLE),
      .TLB_ENTRIES  (TLB_ENTRIES),
      .TLB_PAGE_BITS(TLB_PAGE_BITS),
      .PTW_LAT      (PTW_LAT)
  ) mem_stage_inst (
      .clk       (clk),
      .rst_n     (rst_n),
      .valid     (exmem_valid_q),
      .ctrl      (exmem_ctrl_q),
      .alu_result(exmem_alu_result_q),
      .store_data(exmem_store_data_q),
      .mem_rdata (mem_rdata),
      .mem_stall (mem_stall)
  );

  // ============== MEM/WB register ==============
  logic        memwb_valid_q;
  ctrl_t       memwb_ctrl_q;
  logic [31:0] memwb_alu_result_q, memwb_mem_rdata_q, memwb_pc4_q;
  logic [31:0] memwb_store_addr_q, memwb_store_data_q;
  logic [4:0]  memwb_rd_addr_q;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      memwb_valid_q       <= 1'b0;
      memwb_ctrl_q        <= '0;
      memwb_alu_result_q  <= 32'd0;
      memwb_mem_rdata_q   <= 32'd0;
      memwb_pc4_q         <= 32'd0;
      memwb_rd_addr_q     <= 5'd0;
      memwb_store_addr_q  <= 32'd0;
      memwb_store_data_q  <= 32'd0;
    end else if (mem_stall) begin
      // Drain WB into a bubble so tb_core does not double-retire instructions
      memwb_valid_q       <= 1'b0;
      memwb_ctrl_q        <= '0;
    end else begin
      memwb_valid_q       <= exmem_valid_q;
      memwb_ctrl_q        <= exmem_ctrl_q;
      memwb_alu_result_q  <= exmem_alu_result_q;
      memwb_mem_rdata_q   <= mem_rdata;
      memwb_pc4_q         <= exmem_pc4_q;
      memwb_rd_addr_q     <= exmem_rd_addr_q;
      memwb_store_addr_q  <= exmem_alu_result_q;
      memwb_store_data_q  <= exmem_store_data_q;
    end
  end

  // ================= WB =================
  wb_stage wb_stage_inst (
      .ctrl      (memwb_ctrl_q),
      .alu_result(memwb_alu_result_q),
      .mem_rdata (memwb_mem_rdata_q),
      .pc_plus4  (memwb_pc4_q),
      .wb_data   (memwb_wb_data_q)
  );

  assign wb_rd_addr = memwb_rd_addr_q;
  assign wb_rd_data = memwb_wb_data_q;
  assign wb_rd_we   = memwb_valid_q && memwb_ctrl_q.reg_write;

  // ================= Hazard Unit =================
  hazard_unit hazard_unit_inst (
      .id_rs1_addr    (id_rs1_addr),
      .id_rs2_addr    (id_rs2_addr),
      .idex_rs1_addr  (idex_rs1_addr_q),
      .idex_rs2_addr  (idex_rs2_addr_q),
      .idex_rd_addr   (idex_rd_addr_q),
      .idex_mem_read  (idex_valid_q && idex_ctrl_q.mem_read),
      .exmem_rd_addr  (exmem_rd_addr_q),
      .exmem_reg_write(exmem_valid_q && exmem_ctrl_q.reg_write),
      .memwb_rd_addr  (memwb_rd_addr_q),
      .memwb_reg_write(memwb_valid_q && memwb_ctrl_q.reg_write),
      .fwd_a_sel      (fwd_a_sel),
      .fwd_b_sel      (fwd_b_sel),
      .stall_if       (stall_if),
      .stall_id       (stall_id),
      .bubble_ex      (bubble_ex)
  );

`ifndef SYNTHESIS
  pipeline_checker #(
      .ENABLE_ASSERTIONS(ENABLE_ASSERTIONS)
  ) pipeline_checker_inst (
      .clk                (clk),
      .rst_n              (rst_n),
      .if_pc              (if_pc),
      .ifid_valid_q       (ifid_valid_q),
      .ifid_pc_q          (ifid_pc_q),
      .id_rs1_addr        (id_rs1_addr),
      .id_rs2_addr        (id_rs2_addr),
      .id_rs1_data        (id_rs1_data),
      .id_rs2_data        (id_rs2_data),
      .idex_valid_q       (idex_valid_q),
      .idex_pc_q          (idex_pc_q),
      .idex_ctrl_q        (idex_ctrl_q),
      .idex_pred_taken_q  (idex_pred_taken_q),
      .trap_ex            (trap_ex),
      .fetch_misaligned_ex(fetch_misaligned_ex),
      .redirect_ex        (redirect_ex),
      .trap_taken_ex      (trap_taken_ex),
      .mepc_q             (mepc_q),
      .mcause_q           (mcause_q),
      .bp_update_en       (bp_update_en),
      .exmem_valid_q      (exmem_valid_q),
      .exmem_ctrl_q       (exmem_ctrl_q),
      .exmem_pc4_q        (exmem_pc4_q),
      .mem_stall          (mem_stall),
      .dmem_we            (mem_stage_inst.dmem_we),
      .cache_state        (mem_stage_inst.cache_inst.state),
      .tlb_hit            (mem_stage_inst.tlb_hit),
      .tlb_fault          (mem_stage_inst.tlb_fault),
      .memwb_valid_q      (memwb_valid_q),
      .wb_rd_we           (wb_rd_we)
  );

  // Functional coverage (Verilator --coverage-user + printed bin vector)
  logic cov_cache_hit, cov_cache_miss_start, cov_cache_evict, cov_cache_lru_2way;
  logic cov_tlb_hit_done, cov_tlb_miss_start, cov_tlb_evict;
  logic cov_btb_hit, cov_btb_alias;
  logic [1:0] cov_bht_state;

  assign cov_btb_hit        = bp_update_en && bp_inst.gen_bp.btb_valid[bp_inst.gen_bp.upd_idx] &&
                              (bp_inst.gen_bp.btb_tag[bp_inst.gen_bp.upd_idx] == bp_inst.gen_bp.upd_tag);
  assign cov_btb_alias      = bp_update_en && bp_inst.gen_bp.btb_valid[bp_inst.gen_bp.upd_idx] &&
                              (bp_inst.gen_bp.btb_tag[bp_inst.gen_bp.upd_idx] != bp_inst.gen_bp.upd_tag);
  assign cov_bht_state      = bp_inst.gen_bp.bht[bp_inst.gen_bp.upd_idx];

  assign cov_cache_hit        = mem_stage_inst.cache_inst.req_valid && mem_stage_inst.cache_inst.hit &&
                                (mem_stage_inst.cache_inst.state == 2'b00);
  assign cov_cache_miss_start = mem_stage_inst.cache_inst.req_valid && !mem_stage_inst.cache_inst.hit &&
                                (mem_stage_inst.cache_inst.state == 2'b00);
  assign cov_cache_evict      = cov_cache_miss_start &&
                                mem_stage_inst.cache_inst.valid_arr[mem_stage_inst.cache_inst.req_index][mem_stage_inst.cache_inst.victim_way];
  generate
    if (CACHE_ASSOC == 2) begin : gen_cov_lru_2way
      assign cov_cache_lru_2way = cov_cache_evict &&
                                  mem_stage_inst.cache_inst.valid_arr[mem_stage_inst.cache_inst.req_index][0] &&
                                  mem_stage_inst.cache_inst.valid_arr[mem_stage_inst.cache_inst.req_index][1];
    end else begin : gen_cov_lru_dm
      assign cov_cache_lru_2way = 1'b0;
    end
  endgenerate

  assign cov_tlb_hit_done   = (TLB_ENABLE != 0) && mem_stage_inst.req_valid && mem_stage_inst.tlb_hit &&
                              mem_stage_inst.cache_ready && !mem_stage_inst.tlb_refill_just_done_q;
  assign cov_tlb_miss_start = (TLB_ENABLE != 0) && !mem_stage_inst.ptw_active_q &&
                              mem_stage_inst.req_valid && !mem_stage_inst.tlb_hit;
  assign cov_tlb_evict      = (TLB_ENABLE != 0) && mem_stage_inst.tlb_refill_en &&
                              !mem_stage_inst.tlb_inst.gen_tlb.found_invalid &&
                              !mem_stage_inst.tlb_inst.gen_tlb.refill_match;

  func_coverage #(
      .BP_DYNAMIC (BP_DYNAMIC),
      .CACHE_ASSOC(CACHE_ASSOC)
  ) func_coverage_inst (
      .clk                 (clk),
      .rst_n               (rst_n),
      .memwb_valid_q       (memwb_valid_q),
      .memwb_ctrl_q        (memwb_ctrl_q),
      .memwb_rd_addr_q     (memwb_rd_addr_q),
      .idex_valid_q        (idex_valid_q),
      .idex_ctrl_q         (idex_ctrl_q),
      .fwd_a_sel           (fwd_a_sel),
      .fwd_b_sel           (fwd_b_sel),
      .stall_if            (stall_if),
      .stall_id            (stall_id),
      .bubble_ex           (bubble_ex),
      .bp_update_en        (bp_update_en),
      .idex_pred_taken_q   (idex_pred_taken_q),
      .ex_branch_taken     (ex_branch_taken),
      .ex_branch_mispred   (ex_branch_mispred),
      .if_btb_hit          (cov_btb_hit),
      .if_btb_alias        (cov_btb_alias),
      .ex_bht_state        (cov_bht_state),
      .trap_ex             (trap_ex),
      .fetch_misaligned_ex (fetch_misaligned_ex),
      .trap_taken_ex       (trap_taken_ex),
      .trap_taken_q        (pipeline_checker_inst.trap_taken_q),
      .mepc_q              (mepc_q),
      .mcause_q            (mcause_q),
      .mem_stall           (mem_stall),
      .exmem_valid_q       (exmem_valid_q),
      .exmem_ctrl_q        (exmem_ctrl_q),
      .cache_hit           (cov_cache_hit),
      .cache_miss_start    (cov_cache_miss_start),
      .cache_evict         (cov_cache_evict),
      .cache_lru_evict_2way(cov_cache_lru_2way),
      .tlb_req_hit_done    (cov_tlb_hit_done),
      .tlb_miss_start      (cov_tlb_miss_start),
      .tlb_evict           (cov_tlb_evict),
      .ptw_active_q        (mem_stage_inst.ptw_active_q)
  );
`endif

endmodule : core_top

