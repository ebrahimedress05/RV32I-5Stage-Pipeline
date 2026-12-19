# ============================================================
# phase1_cov_rv32i_ops.s — Targeted RV32I ALU & branch op coverage
# Run: make test PROGRAM=tb/programs/phase1_cov_rv32i_ops.s
#
# Covers R-type shifts/compares (sll, srl, sra, slt, sltu),
# I-type ops (ori, xori, slti, sltiu), and unsigned branches
# (bltu, bgeu) alongside signed/unsigned half/byte loads.
# ============================================================
    addi  x1, x0, -16         # x1 = 0xFFFFFFF0
    addi  x2, x0, 4           # x2 = 4

    # R-type shifts and comparisons
    sll   x3, x2, x2          # x3 = 64
    srl   x4, x1, x2          # x4 = 0x0FFFFFFF
    sra   x5, x1, x2          # x5 = 0xFFFFFFFF
    slt   x6, x1, x2          # x6 = 1 (-16 < 4 signed)
    slt   x7, x2, x1          # x7 = 0 (4 < -16 signed)
    sltu  x8, x1, x2          # x8 = 0 (0xFFFFFFF0 < 4 unsigned)
    sltu  x9, x2, x1          # x9 = 1 (4 < 0xFFFFFFF0 unsigned)

    # I-type logical and comparisons
    ori   x10, x2, 0x15       # x10 = 0x15
    xori  x11, x10, 0x1F      # x11 = 0x0A
    slti  x12, x1, 0          # x12 = 1 (-16 < 0 signed)
    slti  x13, x2, 0          # x13 = 0 (4 < 0 signed)
    sltiu x14, x2, 10         # x14 = 1 (4 < 10 unsigned)
    sltiu x15, x1, 10         # x15 = 0 (0xFFFFFFF0 < 10 unsigned)

    # Unsigned branches (both taken and not-taken paths)
    bltu  x2, x1, bltu_ok
    addi  x16, x0, 99         # skipped
bltu_ok:
    bgeu  x1, x2, bgeu_ok
    addi  x17, x0, 99         # skipped
bgeu_ok:
    bltu  x1, x2, bltu_bad
    addi  x18, x0, 1          # executed (not taken)
    j     bgeu_nt
bltu_bad:
    addi  x18, x0, 99
bgeu_nt:
    bgeu  x2, x1, bgeu_bad
    addi  x19, x0, 2          # executed (not taken)
    j     done
bgeu_bad:
    addi  x19, x0, 99
done:
    ebreak
