# ============================================================
# phase2_exc_illegal_system.s — Unsupported SYSTEM instruction
# Run: make test PROGRAM=tb/programs/phase2_exc_illegal_system.s
#
# Verifies unsupported SYSTEM opcode (7'b1110011) encodings
# other than ECALL/EBREAK (here 0xC00020F3, CSRRS rdcycle)
# raise an illegal-instruction exception (mcause=2) without
# writing rd (x1).
# Expected: x1 stays 7, x30 = 1 trap, x25 = 1.
# ============================================================
    addi x1, x0, 7
    addi x30, x0, 0

    jal  x31, t_sys
t_sys:
    .word 0xC00020F3          # SYSTEM / CSRRS x1, cycle, x0 (unsupported -> illegal)

    addi x25, x30, 0          # x25 = 1
    ebreak

    .org 0x100
handler:
    addi x30, x30, 1
    jalr x0, x31, 4
