# ============================================================
# phase3_tlb_hit_miss.s — Single-page TLB cold miss then hits
# Run: make test PROGRAM=tb/programs/phase3_tlb_hit_miss.s
#
# Accesses page 0 (0x0040..0x004C) repeatedly: 1 cold TLB miss
# (+PTW_LAT stall cycles), then 7 TLB hits.
# ============================================================
    addi x1, x0, 64         # base = 0x0040 (page 0)
    addi x2, x0, 11
    addi x3, x0, 22
    addi x4, x0, 33
    sw   x2, 0(x1)          # cold TLB miss + refill
    sw   x3, 4(x1)          # TLB hit
    sw   x4, 8(x1)          # TLB hit
    lw   x5, 0(x1)          # TLB hit
    lw   x6, 4(x1)          # TLB hit
    lw   x7, 8(x1)          # TLB hit
    lw   x8, 0(x1)          # TLB hit
    lw   x9, 4(x1)          # TLB hit
    ebreak
