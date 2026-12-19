# ============================================================
# phase2_exc_illegal_funct3.s — Illegal load/store/branch funct3
# Run: make test PROGRAM=tb/programs/phase2_exc_illegal_funct3.s
#
# Verifies reserved funct3 encodings raise illegal-instruction
# exceptions (mcause=2) without committing side effects:
#   - load   funct3=3'b011 (0x00003083)
#   - store  funct3=3'b011 (0x00003023)
#   - branch funct3=3'b010 (0x00002263)
#
# Expected: x30 = 3 traps, x25 = 3, x1 unchanged (0).
# ============================================================
    addi x1, x0, 0
    addi x30, x0, 0

    jal  x31, t_ld
t_ld:
    .word 0x00003083          # illegal load funct3=011, rd=x1

    jal  x31, t_st
t_st:
    .word 0x00003023          # illegal store funct3=011

    jal  x31, t_br
t_br:
    .word 0x00002263          # illegal branch funct3=010

    addi x25, x30, 0          # x25 = 3
    ebreak

    .org 0x100
handler:
    addi x30, x30, 1
    jalr x0, x31, 4
