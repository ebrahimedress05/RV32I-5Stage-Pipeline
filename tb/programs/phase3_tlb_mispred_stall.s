# ============================================================
# phase3_tlb_mispred_stall.s — Branch redirect during TLB PTW stall
# Run: make test PROGRAM=tb/programs/phase3_tlb_mispred_stall.s
#
# Exercises:
#   1. Cold TLB miss on a load (0x0040, page 0) immediately followed
#      by a taken branch (mispredicted not-taken in EX), so
#      redirect_ex=1 is held throughout ptw_active_q=1 and mem_stall=1.
#   2. Cold TLB miss on a store (0x1000, page 1) immediately followed
#      by a second taken branch, contrasting load vs store TLB misses.
#   3. Wrong-path poison instructions in both branch shadows must be
#      flushed once the stall releases.
# ============================================================
    addi x1, x0, 64         # page 0 (0x0040)
    li   x2, 0x1000         # page 1 (0x1000)
    addi x3, x0, 42
    addi x4, x0, 1

    # Round 1: load TLB miss + taken branch (redirect held across PTW)
    lw   x5, 0(x1)          # cold TLB miss (load, page 0)
    beq  x4, x4, r1_ok      # mispredicted taken branch held in EX during PTW
    addi x10, x0, 99        # SHADOW slot 1 (must be flushed)
    addi x11, x0, 99        # SHADOW slot 2 (must be flushed)
r1_ok:
    addi x12, x5, 1         # x12 = 1

    # Round 2: store TLB miss + taken branch (redirect held across PTW)
    sw   x3, 0(x2)          # cold TLB miss (store, page 1)
    bne  x3, x0, r2_ok      # mispredicted taken branch held in EX during PTW
    addi x13, x0, 99        # SHADOW slot 1 (must be flushed)
    addi x14, x0, 99        # SHADOW slot 2 (must be flushed)
r2_ok:
    lw   x15, 0(x2)         # TLB hit (load, page 1) -> x15 = 42
    ebreak
