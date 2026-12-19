# ============================================================
# phase2_exc_wrongpath.s - wrong-path instructions must NOT raise exceptions
# Run: make test PROGRAM=tb/programs/phase2_exc_wrongpath.s
#
# Every exception below sits in the 2-instruction shadow of a taken branch
# or jump, so it is fetched but squashed before it reaches EX. None of them
# may trap. If one does, the handler runs early and ends the program with
# ebreak, so the trace stops short.
# At the very end ONE real trap (control case) proves traps still work.
#
# Expected trace: x1 = 5, x10 x11 x12 x13 x14 = 1, then x30 = 1 (handler).
# ============================================================
    addi x1, x0, 5

    # ---- W1: taken beq, shadow = illegal + ecall ----
    beq  x1, x1, w1
    .word 0xFFFFFFFF          # shadow slot 1 (ID): illegal, must NOT trap
    ecall                     # shadow slot 2 (IF): must NOT trap
w1: addi x10, x0, 1

    # ---- W2: taken bne, shadow = misaligned load + misaligned store ----
    bne  x1, x0, w2
    lw   x3, 1(x0)            # shadow slot 1: misaligned load, must NOT trap
    sw   x1, 2(x0)            # shadow slot 2: misaligned store, must NOT trap
w2: addi x11, x0, 1

    # ---- W3: jal, shadow = ecall + illegal ----
    jal  x0, w3
    ecall                     # shadow slot 1
    .word 0xFFFFFFFF          # shadow slot 2
w3: addi x12, x0, 1

    # ---- W4: jalr, shadow = illegal + misaligned load ----
    auipc x5, 0               # x5 = address of this auipc (P)
    addi  x5, x5, 20          # x5 = P + 20 = address of w4
    jalr  x0, x5, 0
    .word 0xFFFFFFFF          # shadow slot 1
    lw    x3, 3(x0)           # shadow slot 2
w4: addi x13, x0, 1

    # ---- W5: taken backward branch (loop), shadow = ecall + illegal ----
    addi x6, x0, 0
    addi x7, x0, 2
w5: addi x6, x6, 1
    bne  x6, x7, w5           # taken once, falls through when x6 == 2
    addi x14, x0, 1           # fall-through (correct path)

    # ---- Control case: a NOT-taken branch does not protect the next instr ----
    bne  x1, x1, never        # not taken
    ecall                     # CORRECT PATH: this one MUST trap
    addi x20, x0, 99          # younger than the trap: must not run
never:
    addi x21, x0, 99          # must not run (skipped by the handler's ebreak)
    ebreak                    # must NOT be reached

    .org 0x100
handler:
    addi x30, x30, 1          # x30 = 1: exactly one trap in the whole program
    ebreak