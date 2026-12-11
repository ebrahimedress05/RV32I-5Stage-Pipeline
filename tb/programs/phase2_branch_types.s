# ============================================================
# phase2_branch_types.s - all 6 branch types, taken and not taken
# Run: make test PROGRAM=tb/programs/phase2_branch_types.s
#
# Operands (set up first, 3 nops so no forwarding is involved):
#   x1 = 5, x2 = 5 (equal to x1), x3 = 6
#   x4 = -1 (0xFFFFFFFF: -1 signed, max unsigned), x5 = 1
#
# TAKEN tests (two poison instructions in the shadow):
#   slot 1 (in ID when the branch is in EX) writes 99 into the result
#          register; the target increments it -> result = 1
#   slot 2 (in IF when the branch is in EX) writes 99 into x28
#   Slot 1 is killed by the ID/EX flush, slot 2 by the IF/ID flush,
#   so each flush is checked independently. x28 must stay 0.
# NOT-TAKEN tests: the fall-through instruction writes 1
#                  (if the branch is wrongly taken it is skipped)
# Expected at the end: x6..x21 = 1, x22 = 3, x24 = 1, x28 = 0
# ============================================================
    li   x1, 5
    li   x2, 5
    li   x3, 6
    li   x4, -1
    li   x5, 1
    nop
    nop
    nop

    # ---- BEQ ----
    beq  x1, x2, t01          # 5 == 5 -> TAKEN
    addi x6, x0, 99           # SHADOW slot 1 (ID)
    addi x28, x0, 99          # SHADOW slot 2 (IF)
t01:
    addi x6, x6, 1            # x6 = 1

    beq  x1, x3, t02          # 5 != 6 -> NOT taken
    addi x7, x0, 1            # x7 = 1
t02:

    # ---- BNE ----
    bne  x1, x3, t03          # 5 != 6 -> TAKEN
    addi x8, x0, 99
    addi x28, x0, 99
t03:
    addi x8, x8, 1            # x8 = 1

    bne  x1, x2, t04          # 5 == 5 -> NOT taken
    addi x9, x0, 1            # x9 = 1
t04:

    # ---- BLT (signed) ----
    blt  x4, x5, t05          # -1 < 1 signed -> TAKEN
    addi x10, x0, 99
    addi x28, x0, 99
t05:
    addi x10, x10, 1          # x10 = 1

    blt  x5, x4, t06          # 1 < -1 signed is false -> NOT taken
    addi x11, x0, 1           # x11 = 1
t06:

    blt  x1, x2, t07          # 5 < 5 is false (equal) -> NOT taken
    addi x12, x0, 1           # x12 = 1
t07:

    # ---- BGE (signed) ----
    bge  x5, x4, t08          # 1 >= -1 signed -> TAKEN
    addi x13, x0, 99
    addi x28, x0, 99
t08:
    addi x13, x13, 1          # x13 = 1

    bge  x4, x5, t09          # -1 >= 1 signed is false -> NOT taken
    addi x14, x0, 1           # x14 = 1
t09:

    bge  x1, x2, t10          # 5 >= 5 (equal) -> TAKEN
    addi x15, x0, 99
    addi x28, x0, 99
t10:
    addi x15, x15, 1          # x15 = 1

    # ---- BLTU (unsigned): same operands as BLT, opposite outcomes ----
    bltu x5, x4, t11          # 1 < 0xFFFFFFFF unsigned -> TAKEN (BLT was NOT)
    addi x16, x0, 99
    addi x28, x0, 99
t11:
    addi x16, x16, 1          # x16 = 1

    bltu x4, x5, t12          # 0xFFFFFFFF < 1 unsigned is false -> NOT taken (BLT was taken)
    addi x17, x0, 1           # x17 = 1
t12:

    bltu x1, x2, t13          # 5 < 5 is false (equal) -> NOT taken
    addi x18, x0, 1           # x18 = 1
t13:

    # ---- BGEU (unsigned): same operands as BGE, opposite outcomes ----
    bgeu x4, x5, t14          # 0xFFFFFFFF >= 1 unsigned -> TAKEN (BGE was NOT)
    addi x19, x0, 99
    addi x28, x0, 99
t14:
    addi x19, x19, 1          # x19 = 1

    bgeu x5, x4, t15          # 1 >= 0xFFFFFFFF is false -> NOT taken (BGE was taken)
    addi x20, x0, 1           # x20 = 1
t15:

    bgeu x1, x2, t16          # 5 >= 5 (equal) -> TAKEN
    addi x21, x0, 99
    addi x28, x0, 99
t16:
    addi x21, x21, 1          # x21 = 1

    # ---- Bonus: backward branch with a different type (BLT) ----
    li   x22, 0
    li   x23, 3
back_loop:
    addi x22, x22, 1
    blt  x22, x23, back_loop  # taken twice, falls through when x22 == 3
    addi x24, x0, 1           # x24 = 1 (fall-through reached once)

    ebreak