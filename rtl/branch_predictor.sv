// ============================================================
// branch_predictor.sv — 2-Bit Saturating Counter BHT + Tagged BTB
// ============================================================
module branch_predictor #(
    parameter int ENTRIES        = 64,
    parameter int ENABLE_DYNAMIC = 1
) (
    input  logic        clk,
    input  logic        rst_n,

    // Fetch-stage prediction query (combinational)
    input  logic [31:0] fetch_pc,
    output logic        pred_taken,
    output logic [31:0] pred_target,

    // Execute-stage resolution update (sequential)
    input  logic        update_en,
    input  logic [31:0] update_pc,
    input  logic        update_taken,
    input  logic [31:0] update_target
);

  localparam int IDX_W = $clog2(ENTRIES);
  localparam int TAG_W = 32 - IDX_W - 2;

  // Enforce ENTRIES is a power of 2 and >= 2
  generate
    if ((ENTRIES < 2) || ((ENTRIES & (ENTRIES - 1)) != 0)) begin : gen_invalid_entries
      $fatal(1, "branch_predictor: ENTRIES (%0d) must be a power of 2 and >= 2", ENTRIES);
    end else begin : gen_bp

  // BHT: 2-bit saturating counters (00=SNT, 01=WNT, 10=WT, 11=ST)
  logic [1:0]       bht        [0:ENTRIES-1];

  // BTB: direct-mapped tagged target buffer
  logic             btb_valid  [0:ENTRIES-1];
  logic [TAG_W-1:0] btb_tag    [0:ENTRIES-1];
  logic [31:0]      btb_target [0:ENTRIES-1];

  // Address slicing (ignore PC[1:0] since RV32I instructions are 4-byte aligned)
  logic [IDX_W-1:0] fetch_idx, upd_idx;
  logic [TAG_W-1:0] fetch_tag, upd_tag;

  assign fetch_idx = fetch_pc[IDX_W+1 : 2];
  assign fetch_tag = fetch_pc[31 : IDX_W+2];

  assign upd_idx   = update_pc[IDX_W+1 : 2];
  assign upd_tag   = update_pc[31 : IDX_W+2];

  // ---------------- Combinational Lookup (IF stage) ----------------
  logic btb_hit;
  assign btb_hit = btb_valid[fetch_idx] && (btb_tag[fetch_idx] == fetch_tag);

  always_comb begin
    if (ENABLE_DYNAMIC == 0) begin
      pred_taken  = 1'b0;
      pred_target = fetch_pc + 32'd4;
    end else if (btb_hit && bht[fetch_idx][1]) begin
      pred_taken  = 1'b1;
      pred_target = btb_target[fetch_idx];
    end else begin
      pred_taken  = 1'b0;
      pred_target = fetch_pc + 32'd4;
    end
  end

  // ---------------- Sequential Update (EX stage) ----------------
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      for (int i = 0; i < ENTRIES; i++) begin
        bht[i]        <= 2'b01; // Weakly Not-Taken
        btb_valid[i]  <= 1'b0;
        btb_tag[i]    <= '0;
        btb_target[i] <= 32'd0;
      end
    end else if ((ENABLE_DYNAMIC != 0) && update_en) begin
      // Update 2-bit saturating counter
      unique case (bht[upd_idx])
        2'b00: bht[upd_idx] <= update_taken ? 2'b01 : 2'b00;
        2'b01: bht[upd_idx] <= update_taken ? 2'b10 : 2'b00;
        2'b10: bht[upd_idx] <= update_taken ? 2'b11 : 2'b01;
        2'b11: bht[upd_idx] <= update_taken ? 2'b11 : 2'b10;
      endcase

      // Allocate / refresh BTB entry on taken branches
      if (update_taken) begin
        btb_valid[upd_idx]  <= 1'b1;
        btb_tag[upd_idx]    <= upd_tag;
        btb_target[upd_idx] <= update_target;
      end
    end
  end

    end
  endgenerate

endmodule : branch_predictor
