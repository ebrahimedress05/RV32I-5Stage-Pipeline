// ============================================================
// tlb.sv — Parameterized Fully-Associative Data TLB
// ------------------------------------------------------------
// Maps virtual page numbers (VPN) to physical page numbers (PPN)
// with valid and R/W permission bits and true LRU replacement.
// Setting ENABLE_TLB = 0 restores the identity-mapping bypass.
// ============================================================
module tlb #(
    parameter int ENTRIES    = 8,
    parameter int PAGE_BITS  = 12,  // 4 KB pages
    parameter int ENABLE_TLB = 1    // 1 = enabled, 0 = identity bypass
) (
    input  logic                   clk,
    input  logic                   rst_n,

    // Translation lookup (combinational)
    input  logic                   lookup_valid,
    input  logic                   lookup_we,
    input  logic [31:0]            vaddr,
    output logic                   tlb_hit,
    output logic                   tlb_fault,
    output logic [31:0]            paddr,

    // Refill interface (from hardware page walker or software fill)
    input  logic                   refill_en,
    input  logic [31-PAGE_BITS:0]  refill_vpn,
    input  logic [31-PAGE_BITS:0]  refill_ppn,
    input  logic                   refill_perm_r,
    input  logic                   refill_perm_w
);

  localparam int VPN_W = 32 - PAGE_BITS;
  localparam int IDX_W = (ENTRIES > 1) ? $clog2(ENTRIES) : 1;
  localparam int AGE_W = (ENTRIES > 1) ? $clog2(ENTRIES) : 1;

  generate
    if (ENTRIES < 2) begin : gen_bad_entries
      $fatal(1, "tlb: ENTRIES (%0d) must be >= 2", ENTRIES);
    end else if ((PAGE_BITS < 4) || (PAGE_BITS > 20)) begin : gen_bad_page_bits
      $fatal(1, "tlb: PAGE_BITS (%0d) must be between 4 and 20", PAGE_BITS);
    end else begin : gen_tlb
      // Entry arrays
      logic             valid_arr  [0:ENTRIES-1];
      logic [VPN_W-1:0] vpn_arr    [0:ENTRIES-1];
      logic [VPN_W-1:0] ppn_arr    [0:ENTRIES-1];
      logic             perm_r_arr [0:ENTRIES-1];
      logic             perm_w_arr [0:ENTRIES-1];

      // True LRU age rank: 0 = MRU, ENTRIES-1 = LRU
      logic [AGE_W-1:0] lru_age    [0:ENTRIES-1];

      logic [VPN_W-1:0]     lookup_vpn;
      logic [PAGE_BITS-1:0] page_offset;
      assign lookup_vpn  = vaddr[31 : PAGE_BITS];
      assign page_offset = vaddr[PAGE_BITS-1 : 0];

      // Combinational fully-associative tag match
      logic             raw_hit;
      logic [IDX_W-1:0] hit_idx;
      logic [VPN_W-1:0] hit_ppn;
      logic             hit_perm_r, hit_perm_w;

      // Also check whether refill_vpn is already resident (update-in-place)
      logic             refill_match;
      logic [IDX_W-1:0] refill_match_idx;

      // Victim selection: first invalid entry, else LRU entry
      logic             found_invalid;
      logic [IDX_W-1:0] victim_idx;

      always_comb begin
        raw_hit          = 1'b0;
        hit_idx          = '0;
        hit_ppn          = '0;
        hit_perm_r       = 1'b0;
        hit_perm_w       = 1'b0;

        refill_match     = 1'b0;
        refill_match_idx = '0;

        found_invalid    = 1'b0;
        victim_idx       = '0;

        for (int i = 0; i < ENTRIES; i++) begin
          if (!raw_hit && valid_arr[i] && (vpn_arr[i] == lookup_vpn)) begin
            raw_hit    = 1'b1;
            hit_idx    = IDX_W'(i);
            hit_ppn    = ppn_arr[i];
            hit_perm_r = perm_r_arr[i];
            hit_perm_w = perm_w_arr[i];
          end

          if (!refill_match && valid_arr[i] && (vpn_arr[i] == refill_vpn)) begin
            refill_match     = 1'b1;
            refill_match_idx = IDX_W'(i);
          end

          if (!found_invalid) begin
            if (!valid_arr[i]) begin
              found_invalid = 1'b1;
              victim_idx    = IDX_W'(i);
            end else if (lru_age[i] == AGE_W'(ENTRIES - 1)) begin
              victim_idx = IDX_W'(i);
            end
          end
        end
      end

      // Output mux: bypass when ENABLE_TLB == 0
      always_comb begin
        if (ENABLE_TLB == 0) begin
          tlb_hit   = lookup_valid;
          tlb_fault = 1'b0;
          paddr     = vaddr;
        end else if (lookup_valid && raw_hit) begin
          tlb_hit   = 1'b1;
          tlb_fault = lookup_we ? !hit_perm_w : !hit_perm_r;
          paddr     = {hit_ppn, page_offset};
        end else begin
          tlb_hit   = 1'b0;
          tlb_fault = 1'b0;
          paddr     = vaddr;
        end
      end

      // Sequential updates: refill and LRU age promotion
      logic [IDX_W-1:0] write_idx;
      logic [AGE_W-1:0] update_old_age;
      assign write_idx      = refill_match ? refill_match_idx : victim_idx;
      assign update_old_age = refill_en ? lru_age[write_idx] : lru_age[hit_idx];

      always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
          for (int i = 0; i < ENTRIES; i++) begin
            valid_arr[i]  <= 1'b0;
            vpn_arr[i]    <= '0;
            ppn_arr[i]    <= '0;
            perm_r_arr[i] <= 1'b0;
            perm_w_arr[i] <= 1'b0;
            lru_age[i]    <= AGE_W'(i);
          end
        end else if (ENABLE_TLB != 0) begin
          if (refill_en) begin
            valid_arr[write_idx]  <= 1'b1;
            vpn_arr[write_idx]    <= refill_vpn;
            ppn_arr[write_idx]    <= refill_ppn;
            perm_r_arr[write_idx] <= refill_perm_r;
            perm_w_arr[write_idx] <= refill_perm_w;

            for (int i = 0; i < ENTRIES; i++) begin
              if (IDX_W'(i) == write_idx)
                lru_age[i] <= '0;
              else if (lru_age[i] < update_old_age)
                lru_age[i] <= lru_age[i] + AGE_W'(1);
            end
          end else if (lookup_valid && raw_hit) begin
            for (int i = 0; i < ENTRIES; i++) begin
              if (IDX_W'(i) == hit_idx)
                lru_age[i] <= '0;
              else if (lru_age[i] < update_old_age)
                lru_age[i] <= lru_age[i] + AGE_W'(1);
            end
          end
        end
      end
    end
  endgenerate

endmodule : tlb
