# ============================================================
# phase2_exc_illegal_rtype.s — Illegal R-type funct7 encoding
# Run: make test PROGRAM=tb/programs/phase2_exc_illegal_rtype.s
#
# Verifies reserved R-type funct7 (0000001 on ADD funct3=000,
# encoding 0x021080B3) raises an illegal-instruction exception
# (mcause=2) without modifying rd (x1).
# Expected: x1 stays 5, x30 = 1 trap, x25 = 1.
# ============================================================
    addi x1, x0, 5
    addi x30, x0, 0

    jal  x31, t_bad
t_bad:
    .word 0x021080B3          # add x1, x1, x1 with reserved funct7=0000001

    addi x25, x30, 0          # x25 = 1
    ebreak

    .org 0x100
handler:
    addi x30, x30, 1
    jalr x0, x31, 4
