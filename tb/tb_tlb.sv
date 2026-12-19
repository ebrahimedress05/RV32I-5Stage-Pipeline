`timescale 1ns/1ps

module tb_tlb;
  localparam int ENTRIES   = 4;
  localparam int PAGE_BITS = 12;
  localparam int VPN_W     = 32 - PAGE_BITS;

  logic             clk = 1'b0;
  logic             rst_n = 1'b0;
  logic             lookup_valid = 1'b0;
  logic             lookup_we = 1'b0;
  logic [31:0]      vaddr = 32'd0;
  logic             tlb_hit, tlb_fault;
  logic [31:0]      paddr;
  logic             refill_en = 1'b0;
  logic [VPN_W-1:0] refill_vpn = '0;
  logic [VPN_W-1:0] refill_ppn = '0;
  logic             refill_perm_r = 1'b1;
  logic             refill_perm_w = 1'b1;

  // Identity bypass instance check
  logic        bp_hit, bp_fault;
  logic [31:0] bp_paddr;

  tlb #(
      .ENTRIES   (ENTRIES),
      .PAGE_BITS (PAGE_BITS),
      .ENABLE_TLB(1)
  ) dut (
      .clk          (clk),
      .rst_n        (rst_n),
      .lookup_valid (lookup_valid),
      .lookup_we    (lookup_we),
      .vaddr        (vaddr),
      .tlb_hit      (tlb_hit),
      .tlb_fault    (tlb_fault),
      .paddr        (paddr),
      .refill_en    (refill_en),
      .refill_vpn   (refill_vpn),
      .refill_ppn   (refill_ppn),
      .refill_perm_r(refill_perm_r),
      .refill_perm_w(refill_perm_w)
  );

  tlb #(
      .ENTRIES   (ENTRIES),
      .PAGE_BITS (PAGE_BITS),
      .ENABLE_TLB(0)
  ) dut_bypass (
      .clk          (clk),
      .rst_n        (rst_n),
      .lookup_valid (lookup_valid),
      .lookup_we    (lookup_we),
      .vaddr        (vaddr),
      .tlb_hit      (bp_hit),
      .tlb_fault    (bp_fault),
      .paddr        (bp_paddr),
      .refill_en    (1'b0),
      .refill_vpn   ('0),
      .refill_ppn   ('0),
      .refill_perm_r(1'b1),
      .refill_perm_w(1'b1)
  );

  always #5 clk <= ~clk;

  task automatic do_refill(input [VPN_W-1:0] vpn, input [VPN_W-1:0] ppn, input pr, input pw);
    @(negedge clk);
    lookup_valid  = 1'b0;
    refill_en     = 1'b1;
    refill_vpn    = vpn;
    refill_ppn    = ppn;
    refill_perm_r = pr;
    refill_perm_w = pw;
    @(posedge clk);
    @(negedge clk);
    refill_en     = 1'b0;
  endtask

  task automatic check_lookup(
      input string       name,
      input [31:0]       addr,
      input logic        we,
      input logic        exp_hit,
      input logic        exp_fault,
      input [31:0]       exp_paddr
  );
    @(negedge clk);
    lookup_valid = 1'b1;
    lookup_we    = we;
    vaddr        = addr;
    #1;
    if (tlb_hit !== exp_hit || tlb_fault !== exp_fault || (exp_hit && paddr !== exp_paddr)) begin
      $fatal(1, "[FAIL] %s: vaddr=0x%08h we=%0d got hit=%0d fault=%0d paddr=0x%08h, exp hit=%0d fault=%0d paddr=0x%08h",
             name, addr, we, tlb_hit, tlb_fault, paddr, exp_hit, exp_fault, exp_paddr);
    end
    // Also verify bypass instance always returns identity mapping with no fault
    if (bp_hit !== 1'b1 || bp_fault !== 1'b0 || bp_paddr !== addr) begin
      $fatal(1, "[FAIL] %s bypass: got hit=%0d fault=%0d paddr=0x%08h", name, bp_hit, bp_fault, bp_paddr);
    end
    @(posedge clk);
    @(negedge clk);
    lookup_valid = 1'b0;
    $display("[PASS] %s", name);
  endtask

  initial begin
    $display("=== Running TLB Unit Testbench (ENTRIES=%0d, PAGE=%0dB) ===", ENTRIES, (1 << PAGE_BITS));
    rst_n = 1'b0;
    repeat (2) @(posedge clk);
    rst_n = 1'b1;

    // 1. Cold miss
    check_lookup("Test 1 Cold miss VPN 0x10", 32'h0001_0abc, 1'b0, 1'b0, 1'b0, 32'h0001_0abc);

    // 2. Non-identity refill + offset preservation (VPN 0x10 -> PPN 0xA5, R/W)
    do_refill(20'h00010, 20'h000a5, 1'b1, 1'b1);
    check_lookup("Test 2 Non-identity read hit",  32'h0001_0abc, 1'b0, 1'b1, 1'b0, 32'h000a_5abc);
    check_lookup("Test 2 Non-identity write hit", 32'h0001_0004, 1'b1, 1'b1, 1'b0, 32'h000a_5004);

    // 3. Permission checks: read-only page (VPN 0x11 -> PPN 0xB0, R=1 W=0)
    do_refill(20'h00011, 20'h000b0, 1'b1, 1'b0);
    check_lookup("Test 3 Read-only load OK",     32'h0001_1100, 1'b0, 1'b1, 1'b0, 32'h000b_0100);
    check_lookup("Test 3 Read-only store FAULT", 32'h0001_1100, 1'b1, 1'b1, 1'b1, 32'h000b_0100);

    // 4. Write-only / no-read page (VPN 0x12 -> PPN 0xC0, R=0 W=1)
    do_refill(20'h00012, 20'h000c0, 1'b0, 1'b1);
    check_lookup("Test 4 Write-only load FAULT", 32'h0001_2008, 1'b0, 1'b1, 1'b1, 32'h000c_0008);
    check_lookup("Test 4 Write-only store OK",   32'h0001_2008, 1'b1, 1'b1, 1'b0, 32'h000c_0008);

    // 5. Fill 4th entry (VPN 0x13), touch VPN 0x10 so VPN 0x11 becomes LRU, then refill VPN 0x14
    do_refill(20'h00013, 20'h000d0, 1'b1, 1'b1);
    check_lookup("Test 5 Touch VPN 0x10 (MRU)",  32'h0001_0000, 1'b0, 1'b1, 1'b0, 32'h000a_5000);
    do_refill(20'h00014, 20'h000e0, 1'b1, 1'b1);
    check_lookup("Test 5 VPN 0x11 evicted (LRU)", 32'h0001_1000, 1'b0, 1'b0, 1'b0, 32'h0001_1000);
    check_lookup("Test 5 VPN 0x10 retained",      32'h0001_0000, 1'b0, 1'b1, 1'b0, 32'h000a_5000);
    check_lookup("Test 5 VPN 0x14 present",       32'h0001_4010, 1'b0, 1'b1, 1'b0, 32'h000e_0010);

    // 6. Update-in-place on duplicate VPN refill (upgrade VPN 0x14 to PPN 0xF1, R=1 W=0)
    do_refill(20'h00014, 20'h000f1, 1'b1, 1'b0);
    check_lookup("Test 6 Duplicate VPN updated",  32'h0001_4010, 1'b0, 1'b1, 1'b0, 32'h000f_1010);
    check_lookup("Test 6 Updated perm enforced",  32'h0001_4010, 1'b1, 1'b1, 1'b1, 32'h000f_1010);
    check_lookup("Test 6 VPN 0x12 still present", 32'h0001_2000, 1'b1, 1'b1, 1'b0, 32'h000c_0000);

    // 7. Reset invalidates all entries
    @(negedge clk);
    rst_n = 1'b0;
    repeat (2) @(posedge clk);
    rst_n = 1'b1;
    check_lookup("Test 7 Post-reset miss",        32'h0001_0000, 1'b0, 1'b0, 1'b0, 32'h0001_0000);

    $display("--------------------------------------------------");
    $display("ALL TLB TESTS PASSED!");
    $finish;
  end

endmodule : tb_tlb
