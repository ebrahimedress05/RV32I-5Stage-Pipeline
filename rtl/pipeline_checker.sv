// ============================================================
// pipeline_checker.sv — Simulation-only pipeline invariant assertions
// ------------------------------------------------------------
// Consolidates all RV32I 5-stage pipeline invariant checks in one place.
// Guarded by `ifndef SYNTHESIS at instantiation (in core_top.sv) and
// gated by ENABLE_ASSERTIONS (controlled via Makefile ASSERTIONS=1/0).
// TRAP log display stays active whenever `ifndef SYNTHESIS so run_test.py
// can always verify mepc_q / mcause_q.
// ============================================================
`ifndef SYNTHESIS
module pipeline_checker import rv32i_pkg::*; #(
    parameter int ENABLE_ASSERTIONS = 1
) (
    input  logic        clk,
    input  logic        rst_n,

    // IF / PC
    input  logic [31:0] if_pc,

    // IF/ID
    input  logic        ifid_valid_q,
    input  logic [31:0] ifid_pc_q,

    // ID / Regfile read
    input  logic [4:0]  id_rs1_addr,
    input  logic [4:0]  id_rs2_addr,
    input  logic [31:0] id_rs1_data,
    input  logic [31:0] id_rs2_data,

    // ID/EX
    input  logic        idex_valid_q,
    input  logic [31:0] idex_pc_q,
    input  ctrl_t       idex_ctrl_q,
    input  logic        idex_pred_taken_q,

    // EX / Branch predictor / Trap control
    input  logic        trap_ex,
    input  logic        fetch_misaligned_ex,
    input  logic        redirect_ex,
    input  logic        trap_taken_ex,
    input  logic [31:0] mepc_q,
    input  logic [31:0] mcause_q,
    input  logic        bp_update_en,

    // EX/MEM
    input  logic        exmem_valid_q,
    input  ctrl_t       exmem_ctrl_q,
    input  logic [31:0] exmem_pc4_q,

    // MEM / Cache / TLB
    input  logic        mem_stall,
    input  logic        dmem_we,
    input  logic [1:0]  cache_state,
    input  logic        tlb_hit,
    input  logic        tlb_fault,

    // MEM/WB / WB
    input  logic        memwb_valid_q,
    input  logic        wb_rd_we
);

  logic [31:0] cycle_q;
  logic        prev_rst_n;
  logic        prev_mem_stall;
  logic        prev_redirect_ex;
  logic        trap_ex_taken_q;
  logic        trap_taken_q;
  logic        prev_ifid_valid_q, prev_idex_valid_q, prev_exmem_valid_q;
  logic [31:0] prev_ifid_pc_q, prev_idex_pc_q, prev_exmem_pc4_q;
  logic [31:0] prev_mepc_q, prev_mcause_q;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      cycle_q            <= 32'd0;
      prev_rst_n         <= 1'b0;
      prev_mem_stall     <= 1'b0;
      prev_redirect_ex   <= 1'b0;
      trap_ex_taken_q    <= 1'b0;
      trap_taken_q       <= 1'b0;
      prev_ifid_valid_q  <= 1'b0;
      prev_idex_valid_q  <= 1'b0;
      prev_exmem_valid_q <= 1'b0;
      prev_ifid_pc_q     <= 32'd0;
      prev_idex_pc_q     <= 32'd0;
      prev_exmem_pc4_q   <= 32'd0;
      prev_mepc_q        <= 32'd0;
      prev_mcause_q      <= 32'd0;
    end else begin
      cycle_q            <= cycle_q + 32'd1;
      prev_rst_n         <= 1'b1;
      prev_mem_stall     <= mem_stall;
      prev_redirect_ex   <= redirect_ex;
      trap_ex_taken_q    <= trap_ex && !mem_stall;
      trap_taken_q       <= trap_taken_ex;
      prev_ifid_valid_q  <= ifid_valid_q;
      prev_idex_valid_q  <= idex_valid_q;
      prev_exmem_valid_q <= exmem_valid_q;
      prev_ifid_pc_q     <= ifid_pc_q;
      prev_idex_pc_q     <= idex_pc_q;
      prev_exmem_pc4_q   <= exmem_pc4_q;
      prev_mepc_q        <= mepc_q;
      prev_mcause_q      <= mcause_q;
    end
  end

  // Always print TRAP line when `ifndef SYNTHESIS so sw/run_test.py can verify mepc/mcause
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      // inactive in reset
    end else if (trap_taken_q) begin
      $display("TRAP: mepc=0x%08x mcause=%0d", mepc_q, mcause_q);
    end
  end

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      // assertions disabled in reset
    end else if (ENABLE_ASSERTIONS != 0) begin
      // ---- 1. PC invariants ----
      assert (if_pc[1:0] == 2'b00)
        else $fatal(1, "[ASSERT cyc=%0d] PC misaligned: if_pc=0x%08x", cycle_q, if_pc);

      // ---- 2. Regfile / WB invariants ----
      assert (!(id_rs1_addr == 5'd0 && id_rs1_data != 32'd0))
        else $fatal(1, "[ASSERT cyc=%0d] x0 read non-zero on rs1: 0x%08x", cycle_q, id_rs1_data);
      assert (!(id_rs2_addr == 5'd0 && id_rs2_data != 32'd0))
        else $fatal(1, "[ASSERT cyc=%0d] x0 read non-zero on rs2: 0x%08x", cycle_q, id_rs2_data);
      assert (!(wb_rd_we && !memwb_valid_q))
        else $fatal(1, "[ASSERT cyc=%0d] regfile write enabled on invalid WB slot", cycle_q);

      // ---- 3. Trap / exception invariants ----
      assert (!(trap_taken_ex && mem_stall))
        else $fatal(1, "[ASSERT cyc=%0d] trap_taken_ex asserted during mem_stall (PC=0x%08x)", cycle_q, idex_pc_q);
      assert (!(!idex_valid_q && (trap_ex || fetch_misaligned_ex)))
        else $fatal(1, "[ASSERT cyc=%0d] exception raised on invalid ID/EX slot", cycle_q);

      if (trap_taken_q) begin
        assert (mcause_q == 32'd0 || mcause_q == 32'd2 || mcause_q == 32'd4 ||
                mcause_q == 32'd6 || mcause_q == 32'd11)
          else $error("[ASSERT cyc=%0d] illegal mcause_q=%0d (mepc=0x%08x)", cycle_q, mcause_q, mepc_q);
        assert (mcause_q == 32'd0 || mepc_q[1:0] == 2'b00)
          else $error("[ASSERT cyc=%0d] mepc_q not word-aligned: 0x%08x (mcause=%0d)", cycle_q, mepc_q, mcause_q);
        assert (!(trap_ex || fetch_misaligned_ex))
          else $error("[ASSERT cyc=%0d] back-to-back trap: younger instr survived flush (PC=0x%08x)", cycle_q, idex_pc_q);
      end

      if (trap_ex_taken_q) begin
        assert (!exmem_valid_q && !exmem_ctrl_q.reg_write && !exmem_ctrl_q.mem_write && !exmem_ctrl_q.mem_read)
          else $fatal(1, "[ASSERT cyc=%0d] trapping instr leaked into EX/MEM (valid=%0d rw=%0d mw=%0d mr=%0d)",
                      cycle_q, exmem_valid_q, exmem_ctrl_q.reg_write, exmem_ctrl_q.mem_write, exmem_ctrl_q.mem_read);
      end

      // ---- 4. Flush / redirect invariants ----
      if (prev_rst_n && prev_redirect_ex && !prev_mem_stall) begin
        assert (!ifid_valid_q && !idex_valid_q)
          else $fatal(1, "[ASSERT cyc=%0d] redirect_ex failed to flush IF/ID (%0d) and ID/EX (%0d)",
                      cycle_q, ifid_valid_q, idex_valid_q);
      end

      // ---- 5. Stall invariants ----
      if (prev_rst_n && prev_mem_stall) begin
        assert (ifid_valid_q == prev_ifid_valid_q && ifid_pc_q == prev_ifid_pc_q)
          else $fatal(1, "[ASSERT cyc=%0d] IF/ID changed during mem_stall (PC 0x%08x -> 0x%08x)",
                      cycle_q, prev_ifid_pc_q, ifid_pc_q);
        assert (idex_valid_q == prev_idex_valid_q && idex_pc_q == prev_idex_pc_q)
          else $fatal(1, "[ASSERT cyc=%0d] ID/EX changed during mem_stall (PC 0x%08x -> 0x%08x)",
                      cycle_q, prev_idex_pc_q, idex_pc_q);
        assert (exmem_valid_q == prev_exmem_valid_q && exmem_pc4_q == prev_exmem_pc4_q)
          else $fatal(1, "[ASSERT cyc=%0d] EX/MEM changed during mem_stall (PC4 0x%08x -> 0x%08x)",
                      cycle_q, prev_exmem_pc4_q, exmem_pc4_q);
        assert (mepc_q == prev_mepc_q && mcause_q == prev_mcause_q)
          else $fatal(1, "[ASSERT cyc=%0d] mepc/mcause changed during mem_stall", cycle_q);
        assert (!memwb_valid_q && !wb_rd_we)
          else $fatal(1, "[ASSERT cyc=%0d] MEM/WB failed to drain bubble during mem_stall", cycle_q);
      end

      // ---- 6. Branch predictor invariants ----
      assert (!(idex_valid_q && !mem_stall && idex_pred_taken_q && !idex_ctrl_q.is_branch))
        else $fatal(1, "[ASSERT cyc=%0d] pred_taken asserted on non-branch at PC=0x%08x", cycle_q, idex_pc_q);
      assert (!(bp_update_en && (trap_ex || fetch_misaligned_ex || mem_stall)))
        else $fatal(1, "[ASSERT cyc=%0d] bp_update_en asserted during trap/misaligned/stall (PC=0x%08x)",
                    cycle_q, idex_pc_q);
      assert (!(bp_update_en && (!idex_valid_q || !idex_ctrl_q.is_branch)))
        else $fatal(1, "[ASSERT cyc=%0d] bp_update_en asserted on invalid/non-branch (PC=0x%08x)",
                    cycle_q, idex_pc_q);

      // ---- 7. Memory / Cache / TLB invariants ----
      assert (!(dmem_we && !exmem_valid_q))
        else $fatal(1, "[ASSERT cyc=%0d] dmem_we asserted on invalid EX/MEM slot", cycle_q);
      assert (!(dmem_we && (cache_state != 2'b01)))
        else $fatal(1, "[ASSERT cyc=%0d] dmem_we asserted outside S_WRITEBACK (state=%0d, PC4=0x%08x)",
                    cycle_q, cache_state, exmem_pc4_q);
      assert (!(dmem_we && exmem_ctrl_q.mem_read && !exmem_ctrl_q.mem_write && (cache_state != 2'b01)))
        else $fatal(1, "[ASSERT cyc=%0d] dmem_we asserted on a non-writeback load (PC4=0x%08x)", cycle_q, exmem_pc4_q);
      assert (!(dmem_we && (!tlb_hit || tlb_fault)))
        else $fatal(1, "[ASSERT cyc=%0d] dmem_we asserted during TLB miss/fault (hit=%0d fault=%0d)",
                    cycle_q, tlb_hit, tlb_fault);
    end
  end

endmodule : pipeline_checker
`endif
