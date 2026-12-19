// ============================================================
// cache.sv — Configurable Direct-Mapped / 2-Way Write-Back Cache
// ============================================================
module cache #(
    parameter int NUM_SETS   = 16,
    parameter int BLOCK_SIZE = 16, // bytes per cache line
    parameter int ASSOC      = 1   // 1 = direct-mapped, 2 = 2-way
) (
    input  logic        clk,
    input  logic        rst_n,

    // CPU-side request interface
    input  logic        req_valid,
    input  logic        req_we,
    input  logic [31:0] req_addr,
    input  logic [31:0] req_wdata,
    input  logic [1:0]  req_size,
    output logic [31:0] resp_rdata,
    output logic        resp_ready,

    // Backing-memory interface
    output logic        mem_req_valid,
    output logic        mem_req_we,
    output logic [31:0] mem_req_addr,
    output logic [31:0] mem_req_wdata,
    input  logic [31:0] mem_resp_rdata,
    input  logic        mem_resp_ready
);

    localparam int OFFSET_BITS     = $clog2(BLOCK_SIZE);
    localparam int INDEX_BITS      = (NUM_SETS > 1) ? $clog2(NUM_SETS) : 1;
    localparam int TAG_BITS        = 32 - INDEX_BITS - OFFSET_BITS;
    localparam int WORDS_PER_BLOCK = BLOCK_SIZE / 4;
    localparam int WORD_CNT_BITS   = (WORDS_PER_BLOCK > 1) ? $clog2(WORDS_PER_BLOCK) : 1;
    localparam int WAY_BITS        = (ASSOC > 1) ? $clog2(ASSOC) : 1;

    generate
        if ((ASSOC != 1) && (ASSOC != 2)) begin : gen_bad_assoc
            $fatal(1, "cache: ASSOC (%0d) must be 1 or 2", ASSOC);
        end else if ((NUM_SETS < 1) || ((NUM_SETS & (NUM_SETS - 1)) != 0)) begin : gen_bad_sets
            $fatal(1, "cache: NUM_SETS (%0d) must be a power of 2 and >= 1", NUM_SETS);
        end else if ((BLOCK_SIZE < 4) || ((BLOCK_SIZE & (BLOCK_SIZE - 1)) != 0)) begin : gen_bad_block
            $fatal(1, "cache: BLOCK_SIZE (%0d) must be a power of 2 and >= 4", BLOCK_SIZE);
        end else begin : gen_cache
        end
    endgenerate

    // Address breakdown
    logic [TAG_BITS-1:0]    req_tag;
    logic [INDEX_BITS-1:0]  req_index;
    logic [OFFSET_BITS-1:0] req_offset;

    assign req_tag    = req_addr[31 : INDEX_BITS + OFFSET_BITS];
    assign req_index  = req_addr[INDEX_BITS + OFFSET_BITS - 1 : OFFSET_BITS];
    assign req_offset = req_addr[OFFSET_BITS - 1 : 0];

    // Cache storage arrays
    logic                valid_arr [0:NUM_SETS-1][0:ASSOC-1];
    logic                dirty_arr [0:NUM_SETS-1][0:ASSOC-1];
    logic [TAG_BITS-1:0] tag_arr   [0:NUM_SETS-1][0:ASSOC-1];
    logic [7:0]          data_arr  [0:NUM_SETS-1][0:ASSOC-1][0:BLOCK_SIZE-1];
    logic                lru_arr   [0:NUM_SETS-1]; // Used when ASSOC == 2

    // Performance counters (for Phase 3 report & waveforms)
    logic [31:0] hit_count;
    logic [31:0] miss_count;
    logic [31:0] stall_cycles;

    // FSM states
    typedef enum logic [1:0] {
        S_IDLE      = 2'b00,
        S_WRITEBACK = 2'b01,
        S_REFILL    = 2'b10
    } state_t;

    state_t state;

    // Latched miss state
    logic [TAG_BITS-1:0]      latched_tag;
    logic [TAG_BITS-1:0]      latched_evict_tag;
    logic [INDEX_BITS-1:0]    latched_index;
    logic [WAY_BITS-1:0]      latched_way;
    logic [WORD_CNT_BITS-1:0] word_cnt;
    logic                     refill_just_done;

    // Combinational Hit & Victim Detection (safe for both ASSOC=1 and ASSOC=2)
    logic                hit;
    logic [WAY_BITS-1:0] hit_way;
    logic [WAY_BITS-1:0] victim_way;

    generate
        if (ASSOC == 1) begin : gen_dm
            assign hit        = valid_arr[req_index][0] && (tag_arr[req_index][0] == req_tag);
            assign hit_way    = 1'b0;
            assign victim_way = 1'b0;
        end else begin : gen_2way
            logic way0_hit, way1_hit;
            assign way0_hit = valid_arr[req_index][0] && (tag_arr[req_index][0] == req_tag);
            assign way1_hit = valid_arr[req_index][1] && (tag_arr[req_index][1] == req_tag);
            assign hit      = way0_hit || way1_hit;
            assign hit_way  = way1_hit ? 1'b1 : 1'b0;

            always_comb begin
                if (!valid_arr[req_index][0])
                    victim_way = 1'b0;
                else if (!valid_arr[req_index][1])
                    victim_way = 1'b1;
                else
                    victim_way = lru_arr[req_index];
            end
        end
    endgenerate

    // Byte offsets for word/half/byte assembly
    logic [OFFSET_BITS-1:0] b0, b1, b2, b3;
    assign b0 = req_offset;
    assign b1 = req_offset + OFFSET_BITS'(1);
    assign b2 = req_offset + OFFSET_BITS'(2);
    assign b3 = req_offset + OFFSET_BITS'(3);

    logic [OFFSET_BITS-1:0] beat_b0, beat_b1, beat_b2, beat_b3;
    assign beat_b0 = {word_cnt, 2'b00};
    assign beat_b1 = {word_cnt, 2'b00} + OFFSET_BITS'(1);
    assign beat_b2 = {word_cnt, 2'b00} + OFFSET_BITS'(2);
    assign beat_b3 = {word_cnt, 2'b00} + OFFSET_BITS'(3);

    // Output & Backing-Memory Handshake Logic
    always_comb begin
        resp_rdata    = 32'd0;
        resp_ready    = 1'b0;
        mem_req_valid = 1'b0;
        mem_req_we    = 1'b0;
        mem_req_addr  = 32'd0;
        mem_req_wdata = 32'd0;

        unique case (state)
            S_IDLE: begin
                if (!req_valid) begin
                    resp_ready = 1'b1;
                end else if (hit) begin
                    resp_ready = 1'b1;
                    resp_rdata = {
                        data_arr[req_index][hit_way][b3],
                        data_arr[req_index][hit_way][b2],
                        data_arr[req_index][hit_way][b1],
                        data_arr[req_index][hit_way][b0]
                    };
                end else begin
                    // Cache miss: stall CPU pipeline
                    resp_ready = 1'b0;
                end
            end

            S_WRITEBACK: begin
                resp_ready    = 1'b0;
                mem_req_valid = 1'b1;
                mem_req_we    = 1'b1;
                mem_req_addr  = {latched_evict_tag, latched_index, word_cnt, 2'b00};
                mem_req_wdata = {
                    data_arr[latched_index][latched_way][beat_b3],
                    data_arr[latched_index][latched_way][beat_b2],
                    data_arr[latched_index][latched_way][beat_b1],
                    data_arr[latched_index][latched_way][beat_b0]
                };
            end

            S_REFILL: begin
                resp_ready    = 1'b0;
                mem_req_valid = 1'b1;
                mem_req_we    = 1'b0;
                mem_req_addr  = {latched_tag, latched_index, word_cnt, 2'b00};
                mem_req_wdata = 32'd0;
            end

            default: begin
                resp_ready = 1'b1;
            end
        endcase
    end

    // Sequential State Machine & Array Updates
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state             <= S_IDLE;
            latched_tag       <= '0;
            latched_evict_tag <= '0;
            latched_index     <= '0;
            latched_way       <= '0;
            word_cnt          <= '0;
            refill_just_done  <= 1'b0;
            hit_count         <= 32'd0;
            miss_count        <= 32'd0;
            stall_cycles      <= 32'd0;

            for (int s = 0; s < NUM_SETS; s++) begin
                lru_arr[s] <= 1'b0;
                for (int w = 0; w < ASSOC; w++) begin
                    valid_arr[s][w] <= 1'b0;
                    dirty_arr[s][w] <= 1'b0;
                    tag_arr[s][w]   <= '0;
                    for (int b = 0; b < BLOCK_SIZE; b++) begin
                        data_arr[s][w][b] <= 8'd0;
                    end
                end
            end
        end else begin
            // Track total stall cycles while CPU is waiting
            if (req_valid && !resp_ready) begin
                stall_cycles <= stall_cycles + 32'd1;
            end

            unique case (state)
                S_IDLE: begin
                    refill_just_done <= 1'b0;
                    if (req_valid) begin
                        if (hit) begin
                            if (!refill_just_done) begin
                                hit_count <= hit_count + 32'd1;
                            end

                            if (ASSOC == 2) begin
                                lru_arr[req_index] <= ~hit_way;
                            end

                            if (req_we) begin
                                dirty_arr[req_index][hit_way] <= 1'b1;
                                unique case (req_size)
                                    2'b00: begin // SB
                                        data_arr[req_index][hit_way][b0] <= req_wdata[7:0];
                                    end
                                    2'b01: begin // SH
                                        data_arr[req_index][hit_way][b0] <= req_wdata[7:0];
                                        data_arr[req_index][hit_way][b1] <= req_wdata[15:8];
                                    end
                                    default: begin // SW (2'b10)
                                        data_arr[req_index][hit_way][b0] <= req_wdata[7:0];
                                        data_arr[req_index][hit_way][b1] <= req_wdata[15:8];
                                        data_arr[req_index][hit_way][b2] <= req_wdata[23:16];
                                        data_arr[req_index][hit_way][b3] <= req_wdata[31:24];
                                    end
                                endcase
                            end
                        end else begin
                            // Miss detected
                            miss_count        <= miss_count + 32'd1;
                            latched_tag       <= req_tag;
                            latched_index     <= req_index;
                            latched_way       <= victim_way;
                            latched_evict_tag <= tag_arr[req_index][victim_way];
                            word_cnt          <= '0;

                            if (valid_arr[req_index][victim_way] && dirty_arr[req_index][victim_way]) begin
                                state <= S_WRITEBACK;
                            end else begin
                                state <= S_REFILL;
                            end
                        end
                    end
                end

                S_WRITEBACK: begin
                    if (mem_resp_ready) begin
                        if (word_cnt == WORD_CNT_BITS'(WORDS_PER_BLOCK - 1)) begin
                            dirty_arr[latched_index][latched_way] <= 1'b0;
                            word_cnt <= '0;
                            state    <= S_REFILL;
                        end else begin
                            word_cnt <= word_cnt + WORD_CNT_BITS'(1);
                        end
                    end
                end

                S_REFILL: begin
                    if (mem_resp_ready) begin
                        data_arr[latched_index][latched_way][beat_b0] <= mem_resp_rdata[7:0];
                        data_arr[latched_index][latched_way][beat_b1] <= mem_resp_rdata[15:8];
                        data_arr[latched_index][latched_way][beat_b2] <= mem_resp_rdata[23:16];
                        data_arr[latched_index][latched_way][beat_b3] <= mem_resp_rdata[31:24];

                        if (word_cnt == WORD_CNT_BITS'(WORDS_PER_BLOCK - 1)) begin
                            valid_arr[latched_index][latched_way] <= 1'b1;
                            dirty_arr[latched_index][latched_way] <= 1'b0;
                            tag_arr[latched_index][latched_way]   <= latched_tag;
                            if (ASSOC == 2) lru_arr[latched_index] <= ~latched_way;
                            word_cnt         <= '0;
                            refill_just_done <= 1'b1;
                            state            <= S_IDLE;
                        end else begin
                            word_cnt <= word_cnt + WORD_CNT_BITS'(1);
                        end
                    end
                end

                default: state <= S_IDLE;
            endcase
        end
    end

endmodule : cache
