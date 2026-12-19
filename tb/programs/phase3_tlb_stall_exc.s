# ============================================================
# phase3_tlb_stall_exc.s — TLB miss coinciding with exceptions
# Run: make test PROGRAM=tb/programs/phase3_tlb_stall_exc.s
#
# Forces cold TLB misses on page 0 (0x0080) and page 1 (0x1000)
# with trapping instructions immediately behind the loads in EX.
# Verifies older loads retire first and mepc/mcause latch once.
# ============================================================
    addi x1, x0, 128        # page 0 (0x0080)
    li   x6, 0x1000         # page 1 (0x1000)
    addi x2, x0, 55
    addi x4, x0, 66
    sw   x2, 0(x1)          # cold TLB miss page 0
    sw   x4, 0(x6)          # cold TLB miss page 1

    # Round 1: load on page 0 (TLB hit, cache miss) + ecall
    jal  x31, p1
p1: lw   x3, 0(x1)          # older load must retire (x3 = 55)
    ecall                   # waits in EX during mem_stall
    addi x21, x0, 1         # resume point

    # Round 2: load on page 2 (0x2000, cold TLB miss + cache miss) + misaligned sw
    li   x7, 0x2000
    jal  x31, p2
p2: lw   x8, 0(x7)          # older load causes TLB miss + cache miss (x8 = 0)
    sw   x2, 2(x1)          # misaligned store waits in EX, must not write
    addi x22, x0, 1         # resume point
    ebreak

    .org 0x100
handler:
    addi x30, x30, 1
    jalr x0, x31, 8
