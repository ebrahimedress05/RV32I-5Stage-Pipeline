# ============================================================
# phase2_exc_cache_miss.s - a trap must wait for an older cache miss
# Run: make test PROGRAM=tb/programs/phase2_exc_cache_miss.s
#
# A (0x80 = 128) and B (0x180 = 384) map to the same cache set, so
# touching B evicts A. A later load of A therefore MISSES and refills
# the value written earlier. A trapping instruction sits right behind
# that load, so it is already in EX while the miss stall is running.
#   Round 1: lw (miss) + ecall
#   Round 2: lw (miss) + misaligned sw
# The older load must retire (x3 = 55, x7 = 55) BEFORE the handler runs,
# the faulting instruction must not retire, and nothing may be lost.
# Resume trick: "jal x31, p" puts the load's address in x31; the handler
# returns to x31 + 8 = the instruction after the trapping one.
# ============================================================
    addi x1, x0, 128          # A
    addi x6, x0, 384          # B (same set as A, different tag)
    addi x2, x0, 55
    addi x4, x0, 66
    addi x5, x0, 77
    sw   x2, 0(x1)            # miss: A = 55
    sw   x4, 0(x6)            # conflict miss: evicts A (written back), B = 66

    # ---- Round 1: load miss, ecall right behind it ----
    jal  x31, p1
p1: lw   x3, 0(x1)            # OLDER: MISS, refills A -> x3 = 55, must retire
    ecall                     # TRAP while the miss stall is running
    addi x21, x0, 1           # resume point: x21 = 1

    sw   x4, 0(x6)            # conflict miss again: evicts A (clean), B = 66

    # ---- Round 2: load miss, misaligned store right behind it ----
    jal  x31, p2
p2: lw   x7, 0(x1)            # OLDER: MISS -> x7 = 55, must retire
    sw   x5, 2(x1)            # TRAP (misaligned store) during the miss stall
    addi x22, x0, 1           # resume point: x22 = 1

    lw   x10, 0(x1)           # A must still be 55 (the faulting sw never wrote it)
    ebreak

    .org 0x100
handler:
    addi x30, x30, 1          # count the trap
    jalr x0, x31, 8           # resume after the trapping instruction