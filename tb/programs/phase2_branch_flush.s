# ============================================================
# phase2_branch_flush.s - wrong-path (shadow) flush tests
# Run: make test PROGRAM=tb/programs/phase2_branch_flush.s
#
# Pipeline view: when a branch is in EX, the instruction in ID
# (branch+4) and the one in IF (branch+8) are the shadow. They
# must never retire, never write memory, never halt the run.
# Expected at the end: x10 = 1, x11 = 3, x12 = 1, x13 = 1,
#   x14 = 2, x15 = 3, x16 = 2, x4 = 0, mem[72] = 2,
#   and NO store of 77 to mem[64].
# ============================================================
    addi x1, x0, 5
    addi x2, x0, 64           # base address
    addi x3, x0, 77           # distinctive store data
    nop
    nop
    nop

    # ---- F1: sw, lw, ebreak in the shadow of a taken branch ----
    beq  x1, x1, f1_t         # always TAKEN
    sw   x3, 0(x2)            # SHADOW: must not store 77 to mem[64]
    lw   x4, 0(x2)            # SHADOW: must not write x4
    ebreak                    # SHADOW: must not halt the run
f1_t:
    addi x10, x0, 1           # x10 = 1 (redirect landed on the right target)

    # ---- F2: a wrong-path branch must never redirect the PC ----
    bne  x1, x0, f2_t         # TAKEN (5 != 0)
    beq  x0, x0, f2_w         # SHADOW: always-taken wrong-path branch
    addi x11, x0, 99          # SHADOW
f2_w:
    addi x11, x0, 88          # only reachable via the wrong-path branch
f2_t:
    addi x11, x0, 3           # x11 = 3

    # ---- F3: back-to-back taken branches (target is another taken branch) ----
    beq  x1, x1, f3_a         # TAKEN
    addi x12, x0, 99          # SHADOW
f3_a:
    beq  x1, x1, f3_b         # TAKEN again, right at the target
    addi x12, x0, 98          # SHADOW
f3_b:
    addi x12, x12, 1          # x12 = 1

    # ---- F4: a NOT-taken branch must not flush anything ----
    bne  x1, x1, f4_t         # never taken
    addi x13, x0, 1           # must execute: x13 = 1
    addi x14, x0, 2           # must execute: x14 = 2
f4_t:
    addi x15, x0, 3           # x15 = 3

    # ---- F5: store in the shadow of a BACKWARD taken branch ----
    addi x16, x0, 0
    addi x17, x0, 2
f5_loop:
    addi x16, x16, 1
    bne  x16, x17, f5_loop    # taken once (x16 = 1), falls through at x16 = 2
    sw   x16, 8(x2)           # must execute exactly ONCE with x16 = 2;
                              # a leaked shadow copy would store 1 first
    ebreak