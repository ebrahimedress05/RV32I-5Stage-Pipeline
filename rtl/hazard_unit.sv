// ============================================================
// hazard_unit.sv — PHASE 1 STUB
// ------------------------------------------------------------
// As shipped, this module outputs no forwarding and no stalls,
// so back-to-back RAW hazards and load-use hazards compute
// wrong results.
//
// Phase 1 TODO:
//   1. FORWARDING (fwd_a_sel, fwd_b_sel):
//      Compare idex_rs1_addr / idex_rs2_addr against:
//        - exmem_rd_addr (when exmem_reg_write && exmem_rd_addr != 0) -> 2'b01
//        - memwb_rd_addr (when memwb_reg_write && memwb_rd_addr != 0) -> 2'b10
//      EX/MEM (2'b01) MUST take priority over MEM/WB (2'b10).
//
//   2. LOAD-USE STALL (stall_if, stall_id, bubble_ex):
//      When idex_mem_read && (idex_rd_addr != 0) &&
//           (idex_rd_addr == id_rs1_addr || idex_rd_addr == id_rs2_addr):
//      Assert stall_if = 1, stall_id = 1, bubble_ex = 1 for 1 cycle.
// ============================================================
module hazard_unit import rv32i_pkg::*; (
    input  logic [4:0] id_rs1_addr,
    input  logic [4:0] id_rs2_addr,

    input  logic [4:0] idex_rs1_addr,
    input  logic [4:0] idex_rs2_addr,
    input  logic [4:0] idex_rd_addr,
    input  logic       idex_mem_read,

    input  logic [4:0] exmem_rd_addr,
    input  logic       exmem_reg_write,

    input  logic [4:0] memwb_rd_addr,
    input  logic       memwb_reg_write,

    output logic [1:0] fwd_a_sel,
    output logic [1:0] fwd_b_sel,
    output logic       stall_if,
    output logic       stall_id,
    output logic       bubble_ex
);

  /* verilator lint_off UNUSEDSIGNAL */
  // ---------------- STUB: replace below in Phase 1 ----------------
  // A stage can forward only if it writes a register other than x0
  logic exmem_fwd_ok, memwb_fwd_ok;
  assign exmem_fwd_ok = exmem_reg_write && (exmem_rd_addr != 5'd0);
  assign memwb_fwd_ok = memwb_reg_write && (memwb_rd_addr != 5'd0);

  // FORWARDING: each operand is decided independently, EX/MEM has priority
  always_comb begin
    if (exmem_fwd_ok && (exmem_rd_addr == idex_rs1_addr))
      fwd_a_sel = 2'b01;
    else if (memwb_fwd_ok && (memwb_rd_addr == idex_rs1_addr))
      fwd_a_sel = 2'b10;
    else
      fwd_a_sel = 2'b00;

    if (exmem_fwd_ok && (exmem_rd_addr == idex_rs2_addr))
      fwd_b_sel = 2'b01;
    else if (memwb_fwd_ok && (memwb_rd_addr == idex_rs2_addr))
      fwd_b_sel = 2'b10;
    else
      fwd_b_sel = 2'b00;
  end

  // LOAD-USE STALL: one cycle, all three signals move together
  logic load_use;
  assign load_use = idex_mem_read && (idex_rd_addr != 5'd0) &&
                    ((idex_rd_addr == id_rs1_addr) || (idex_rd_addr == id_rs2_addr));

  assign stall_if  = load_use;
  assign stall_id  = load_use;
  assign bubble_ex = load_use;
  // ---------------- end stub ----------------
  /* verilator lint_on UNUSEDSIGNAL */

endmodule : hazard_unit
