# ============================================================
# phase2_branch_edge.s - boundary compares and branch-sequence edge cases
# Run: make test PROGRAM=tb/programs/phase2_branch_edge.s
#
# x1 = 0x80000000  (signed INT_MIN,  unsigned 2^31)
# x2 = 0x7FFFFFFF  (signed INT_MAX,  unsigned 2^31 - 1)
# x3 = 5           (generic operand, always equal to itself)
# Poison convention: slot 1 writes the result register (99), slot 2
# writes x28 (99). Expected at the end: x10..x17 = 1, x20 = 1,
# x21 = 1, x23 = 1, x24 = 1, x25 = 1, x28 = 0
# ============================================================
    li   x1, 0x80000000
    li   x2, 0x7FFFFFFF
    li   x3, 5
    nop
    nop
    nop

    # ---- BLT (signed): INT_MIN is the smallest value ----
    blt  x1, x2, e01          # INT_MIN < INT_MAX signed -> TAKEN
    addi x10, x0, 99          # SHADOW slot 1
    addi x28, x0, 99          # SHADOW slot 2
e01:
    addi x10, x10, 1          # x10 = 1

    blt  x2, x1, e02          # INT_MAX < INT_MIN signed is false -> NOT taken
    addi x11, x0, 1           # x11 = 1
e02:

    # ---- BGE (signed) ----
    bge  x2, x1, e03          # INT_MAX >= INT_MIN signed -> TAKEN
    addi x12, x0, 99
    addi x28, x0, 99
e03:
    addi x12, x12, 1          # x12 = 1

    bge  x1, x2, e04          # INT_MIN >= INT_MAX signed is false -> NOT taken
    addi x13, x0, 1           # x13 = 1
e04:

    # ---- BLTU (unsigned): same operands as BLT, opposite outcomes ----
    bltu x2, x1, e05          # 0x7FFFFFFF < 0x80000000 unsigned -> TAKEN (BLT was NOT)
    addi x14, x0, 99
    addi x28, x0, 99
e05:
    addi x14, x14, 1          # x14 = 1

    bltu x1, x2, e06          # 0x80000000 < 0x7FFFFFFF unsigned is false -> NOT taken (BLT was taken)
    addi x15, x0, 1           # x15 = 1
e06:

    # ---- BGEU (unsigned): same operands as BGE, opposite outcomes ----
    bgeu x1, x2, e07          # 0x80000000 >= 0x7FFFFFFF unsigned -> TAKEN (BGE was NOT)
    addi x16, x0, 99
    addi x28, x0, 99
e07:
    addi x16, x16, 1          # x16 = 1

    bgeu x2, x1, e08          # 0x7FFFFFFF >= 0x80000000 unsigned is false -> NOT taken (BGE was taken)
    addi x17, x0, 1           # x17 = 1
e08:

    # ---- Target == PC+4: taken branch whose target is the very next instruction ----
    # The copy of the target already sitting in ID and the next one in IF are
    # both squashed and refetched, so each instruction below must run exactly ONCE.
    beq  x3, x3, p4_a         # TAKEN, target == PC+4
p4_a:
    addi x20, x20, 1          # x20 = 1 (x20 = 2 would mean it ran twice)
    addi x21, x21, 1          # x21 = 1 (x21 = 2 would mean it ran twice)

    # ---- Not-taken branch immediately followed by a taken branch ----
    bne  x3, x3, n1_end       # NOT taken (5 == 5)
    beq  x3, x3, n1_t         # TAKEN, directly behind the not-taken branch
    addi x23, x0, 99          # SHADOW slot 1
    addi x28, x0, 99          # SHADOW slot 2
n1_t:
    addi x23, x23, 1          # x23 = 1
n1_end:

    # same pattern, different branch types on the boundary operands
    blt  x2, x1, n2_end       # signed: INT_MAX < INT_MIN is false -> NOT taken
    bltu x2, x1, n2_t         # unsigned: 0x7FFFFFFF < 0x80000000 -> TAKEN
    addi x24, x0, 99
    addi x28, x0, 99
n2_t:
    addi x24, x24, 1          # x24 = 1
n2_end:

    # ---- Taken branch that lands directly on a not-taken branch ----
    beq  x3, x3, n3_a         # TAKEN
    addi x25, x0, 99
    addi x28, x0, 99
n3_a:
    bne  x3, x3, n3_end       # NOT taken, first instruction at the redirect target
    addi x25, x25, 1          # x25 = 1 (the not-taken branch must not flush it)
n3_end:

    ebreak