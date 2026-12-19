# ============================================================
# phase2_bp_alternating.s — Mixed loop + strictly alternating branch
# Tests both predictable loop branch and alternating (T/NT) branch.
# ============================================================
    addi x1, x0, 0        # i = 0
    addi x2, x0, 20       # limit = 20
    addi x3, x0, 0        # even_sum = 0
    addi x4, x0, 0        # odd_sum  = 0
alt_loop:
    andi x5, x1, 1        # x5 = i & 1 (0, 1, 0, 1, ...)
    bne  x5, x0, is_odd   # alternates NT, T, NT, T, ...
    addi x3, x3, 1
    beq  x0, x0, next_i   # always taken
is_odd:
    addi x4, x4, 1
next_i:
    addi x1, x1, 1
    blt  x1, x2, alt_loop # loop branch (19 T, 1 NT)
    ebreak
