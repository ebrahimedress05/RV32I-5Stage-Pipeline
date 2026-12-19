# ============================================================
# phase2_exc_branch_misaligned.s - misaligned branch target (repeated)
# Run: make test PROGRAM=tb/programs/phase2_exc_branch_misaligned.s
#
# Tests:
#   1. A NOT-taken branch with a misaligned target (+6) must NOT trap.
#   2. A TAKEN branch with a misaligned target (+6) must trap (mepc =
#      branch PC + 6, mcause = 0) on EVERY execution, even when repeated
#      3 times with the dynamic BHT/BTB enabled. Without gating
#      bp_update_en and checking actual branch taken/target in
#      fetch_misaligned_ex, the BTB would learn the misaligned target on
#      iteration 1 and suppress the trap on iterations 2+.
#   3. Neither shadow instruction after the branch may execute.
#
# Expected: x12 = 1, x30 = 3, x25 = 3, 3 traps (mepc=0x1a, mcause=0).
# ============================================================
    addi x2, x0, 3            # execute misaligned branch 3 times
    addi x29, x0, 0x20        # resume PC = address of `resume`
    addi x30, x0, 0           # trap counter
    bne  x0, x0, 6            # NOT taken, misaligned target: must NOT trap
    addi x12, x0, 1           # confirms fall-through
b_mis:
    beq  x0, x0, 6            # TAKEN to 0x1a (misaligned): traps 3 times
    addi x10, x0, 99          # poison slot 1: must NOT run
    addi x11, x0, 99          # poison slot 2: must NOT run
resume:
    blt  x30, x2, b_mis       # loop back to the same branch
    addi x25, x30, 0          # x25 = 3
    ebreak

    .org 0x100
handler:
    addi x30, x30, 1
    jalr x0, x29, 0
