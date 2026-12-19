# ============================================================
# phase3_tlb_evict.s — Multi-page TLB replacement / eviction
# Run (4-entry, 256B pages to force eviction inside 16KB dmem):
#   make test PROGRAM=tb/programs/phase3_tlb_evict.s TLB_ENTRIES=4 TLB_PAGE_BITS=8
#
# Touches 5 distinct pages at 0x0100, 0x0200, 0x0300, 0x0400, 0x0500,
# then re-accesses 0x0100 (evicted under 4-entry LRU).
# ============================================================
    addi x1, x0, 256        # page 1 (0x0100)
    addi x2, x0, 512        # page 2 (0x0200)
    addi x3, x0, 768        # page 3 (0x0300)
    addi x4, x0, 1024       # page 4 (0x0400)
    addi x5, x0, 1280       # page 5 (0x0500)
    addi x10, x0, 10
    addi x11, x0, 20
    addi x12, x0, 30
    addi x13, x0, 40
    addi x14, x0, 50
    sw   x10, 0(x1)         # miss (fill slot 0)
    sw   x11, 0(x2)         # miss (fill slot 1)
    sw   x12, 0(x3)         # miss (fill slot 2)
    sw   x13, 0(x4)         # miss (fill slot 3)
    sw   x14, 0(x5)         # miss (evict page 1 under 4-entry LRU)
    lw   x20, 0(x1)         # miss if 4-entry/256B, hit if 8-entry/4KB
    lw   x21, 0(x2)
    lw   x22, 0(x3)
    lw   x23, 0(x4)
    lw   x24, 0(x5)
    ebreak
