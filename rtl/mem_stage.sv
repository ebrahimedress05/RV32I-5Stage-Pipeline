// ============================================================
// mem_stage.sv — Data memory stage (Phase 3: TLB + PTW + Cache + dmem).
// ============================================================
module mem_stage import rv32i_pkg::*; #(
    parameter int CACHE_SETS    = 16,
    parameter int CACHE_BLOCK   = 16,
    parameter int CACHE_ASSOC   = 1,
    parameter int MEM_LAT       = 4,
    parameter int TLB_ENABLE    = 1,
    parameter int TLB_ENTRIES   = 8,
    parameter int TLB_PAGE_BITS = 12,
    parameter int PTW_LAT       = 4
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

  localparam int VPN_W = 32 - TLB_PAGE_BITS;

  generate
    if (MEM_LAT < 1) begin : gen_bad_mem_lat
      $fatal(1, "mem_stage: MEM_LAT (%0d) must be >= 1", MEM_LAT);
    end
    if (PTW_LAT < 1) begin : gen_bad_ptw_lat
      $fatal(1, "mem_stage: PTW_LAT (%0d) must be >= 1", PTW_LAT);
    end
  endgenerate

  // CPU-side memory request
  logic req_valid;
  assign req_valid = valid && (ctrl.mem_read || ctrl.mem_write);

  // ---------------- Data TLB + Single-Level PTW ----------------
  logic             tlb_hit;
  logic             tlb_fault;
  logic [31:0]      paddr;

  logic             ptw_active_q;
  int               ptw_cnt_q;
  logic [VPN_W-1:0] ptw_vpn_q;
  logic             tlb_refill_en;
  logic [VPN_W-1:0] tlb_refill_vpn;
  logic [VPN_W-1:0] tlb_refill_ppn;
  logic             tlb_refill_just_done_q;

  // Performance counters (observed by tb_core)
  logic [31:0] tlb_hit_count;
  logic [31:0] tlb_miss_count;
  logic [31:0] tlb_stall_cycles;

  // Single-level hardware page-table walk (identity map PPN=VPN, R=W=1 so all
  // architectural programs match sw/golden_model.py without reserved PTE memory).
  assign tlb_refill_en  = (TLB_ENABLE != 0) && ptw_active_q && (ptw_cnt_q == PTW_LAT - 1);
  assign tlb_refill_vpn = ptw_vpn_q;
  assign tlb_refill_ppn = ptw_vpn_q;

  tlb #(
      .ENTRIES   (TLB_ENTRIES),
      .PAGE_BITS (TLB_PAGE_BITS),
      .ENABLE_TLB(TLB_ENABLE)
  ) tlb_inst (
      .clk          (clk),
      .rst_n        (rst_n),
      .lookup_valid (req_valid),
      .lookup_we    (ctrl.mem_write),
      .vaddr        (alu_result),
      .tlb_hit      (tlb_hit),
      .tlb_fault    (tlb_fault),
      .paddr        (paddr),
      .refill_en    (tlb_refill_en),
      .refill_vpn   (tlb_refill_vpn),
      .refill_ppn   (tlb_refill_ppn),
      .refill_perm_r(1'b1),
      .refill_perm_w(1'b1)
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
      .req_valid     (req_valid && tlb_hit && !tlb_fault),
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

  // Page-table walk FSM and exact 1-count-per-request TLB statistics
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      ptw_active_q           <= 1'b0;
      ptw_cnt_q              <= 0;
      ptw_vpn_q              <= '0;
      tlb_refill_just_done_q <= 1'b0;
      tlb_hit_count          <= 32'd0;
      tlb_miss_count         <= 32'd0;
      tlb_stall_cycles       <= 32'd0;
    end else if (TLB_ENABLE != 0) begin
      if (req_valid && !tlb_hit) begin
        tlb_stall_cycles <= tlb_stall_cycles + 32'd1;
      end

      if (ptw_active_q) begin
        if (ptw_cnt_q == PTW_LAT - 1) begin
          ptw_active_q           <= 1'b0;
          ptw_cnt_q              <= 0;
          tlb_refill_just_done_q <= 1'b1;
        end else begin
          ptw_cnt_q <= ptw_cnt_q + 1;
        end
      end else if (req_valid && !tlb_hit) begin
        // Start hardware page-table walk on TLB miss
        ptw_active_q   <= 1'b1;
        ptw_cnt_q      <= 0;
        ptw_vpn_q      <= alu_result[31 : TLB_PAGE_BITS];
        tlb_miss_count <= tlb_miss_count + 32'd1;
      end else if (req_valid && tlb_hit && cache_ready) begin
        // Count TLB hit exactly once when the request finishes
        if (!tlb_refill_just_done_q) begin
          tlb_hit_count <= tlb_hit_count + 32'd1;
        end
        tlb_refill_just_done_q <= 1'b0;
      end
    end
  end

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
