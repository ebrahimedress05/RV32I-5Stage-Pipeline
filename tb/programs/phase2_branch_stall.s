# ============================================================
# phase2_branch_stall.s - load-use stall and cache-miss stall
#                         interacting with branch redirects
# Run: make test PROGRAM=tb/programs/phase2_branch_stall.s
#
# mem[64] = 7, mem[68] = 9 (same 16B cache block, set 4).
# Blocks at 128 (set 8) and 192 (set 12) are cold -> cache misses.
# Every forward TAKEN branch has two poison instructions in its
# shadow: slot 1 (ID) writes the result register, slot 2 (IF)
# writes x28. x28 must stay 0.
# Expected at the end: x10 x12 x14 x17 x20 = 1, x11 = 1, x13 = 0, x28 = 0
# ============================================================
    addi x2, x0, 64           # base address
    addi x5, x0, 7
    addi x6, x0, 9
    sw   x5, 0(x2)            # mem[64] = 7  (cold write miss)
    sw   x6, 4(x2)            # mem[68] = 9  (hit)
    nop
    nop
    nop

    # ---- S1: lw immediately followed by a dependent branch (rs1), TAKEN ----
    lw   x1, 0(x2)            # x1 = 7
    beq  x1, x5, s1_t         # load-use stall, then forward: 7 == 7 -> TAKEN
    addi x10, x0, 99          # SHADOW slot 1
    addi x28, x0, 99          # SHADOW slot 2
s1_t:
    addi x10, x10, 1          # x10 = 1

    # ---- S2: dependent branch on rs2, NOT taken ----
    lw   x3, 0(x2)            # x3 = 7
    bne  x5, x3, s2_t         # 7 vs 7 -> NOT taken
    addi x11, x0, 1           # x11 = 1
s2_t:

    # ---- S3: loaded value is nonzero, compared against x0, TAKEN ----
    lw   x4, 4(x2)            # x4 = 9
    bne  x4, x0, s3_t         # 9 != 0 -> TAKEN (stale 0 would not take it)
    addi x12, x0, 99
    addi x28, x0, 99
s3_t:
    addi x12, x12, 1          # x12 = 1

    # ---- S4: load-use hazard right after a redirect ----
    beq  x0, x0, s4_t         # TAKEN
    addi x13, x0, 99          # wrong path (x13 must stay 0)
    addi x28, x0, 99          # wrong path
s4_t:
    lw   x7, 0(x2)            # first real instruction after the flush
    beq  x7, x5, s4_u         # load-use right after redirect: 7 == 7 -> TAKEN
    addi x14, x0, 99
    addi x28, x0, 99
s4_u:
    addi x14, x14, 1          # x14 = 1

    # ---- S5: independent taken branch behind a load that MISSES ----
    # The redirect must be held until the miss stall ends.
    addi x15, x0, 128         # cold cache block
    lw   x16, 0(x15)          # miss: pipeline stalls ~20 cycles, x16 = 0
    beq  x5, x5, s5_t         # TAKEN, independent of the load
    addi x17, x0, 99
    addi x28, x0, 99
s5_t:
    addi x17, x17, 1          # x17 = 1

    # ---- S6: dependent branch behind a load that MISSES ----
    addi x18, x0, 192         # another cold block
    addi x19, x0, 55          # stale value that must NOT be used
    lw   x19, 0(x18)          # miss, x19 = 0
    beq  x19, x0, s6_t        # 0 == 0 -> TAKEN (stale 55 would not take it)
    addi x20, x0, 99
    addi x28, x0, 99
s6_t:
    addi x20, x20, 1          # x20 = 1

    ebreak