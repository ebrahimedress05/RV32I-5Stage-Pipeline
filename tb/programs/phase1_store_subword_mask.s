# ============================================================
# phase1_store_subword_mask.s — SB/SH with upper bits set in rs2
# Run: make test PROGRAM=tb/programs/phase1_store_subword_mask.s
#
# Verifies sw/golden_model.py masks sb/sh values to 8/16 bits instead
# of raising OverflowError, and RTL stores only the low byte/halfword.
# ============================================================
    addi x1, x0, 64         # base address
    li   x2, 0xDEADBEEF
    sw   x0, 0(x1)          # clear mem[64]
    sw   x0, 4(x1)          # clear mem[68]

    sb   x2, 0(x1)          # stores 0xEF at mem[64]
    sb   x2, 3(x1)          # stores 0xEF at mem[67]
    sh   x2, 4(x1)          # stores 0xBEEF at mem[68..69]

    lw   x3, 0(x1)          # 0xEF0000EF
    lw   x4, 4(x1)          # 0x0000BEEF
    lb   x5, 0(x1)          # 0xFFFFFFEF
    lbu  x6, 0(x1)          # 0x000000EF
    lh   x7, 4(x1)          # 0xFFFFBEEF
    lhu  x8, 4(x1)          # 0x0000BEEF
    ebreak
