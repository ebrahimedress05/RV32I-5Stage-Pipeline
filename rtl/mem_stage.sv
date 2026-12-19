// ============================================================
// mem_stage.sv — Data memory stage (Phase 3: TLB + Cache + Fixed-Latency dmem).
// ============================================================
module mem_stage import rv32i_pkg::*; #(
    parameter int CACHE_SETS  = 16,
    parameter int CACHE_BLOCK = 16,
    parameter int CACHE_ASSOC = 1,
    parameter int MEM_LAT     = 4
) (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        valid,
    input  ctrl_t       ctrl,
    input  logic [31:0] alu_result,   // Virtual byte address
    input  logic [31:0] store_data,
    output logic [31:0] mem_rdata,
    output logic        mem_stall
);

  generate
    if (MEM_LAT < 1) begin : gen_bad_mem_lat
      $fatal(1, "mem_stage: MEM_LAT (%0d) must be >= 1", MEM_LAT);
    end
  endgenerate

  // CPU-side memory request
  logic req_valid;
  assign req_valid = valid && (ctrl.mem_read || ctrl.mem_write);

  // ---------------- TLB (currently pass-through stub) ----------------
  logic        tlb_hit;
  logic [31:0] paddr;

  tlb tlb_inst (
      .clk         (clk),
      .rst_n       (rst_n),
      .lookup_valid(req_valid),
      .vaddr       (alu_result),
      .tlb_hit     (tlb_hit),
      .paddr       (paddr),
      .refill_en   (1'b0),
      .refill_vpn  ('0),
      .refill_ppn  ('0)
  );

  // ---------------- Data Cache ----------------
  logic [31:0] cache_rdata;
  logic        cache_ready;

  logic        mem_req_valid;
  logic        mem_req_we;
  logic [31:0] mem_req_addr;
  logic [31:0] mem_req_wdata;
  logic [31:0] mem_resp_rdata;
  logic        mem_resp_ready;

  cache #(
      .NUM_SETS  (CACHE_SETS),
      .BLOCK_SIZE(CACHE_BLOCK),
      .ASSOC     (CACHE_ASSOC)
  ) cache_inst (
      .clk           (clk),
      .rst_n         (rst_n),
      .req_valid     (req_valid && tlb_hit),
      .req_we        (ctrl.mem_write),
      .req_addr      (paddr),
      .req_wdata     (store_data),
      .req_size      (ctrl.mem_size),
      .resp_rdata    (cache_rdata),
      .resp_ready    (cache_ready),
      .mem_req_valid (mem_req_valid),
      .mem_req_we    (mem_req_we),
      .mem_req_addr  (mem_req_addr),
      .mem_req_wdata (mem_req_wdata),
      .mem_resp_rdata(mem_resp_rdata),
      .mem_resp_ready(mem_resp_ready)
  );

  // Stall pipeline whenever a memory request is waiting on cache/TLB
  assign mem_stall = req_valid && (!tlb_hit || !cache_ready);

  // ---------------- Fixed-Latency Backing Memory (dmem) ----------------
  int          lat_cnt;
  logic        dmem_we;
  logic [31:0] dmem_rdata;

  // Commit write to dmem on the final latency cycle of a write beat
  assign dmem_we = mem_req_valid && mem_req_we && !mem_resp_ready && (lat_cnt == MEM_LAT - 1);

  dmem #(.BYTES(16384)) dmem_inst (
      .clk        (clk),
      .addr       (mem_req_addr),
      .wdata      (mem_req_wdata),
      .we         (dmem_we),
      .size       (2'b10),   // Cache always transfers 32-bit aligned words
      .is_unsigned(1'b0),
      .rdata      (dmem_rdata)
  );

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      lat_cnt        <= 0;
      mem_resp_ready <= 1'b0;
      mem_resp_rdata <= 32'd0;
    end else begin
      mem_resp_ready <= 1'b0;
      if (mem_req_valid && !mem_resp_ready) begin
        if (lat_cnt == MEM_LAT - 1) begin
          lat_cnt        <= 0;
          mem_resp_ready <= 1'b1;
          mem_resp_rdata <= dmem_rdata;
        end else begin
          lat_cnt <= lat_cnt + 1;
        end
      end else begin
        lat_cnt <= 0;
      end
    end
  end

  // ---------------- Load Sign / Zero Extension ----------------
  always_comb begin
    unique case (ctrl.mem_size)
      2'b00:   mem_rdata = ctrl.mem_unsigned ? {24'd0, cache_rdata[7:0]}
                                             : {{24{cache_rdata[7]}},  cache_rdata[7:0]};
      2'b01:   mem_rdata = ctrl.mem_unsigned ? {16'd0, cache_rdata[15:0]}
                                             : {{16{cache_rdata[15]}}, cache_rdata[15:0]};
      default: mem_rdata = cache_rdata;
    endcase
  end

endmodule : mem_stage
