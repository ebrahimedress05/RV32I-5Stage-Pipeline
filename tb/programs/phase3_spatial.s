# Phase 3 Spatial Locality: 16 sequential word stores across 4 cache blocks (64B)
# Expected: 4 cold misses + 12 spatial hits = 75.0% Hit Rate
    addi x1, x0, 1
    sw   x1, 0(x0)
    addi x1, x1, 1
    sw   x1, 4(x0)
    addi x1, x1, 1
    sw   x1, 8(x0)
    addi x1, x1, 1
    sw   x1, 12(x0)
    addi x1, x1, 1
    sw   x1, 16(x0)
    addi x1, x1, 1
    sw   x1, 20(x0)
    addi x1, x1, 1
    sw   x1, 24(x0)
    addi x1, x1, 1
    sw   x1, 28(x0)
    addi x1, x1, 1
    sw   x1, 32(x0)
    addi x1, x1, 1
    sw   x1, 36(x0)
    addi x1, x1, 1
    sw   x1, 40(x0)
    addi x1, x1, 1
    sw   x1, 44(x0)
    addi x1, x1, 1
    sw   x1, 48(x0)
    addi x1, x1, 1
    sw   x1, 52(x0)
    addi x1, x1, 1
    sw   x1, 56(x0)
    addi x1, x1, 1
    sw   x1, 60(x0)
    ebreak
