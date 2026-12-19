# ============================================================
# phase2_exc_two_in_flight.s - two exceptions in flight: the older wins
# Run: make test PROGRAM=tb/programs/phase2_exc_two_in_flight.s
#
# Round 1: ecall (older) directly followed by an illegal word (younger).
# Round 2: misaligned lw (older) directly followed by ecall (younger).
# Only the OLDER one may trap. The younger is squashed, so exactly one
# trap per round (x24 = 1 after round 1, x25 = 2 after round 2).
# Resume trick: "jal x31, p" puts the faulting address in x31; the handler
# returns to x31 + 8 = the instruction after the younger one.
# ============================================================
    addi x1, x0, 5            # older: must retire

    jal  x31, p1
p1: ecall                     # OLDER: traps (cause 11)
    .word 0xFFFFFFFF          # YOUNGER: must NOT trap
    addi x21, x0, 1           # resume point: x21 = 1
    addi x24, x30, 0          # x24 = trap count after round 1, must be 1

    jal  x31, p2
p2: lw   x3, 1(x0)            # OLDER: misaligned, traps (cause 4)
    ecall                     # YOUNGER: must NOT trap
    addi x22, x0, 1           # resume point: x22 = 1
    addi x25, x30, 0          # x25 = trap count after round 2, must be 2

    ebreak

    .org 0x100
handler:
    addi x30, x30, 1
    jalr x0, x31, 8