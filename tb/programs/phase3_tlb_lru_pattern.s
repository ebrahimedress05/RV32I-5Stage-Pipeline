# ============================================================
# phase3_tlb_lru_pattern.s — True LRU vs FIFO eviction pattern
# Run: make test PROGRAM=tb/programs/phase3_tlb_lru_pattern.s TLB_ENTRIES=4 TLB_PAGE_BITS=8
#
# Distinguishes true LRU from FIFO under a 4-entry / 256B-page TLB:
#   1. Fill pages 1, 2, 3, 4 (4 cold misses; LRU order: [4,3,2,1])
#   2. Re-access page 1 (TLB HIT; promotes page 1 to MRU -> [1,4,3,2])
#   3. Access page 5 (miss; evicts LRU = page 2, NOT page 1 -> [5,1,4,3])
#   4. Re-access page 1 (TLB HIT — proves page 1 survived eviction)
#   5. Re-access page 2 (TLB MISS — proves page 2 was evicted)
# Expected: Hits=2, Misses=6, HitRate=25.0%, StallCycles=30.
# ============================================================
    addi x1, x0, 256        # page 1 (0x0100)
    addi x2, x0, 512        # page 2 (0x0200)
    addi x3, x0, 768        # page 3 (0x0300)
    addi x4, x0, 1024       # page 4 (0x0400)
    addi x5, x0, 1280       # page 5 (0x0500)
    addi x10, x0, 11
    addi x11, x0, 22
    addi x12, x0, 33
    addi x13, x0, 44
    addi x14, x0, 55

    sw   x10, 0(x1)         # miss #1 (fill page 1)
    sw   x11, 0(x2)         # miss #2 (fill page 2)
    sw   x12, 0(x3)         # miss #3 (fill page 3)
    sw   x13, 0(x4)         # miss #4 (fill page 4)
    lw   x20, 0(x1)         # HIT  #1 (touch page 1 -> MRU; page 2 is now LRU)
    sw   x14, 0(x5)         # miss #5 (evicts page 2, NOT page 1)
    lw   x21, 0(x1)         # HIT  #2 (page 1 is still resident!)
    lw   x22, 0(x2)         # miss #6 (page 2 was evicted -> re-miss)
    ebreak
