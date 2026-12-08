`timescale 1ns/1ps

module tb_cache #(
    parameter int NUM_SETS   = 16,
    parameter int BLOCK_SIZE = 16,
    parameter int ASSOC      = 2,
    parameter int MEM_LAT    = 4
);

    logic        clk;
    logic        rst_n;

    logic        req_valid;
    logic        req_we;
    logic [31:0] req_addr;
    logic [31:0] req_wdata;
    logic [1:0]  req_size;
    logic [31:0] resp_rdata;
    logic        resp_ready;

    logic        mem_req_valid;
    logic        mem_req_we;
    logic [31:0] mem_req_addr;
    logic [31:0] mem_req_wdata;
    logic [31:0] mem_resp_rdata;
    logic        mem_resp_ready;

    cache #(
        .NUM_SETS  (NUM_SETS),
        .BLOCK_SIZE(BLOCK_SIZE),
        .ASSOC     (ASSOC)
    ) dut (.*);

    // 100 MHz clock
    initial clk = 1'b0;
    always #5 clk <= ~clk;

    // 4 KB word-indexed backing memory with fixed latency
    logic [31:0] backing_mem [0:1023];
    int lat_cnt;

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
                    if (mem_req_we) begin
                        backing_mem[mem_req_addr[11:2]] <= mem_req_wdata;
                    end else begin
                        mem_resp_rdata <= backing_mem[mem_req_addr[11:2]];
                    end
                end else begin
                    lat_cnt <= lat_cnt + 1;
                end
            end else begin
                lat_cnt <= 0;
            end
        end
    end

    // Synchronous CPU-side read/write tasks (drive after #1, handshake on posedge)
    task automatic cpu_read(input logic [31:0] addr, output logic [31:0] data, output int cycles);
        begin
            cycles    = 0;
            req_valid = 1'b1;
            req_we    = 1'b0;
            req_addr  = addr;
            req_wdata = 32'd0;
            req_size  = 2'b10;
            #1;
            while (!resp_ready) begin
                @(posedge clk);
                cycles++;
                #1;
            end
            data = resp_rdata;
            @(posedge clk);
            cycles++;
            #1;
            req_valid = 1'b0;
        end
    endtask

    task automatic cpu_write(input logic [31:0] addr, input logic [31:0] data, input logic [1:0] size, output int cycles);
        begin
            cycles    = 0;
            req_valid = 1'b1;
            req_we    = 1'b1;
            req_addr  = addr;
            req_wdata = data;
            req_size  = size;
            #1;
            while (!resp_ready) begin
                @(posedge clk);
                cycles++;
                #1;
            end
            @(posedge clk);
            cycles++;
            #1;
            req_valid = 1'b0;
            req_we    = 1'b0;
        end
    endtask

    logic [31:0] rdata;
    int cyc;

    initial begin
        $dumpfile("cache_dump.vcd");
        $dumpvars(0, tb_cache);

        for (int i = 0; i < 1024; i++) begin
            backing_mem[i] = 32'hA000_0000 + (i << 2);
        end

        rst_n     = 1'b0;
        req_valid = 1'b0;
        req_we    = 1'b0;
        req_addr  = 32'd0;
        req_wdata = 32'd0;
        req_size  = 2'b10;

        repeat (3) @(posedge clk);
        rst_n = 1'b1;
        @(posedge clk);
        #1;

        $display("=== Running Cache Testbench (SETS=%0d, BLOCK=%0dB, ASSOC=%0d) ===",
                 NUM_SETS, BLOCK_SIZE, ASSOC);

        // 1. Cold Read Miss at 0x0000_0100 (Set 0, Tag 1)
        cpu_read(32'h0000_0100, rdata, cyc);
        assert (rdata == 32'hA000_0100 && cyc > 1) else $fatal(1, "Test 1 failed: rdata=%h cyc=%0d", rdata, cyc);
        $display("[PASS] Test 1 Cold Miss: rdata=%h in %0d cycles", rdata, cyc);

        // 2. Spatial Locality Read Hits in same 16B block (0x104, 0x10C)
        cpu_read(32'h0000_0104, rdata, cyc);
        assert (rdata == 32'hA000_0104 && cyc == 1) else $fatal(1, "Test 2a failed");
        cpu_read(32'h0000_010C, rdata, cyc);
        assert (rdata == 32'hA000_010C && cyc == 1) else $fatal(1, "Test 2b failed");
        $display("[PASS] Test 2 Spatial Hits: 1-cycle hits confirmed");

        // 3. Write Hit (SW + SB) & Write-Back Dirty Hold
        cpu_write(32'h0000_0100, 32'hDEAD_BEEF, 2'b10, cyc);
        assert (cyc == 1) else $fatal(1, "Test 3a SW hit took >1 cycle");
        cpu_write(32'h0000_0100, 32'h0000_0055, 2'b00, cyc); // SB -> 0xDEAD_BE55
        cpu_read(32'h0000_0100, rdata, cyc);
        assert (rdata == 32'hDEAD_BE55 && cyc == 1) else $fatal(1, "Test 3b SB mismatch: got %h", rdata);
        assert (backing_mem[32'h100 >> 2] == 32'hA000_0100) else $fatal(1, "Test 3c backing mem updated early!");
        $display("[PASS] Test 3 Write Hit & Dirty Hold: rdata=%h, backing_mem untouched", rdata);

        // 4. Conflict Eviction & Dirty Write-Back (0x100, 0x200, 0x300 all map to Set 0)
        cpu_read(32'h0000_0200, rdata, cyc);
        assert (rdata == 32'hA000_0200 && cyc > 1) else $fatal(1, "Test 4a failed");

        if (ASSOC == 1) begin
            // Direct-mapped: 0x200 immediately evicted dirty 0x100
            assert (backing_mem[32'h100 >> 2] == 32'hDEAD_BE55)
                else $fatal(1, "Test 4 (DM) writeback failed: mem=%h", backing_mem[32'h100 >> 2]);
            $display("[PASS] Test 4 DM Eviction & Write-Back: backing_mem[0x100]=%h in %0d cycles",
                     backing_mem[32'h100 >> 2], cyc);
        end else begin
            // 2-Way: 0x200 filled Way 1 (no eviction yet); 0x300 must evict LRU Way 0 (0x100)
            assert (backing_mem[32'h100 >> 2] == 32'hA000_0100)
                else $fatal(1, "Test 4a (2-Way) evicted early!");
            cpu_read(32'h0000_0300, rdata, cyc);
            assert (rdata == 32'hA000_0300 && cyc > 25) else $fatal(1, "Test 4b failed: cyc=%0d", cyc);
            assert (backing_mem[32'h100 >> 2] == 32'hDEAD_BE55)
                else $fatal(1, "Test 4c (2-Way) writeback failed: mem=%h", backing_mem[32'h100 >> 2]);
            $display("[PASS] Test 4 2-Way LRU Eviction & Write-Back: backing_mem[0x100]=%h in %0d cycles",
                     backing_mem[32'h100 >> 2], cyc);
        end

        // 5. Write Miss (Write-Allocate) at 0x0000_0440
        cpu_write(32'h0000_0440, 32'h1234_5678, 2'b10, cyc);
        assert (cyc > 1) else $fatal(1, "Test 5a expected miss stall");
        cpu_read(32'h0000_0440, rdata, cyc);
        assert (rdata == 32'h1234_5678 && cyc == 1) else $fatal(1, "Test 5b failed: rdata=%h cyc=%0d", rdata, cyc);
        $display("[PASS] Test 5 Write-Allocate Miss -> Hit: rdata=%h", rdata);

        $display("--------------------------------------------------");
        $display("ALL CACHE TESTS PASSED! Hits=%0d, Misses=%0d, HitRate=%0.1f%%, StallCycles=%0d",
                 dut.hit_count, dut.miss_count,
                 (100.0 * real'(dut.hit_count)) / real'(dut.hit_count + dut.miss_count),
                 dut.stall_cycles);
        $finish;
    end

endmodule : tb_cache
