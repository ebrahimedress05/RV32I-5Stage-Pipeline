# ============================================================
# phase2_exc_ecall.s - ECALL is a precise exception
# Run: make test PROGRAM=tb/programs/phase2_exc_ecall.s
#
# Trap handler lives at 0x100 (TRAP_VECTOR).
# Expected trace: x1 = 5, x2 = 7 (older, retire), then x10 = 1 (handler).
# Must NOT appear: the ecall itself, x3, x4 (younger, wrong path),
# and the first ebreak must NOT halt the run.
# ============================================================
    addi x1, x0, 5            # older: must retire
    addi x2, x0, 7            # older: must retire
    ecall                     # TRAP: must not retire, PC -> 0x100
    addi x3, x0, 99           # younger (ID slot): must not write x3
    addi x4, x0, 98           # younger (IF slot): must not write x4
    ebreak                    # younger: must NOT halt the run

    .org 0x100
handler:
    addi x10, x0, 1           # x10 = 1 (proves the redirect landed)
    ebreak