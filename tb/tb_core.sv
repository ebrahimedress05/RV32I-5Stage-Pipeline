// ============================================================
// tb_core.sv — Verilator 5+ self-checking testbench harness.
// ============================================================
`timescale 1ns/1ps

module tb_core #(
    parameter int CACHE_SETS    = 16,
    parameter int CACHE_BLOCK   = 16,
    parameter int CACHE_ASSOC   = 1,
    parameter int MEM_LAT       = 4,
    parameter int TLB_ENABLE    = 1,
    parameter int TLB_ENTRIES   = 8,
    parameter int TLB_PAGE_BITS = 12,
    parameter int PTW_LAT       = 4,
    parameter int BP_ENTRIES    = 64,
    parameter int BP_DYNAMIC    = 1,
    parameter int ENABLE_ASSERTIONS = 1,
    parameter logic [31:0] TRAP_VECTOR = 32'h0000_0100
);

  logic clk   = 1'b0;
  logic rst_n = 1'b0;

  core_top #(
      .CACHE_SETS   (CACHE_SETS),
      .CACHE_BLOCK  (CACHE_BLOCK),
      .CACHE_ASSOC  (CACHE_ASSOC),
      .MEM_LAT      (MEM_LAT),
      .TLB_ENABLE   (TLB_ENABLE),
      .TLB_ENTRIES  (TLB_ENTRIES),
      .TLB_PAGE_BITS(TLB_PAGE_BITS),
      .PTW_LAT      (PTW_LAT),
      .BP_ENTRIES   (BP_ENTRIES),
      .BP_DYNAMIC   (BP_DYNAMIC),
      .ENABLE_ASSERTIONS(ENABLE_ASSERTIONS),
      .TRAP_VECTOR(TRAP_VECTOR)
  ) dut (
      .clk  (clk),
      .rst_n(rst_n)
  );

  always #5 clk <= ~clk;

  integer trace_fd;
  string  program_hex;
  int     max_cycles;
  int     cycle_count    = 0;
  int     retired_instrs = 0;

  initial begin
    if (!$value$plusargs("PROGRAM=%s", program_hex))
      // Note: .hex files are no longer tracked; run via `make test` or `sw/run_test.py`
      // (which auto-assembles .s -> .hex and passes +PROGRAM=...).
      program_hex = "tb/programs/sample_hazards.hex";
    if (!$value$plusargs("MAX_CYCLES=%d", max_cycles))
      max_cycles = 1000;

    $dumpfile("dump.vcd");
    $dumpvars(0, tb_core);

    $readmemh(program_hex, dut.if_stage_inst.imem_inst.mem);

    trace_fd = $fopen("retire_log.txt", "w");
    if (trace_fd == 0) begin
      $fatal(1, "ERROR: could not open retire_log.txt for writing");
    end

    rst_n = 1'b0;
    repeat (2) @(posedge clk);
    rst_n = 1'b1;

    while (cycle_count < max_cycles) begin
      @(posedge clk);
      cycle_count++;
    end

    $fclose(trace_fd);
    $display("tb_core: reached MAX_CYCLES (%0d) on %s", max_cycles, program_hex);
    $finish;
  end

  logic [31:0] retire_pc;
  assign retire_pc = dut.memwb_pc4_q - 32'd4;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      retired_instrs <= 0;
    end else if (dut.memwb_valid_q) begin
      if (dut.memwb_ctrl_q.is_ebreak) begin
        int hits, misses, stalls, total_acc, total_ret;
        int branches, mispreds;
        int tlb_hits, tlb_misses, tlb_stalls, tlb_acc;
        real hit_rate, cpi_actual, cpi_base, cpi_impact, mispred_rate, tlb_hit_rate;

        hits         = int'(dut.mem_stage_inst.cache_inst.hit_count);
        misses       = int'(dut.mem_stage_inst.cache_inst.miss_count);
        stalls       = int'(dut.mem_stage_inst.cache_inst.stall_cycles);
        tlb_hits     = int'(dut.mem_stage_inst.tlb_hit_count);
        tlb_misses   = int'(dut.mem_stage_inst.tlb_miss_count);
        tlb_stalls   = int'(dut.mem_stage_inst.tlb_stall_cycles);
        tlb_acc      = tlb_hits + tlb_misses;
        tlb_hit_rate = (tlb_acc > 0) ? (100.0 * real'(tlb_hits) / real'(tlb_acc)) : 0.0;
        total_acc    = hits + misses;
        total_ret    = retired_instrs + 1;
        hit_rate     = (total_acc > 0) ? (100.0 * real'(hits) / real'(total_acc)) : 0.0;
        cpi_actual   = real'(cycle_count) / real'(total_ret);
        cpi_base     = real'(cycle_count - stalls - tlb_stalls) / real'(total_ret);
        cpi_impact   = real'(stalls) / real'(total_ret);
        branches     = int'(dut.bp_branch_count);
        mispreds     = int'(dut.bp_mispred_count);
        mispred_rate = (branches > 0) ? (100.0 * real'(mispreds) / real'(branches)) : 0.0;

        $fclose(trace_fd);
        $display("tb_core: EBREAK retired at PC=0x%08h after %0d cycles (%s)",
                 retire_pc, cycle_count, program_hex);
        $display("[PHASE2 BP STATS | MODE=%s ENTRIES=%0d] Cycles=%0d | Retired=%0d | CPI=%0.2f (Base=%0.2f) | Branches=%0d Mispreds=%0d MispredRate=%0.1f%%",
                 (BP_DYNAMIC != 0) ? "Dynamic_2Bit_BTB" : "Static_Not_Taken",
                 BP_ENTRIES, cycle_count, total_ret, cpi_actual, cpi_base,
                 branches, mispreds, mispred_rate);
        $display("[PHASE3 TLB STATS | ENTRIES=%0d PAGE=%0dB ENABLE=%0d] Hits=%0d Misses=%0d HitRate=%0.1f%% | StallCycles=%0d",
                 TLB_ENTRIES, (1 << TLB_PAGE_BITS), TLB_ENABLE,
                 tlb_hits, tlb_misses, tlb_hit_rate, tlb_stalls);
        $display("[PHASE3 STATS | SETS=%0d BLOCK=%0dB ASSOC=%0d] Hits=%0d Misses=%0d HitRate=%0.1f%% | StallCycles=%0d | Retired=%0d | CPI=%0.2f (Base=%0.2f, DeltaCPI=+%0.2f)",
                 CACHE_SETS, CACHE_BLOCK, CACHE_ASSOC,
                 hits, misses, hit_rate, stalls, total_ret,
                 cpi_actual, cpi_base, cpi_impact);
        $display("[BONUS FUNC COV] bins=%011h hit=%0d/44",
                 dut.func_coverage_inst.bins_seen_q,
                 $countones(dut.func_coverage_inst.bins_seen_q));
        $finish;
      end else begin
        retired_instrs <= retired_instrs + 1;
        if (dut.memwb_ctrl_q.reg_write && (dut.memwb_rd_addr_q != 5'd0)) begin
          $fdisplay(trace_fd, "%08h R %0d %08h",
                    retire_pc, dut.memwb_rd_addr_q, dut.memwb_wb_data_q);
        end else if (dut.memwb_ctrl_q.mem_write) begin
          $fdisplay(trace_fd, "%08h M %08h %08h %0d",
                    retire_pc, dut.memwb_store_addr_q, dut.memwb_store_data_q,
                    dut.memwb_ctrl_q.mem_size);
        end
      end
    end
  end

`ifdef VERILATOR
  final begin
    $c("\n#if VM_COVERAGE\nVerilated::threadContextp()->coveragep()->write(\"logs/coverage.dat\");\n#endif\n");
  end
`endif

endmodule : tb_core

