// ============================================================
// ex_stage.sv — ALU, forwarding muxes, JAL/JALR & branch target
// resolution, and misprediction detection.
//
// fwd_a_sel / fwd_b_sel encodings (from hazard_unit.sv):
//   2'b00 = no forwarding (use ID/EX register value)
//   2'b01 = forward from EX/MEM stage
//   2'b10 = forward from MEM/WB stage
// ============================================================
module ex_stage import rv32i_pkg::*; (
    input  ctrl_t       ctrl,
    input  logic [31:0] pc,
    input  logic [31:0] rs1_data,
    input  logic [31:0] rs2_data,
    input  logic [31:0] imm,
    input  logic [1:0]  fwd_a_sel,
    input  logic [1:0]  fwd_b_sel,
    input  logic [31:0] fwd_exmem_data,
    input  logic [31:0] fwd_memwb_data,
    input  logic        pred_taken,
    input  logic [31:0] pred_target,
    output logic [31:0] alu_result,
    output logic [31:0] store_data,
    output logic [31:0] jump_target,
    output logic        jump_taken,
    output logic        misaligned,  // load/store address not aligned to its size
    output logic        branch_taken_out,
    output logic [31:0] branch_target_out,
    output logic        branch_mispred
);

  logic [31:0] rs1_fwd, rs2_fwd;
  logic [31:0] op_a, op_b;

  always_comb begin
    unique case (fwd_a_sel)
      2'b01:   rs1_fwd = fwd_exmem_data;
      2'b10:   rs1_fwd = fwd_memwb_data;
      default: rs1_fwd = rs1_data;
    endcase
    unique case (fwd_b_sel)
      2'b01:   rs2_fwd = fwd_exmem_data;
      2'b10:   rs2_fwd = fwd_memwb_data;
      default: rs2_fwd = rs2_data;
    endcase
  end

  assign store_data = rs2_fwd;

  always_comb begin
    op_a = (ctrl.opa_sel == OP_A_PC)  ? pc  : rs1_fwd;
    op_b = (ctrl.opb_sel == OP_B_IMM) ? imm : rs2_fwd;
  end

  alu alu_inst (
      .op    (ctrl.alu_op),
      .a     (op_a),
      .b     (op_b),
      .result(alu_result)
  );

  // ---------------- Misaligned load/store detection ----------------
  // alu_result is the effective address (rs1_fwd + imm), already forwarded.
  // Halfword needs addr[0] == 0, word needs addr[1:0] == 0, byte is always OK.
  // This MUST be known in EX: the cache is written in MEM, one stage later.
  always_comb begin
    misaligned = 1'b0;
    if (ctrl.mem_read || ctrl.mem_write) begin
      unique case (ctrl.mem_size)
        2'b01:   misaligned = alu_result[0];
        2'b10:   misaligned = |alu_result[1:0];
        default: misaligned = 1'b0;
      endcase
    end
  end

  // ---------------- Branch comparator (Phase 2) ----------------
  // Uses the FORWARDED operands, never the raw ID/EX values.
  logic        branch_cond;    // condition result (valid only if is_branch)
  logic        branch_taken;   // branch resolved taken
  logic [31:0] branch_target;  // PC + imm_b (decode puts imm_b on `imm`)
  logic [31:0] pc_plus4;

  always_comb begin
    unique case (ctrl.branch_funct3)
      3'b000:  branch_cond = (rs1_fwd == rs2_fwd);                    // BEQ
      3'b001:  branch_cond = (rs1_fwd != rs2_fwd);                    // BNE
      3'b100:  branch_cond = ($signed(rs1_fwd) <  $signed(rs2_fwd));  // BLT
      3'b101:  branch_cond = ($signed(rs1_fwd) >= $signed(rs2_fwd));  // BGE
      3'b110:  branch_cond = (rs1_fwd <  rs2_fwd);                    // BLTU
      3'b111:  branch_cond = (rs1_fwd >= rs2_fwd);                    // BGEU
      default: branch_cond = 1'b0;
    endcase
  end

  assign branch_taken      = ctrl.is_branch && branch_cond;
  assign branch_target     = pc + imm;
  assign pc_plus4          = pc + 32'd4;
  assign branch_taken_out  = branch_taken;
  assign branch_target_out = branch_target;

  // Misprediction: direction mismatch OR taken with wrong BTB target
  assign branch_mispred = ctrl.is_branch && (
      (branch_taken != pred_taken) ||
      (branch_taken && (pred_target != branch_target))
  );

  // ---------------- Redirect (taken + target pair) ----------------
  // JAL    target = PC + imm
  // JALR   target = (rs1 + imm) & ~1
  // Branch target = PC + imm_b (if taken) or PC + 4 (if false-taken mispred)
  // Correctly predicted branches do NOT flush or redirect.
  always_comb begin
    jump_taken = ctrl.is_jump || branch_mispred;

    if (ctrl.is_branch)                jump_target = branch_taken ? branch_target : pc_plus4;
    else if (ctrl.opa_sel == OP_A_RS1) jump_target = (rs1_fwd + imm) & ~32'd1;
    else                               jump_target = pc + imm;
  end

endmodule : ex_stage
