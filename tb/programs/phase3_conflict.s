# Phase 3 Conflict Thrashing: Alternates between 0x100 (256) and 0x200 (512)
# Both map to Set 0 in 256B Direct-Mapped (16x1) and 256B 2-Way (8x2)
# Expected: DM = 0.0% Hit Rate (20 misses + dirty writebacks), 2-Way = 90.0% Hit Rate (2 misses, 18 hits)
    addi x1, x0, 17
    addi x2, x0, 34
    addi x5, x0, 0
    sw   x1, 256(x0)
    sw   x2, 512(x0)
    lw   x3, 256(x0)
    add  x5, x5, x3
    lw   x4, 512(x0)
    add  x5, x5, x4
    lw   x3, 256(x0)
    add  x5, x5, x3
    lw   x4, 512(x0)
    add  x5, x5, x4
    lw   x3, 256(x0)
    add  x5, x5, x3
    lw   x4, 512(x0)
    add  x5, x5, x4
    lw   x3, 256(x0)
    add  x5, x5, x3
    lw   x4, 512(x0)
    add  x5, x5, x4
    lw   x3, 256(x0)
    add  x5, x5, x3
    lw   x4, 512(x0)
    add  x5, x5, x4
    lw   x3, 256(x0)
    add  x5, x5, x3
    lw   x4, 512(x0)
    add  x5, x5, x4
    lw   x3, 256(x0)
    add  x5, x5, x3
    lw   x4, 512(x0)
    add  x5, x5, x4
    lw   x3, 256(x0)
    add  x5, x5, x3
    lw   x4, 512(x0)
    add  x5, x5, x4
    lw   x3, 256(x0)
    add  x5, x5, x3
    lw   x4, 512(x0)
    add  x5, x5, x4
    ebreak
