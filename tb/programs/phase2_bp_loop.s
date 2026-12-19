# ============================================================
# phase2_bp_loop.s — Long loop (50 iterations) for CPI comparison
# Computes sum(1..50) = 1275 in x3.
# ============================================================
    addi x1, x0, 1        # i = 1
    addi x2, x0, 51       # limit = 51
    addi x3, x0, 0        # sum = 0
loop:
    add  x3, x3, x1       # sum += i
    addi x1, x1, 1        # i++
    bne  x1, x2, loop     # 49 taken, 1 not-taken
    ebreak
