# ============================================================
# phase2_exc_illegal_shift.s — Reserved funct7 on SLLI/SRLI/SRAI
# Run: make test PROGRAM=tb/programs/phase2_exc_illegal_shift.s
#
# Verifies:
#   - Valid SLLI (funct7=0000000), SRLI (0000000), SRAI (0100000) execute.
#   - Reserved funct7 encodings on SLLI (0000001, 0100000), SRLI/SRAI (0000001)
#     all raise illegal-instruction exceptions (mcause=2) without writing rd.
#
# Expected: x1=16, x2=0xFFFFFFF0, x3=0x0FFFFFFF, x4=0xFFFFFFFF, x30=3 traps.
# ============================================================
    addi x1, x0, 16
    slli x1, x1, 0          # valid slli (funct7=0000000): x1 = 16
    addi x2, x0, -16        # x2 = 0xFFFFFFF0
    srli x3, x2, 4          # valid srli (funct7=0000000): x3 = 0x0FFFFFFF
    srai x4, x2, 4          # valid srai (funct7=0100000): x4 = 0xFFFFFFFF

    # Illegal shifts (must trap with mcause=2, must NOT write x10/x11/x12)
    jal  x31, t1
t1: .word 0x02109513        # slli x10, x1, 1 with funct7=0000001
    jal  x31, t2
t2: .word 0x40109593        # slli x11, x1, 1 with funct7=0100000
    jal  x31, t3
t3: .word 0x02115613        # srli x12, x2, 1 with funct7=0000001

    addi x25, x30, 0        # x25 = 3
    ebreak

    .org 0x100
handler:
    addi x30, x30, 1
    jalr x0, x31, 4
