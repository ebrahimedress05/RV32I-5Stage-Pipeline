# ============================================================
# phase2_bp_nested.s — Nested loops (6 outer x 8 inner)
# Highlights 2-bit saturating counter retaining Taken state
# across outer iterations (11 -> 10 on inner exit).
# ============================================================
    addi x1, x0, 0        # outer = 0
    addi x2, x0, 6        # outer_limit = 6
    addi x5, x0, 8        # inner_limit = 8
    addi x6, x0, 0        # acc = 0
outer_loop:
    addi x3, x0, 0        # inner = 0
inner_loop:
    addi x6, x6, 1        # acc++
    addi x3, x3, 1        # inner++
    blt  x3, x5, inner_loop
    addi x1, x1, 1        # outer++
    blt  x1, x2, outer_loop
    ebreak
