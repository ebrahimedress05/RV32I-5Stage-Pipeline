# Phase 3 Temporal Locality: Repeated reuse of the same cache block (0x40 / 0x44)
# Expected: 1 cold miss + 19 hits = 95.0% Hit Rate
    addi x1, x0, 10
    addi x2, x0, 20
    addi x5, x0, 0
    sw   x1, 64(x0)
    sw   x2, 68(x0)
    lw   x3, 64(x0)
    add  x5, x5, x3
    lw   x4, 68(x0)
    add  x5, x5, x4
    lw   x3, 64(x0)
    add  x5, x5, x3
    lw   x4, 68(x0)
    add  x5, x5, x4
    lw   x3, 64(x0)
    add  x5, x5, x3
    lw   x4, 68(x0)
    add  x5, x5, x4
    lw   x3, 64(x0)
    add  x5, x5, x3
    lw   x4, 68(x0)
    add  x5, x5, x4
    lw   x3, 64(x0)
    add  x5, x5, x3
    lw   x4, 68(x0)
    add  x5, x5, x4
    lw   x3, 64(x0)
    add  x5, x5, x3
    lw   x4, 68(x0)
    add  x5, x5, x4
    lw   x3, 64(x0)
    add  x5, x5, x3
    lw   x4, 68(x0)
    add  x5, x5, x4
    lw   x3, 64(x0)
    add  x5, x5, x3
    lw   x4, 68(x0)
    add  x5, x5, x4
    lw   x3, 64(x0)
    add  x5, x5, x3
    lw   x4, 68(x0)
    add  x5, x5, x4
    ebreak
