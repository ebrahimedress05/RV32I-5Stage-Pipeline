# ============================================================
# phase2_exc_illegal.s - illegal instruction is a precise exception
# Run: make test PROGRAM=tb/programs/phase2_exc_illegal.s
#
# Expected trace: x1 = 5 (older), then x10 = 2 (handler at 0x100).
# Must NOT appear: x3, x4 (younger, wrong path); the first ebreak must not halt.
# ============================================================
    addi x1, x0, 5            # older: must retire
    .word 0xFFFFFFFF          # TRAP: illegal opcode, must not retire
    addi x3, x0, 99           # younger: must not write x3
    addi x4, x0, 98           # younger: must not write x4
    ebreak                    # younger: must NOT halt the run

    .org 0x100
handler:
    addi x10, x0, 2           # x10 = 2 (proves the redirect landed)
    ebreak