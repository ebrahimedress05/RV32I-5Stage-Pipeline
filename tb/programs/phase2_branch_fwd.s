# ============================================================
# phase2_branch_fwd.s - forwarding into the branch comparator
# Run: make test PROGRAM=tb/programs/phase2_branch_fwd.s
#
# Every test is built so that reading the STALE register value
# (no forwarding) gives the opposite branch decision.
# Every forward TAKEN branch has two poison instructions in its
# shadow: slot 1 (ID) writes the result register, slot 2 (IF)
# writes x28. x28 must stay 0.
# x2 = 7 is the reference value. Expected at the end:
#   x10 x12 x13 x14 x15 x16 x19 x21 x23 = 1, x11 = 1, x18 = 1, x28 = 0
# ============================================================
    li   x2, 7
    nop
    nop
    nop

    # ---- A1: rs1 from EX/MEM (producer directly before the branch) ----
    addi x1, x0, 7            # producer (old x1 = 0)
    beq  x1, x2, a1_t         # 7 == 7 -> TAKEN (stale 0 would not take it)
    addi x10, x0, 99          # SHADOW slot 1
    addi x28, x0, 99          # SHADOW slot 2
a1_t:
    addi x10, x10, 1          # x10 = 1

    # ---- A2: rs2 from EX/MEM, NOT-taken case ----
    addi x3, x0, 7            # producer
    bne  x2, x3, a2_t         # 7 vs 7 -> NOT taken (stale 0 would take it)
    addi x11, x0, 1           # x11 = 1
a2_t:

    # ---- A3: rs1 from MEM/WB and rs2 from EX/MEM in the same branch ----
    addi x5, x0, 3            # older producer -> MEM/WB when branch is in EX
    addi x6, x0, 4            # newer producer -> EX/MEM
    blt  x5, x6, a3_t         # 3 < 4 -> TAKEN (stale 0 < 0 is false)
    addi x12, x0, 99
    addi x28, x0, 99
a3_t:
    addi x12, x12, 1          # x12 = 1

    # ---- B1: rs1 from MEM/WB (branch two instructions after producer) ----
    addi x7, x0, 7
    nop
    beq  x7, x2, b1_t         # 7 == 7 -> TAKEN
    addi x13, x0, 99
    addi x28, x0, 99
b1_t:
    addi x13, x13, 1          # x13 = 1

    # ---- B2: rs2 from MEM/WB ----
    addi x8, x0, 20
    nop
    blt  x2, x8, b2_t         # 7 < 20 -> TAKEN (stale 0: 7 < 0 is false)
    addi x14, x0, 99
    addi x28, x0, 99
b2_t:
    addi x14, x14, 1          # x14 = 1

    # ---- C: register-file WB->ID bypass (branch three after producer) ----
    addi x9, x0, 7
    nop
    nop
    beq  x9, x2, c1_t         # 7 == 7 -> TAKEN
    addi x15, x0, 99
    addi x28, x0, 99
c1_t:
    addi x15, x15, 1          # x15 = 1

    # ---- D: comparisons against x0 ----
    beq  x0, x0, d1_t         # always TAKEN
    addi x16, x0, 99
    addi x28, x0, 99
d1_t:
    addi x16, x16, 1          # x16 = 1

    addi x17, x0, 5           # producer
    beq  x17, x0, d2_t        # 5 vs 0 -> NOT taken (stale 0 would take it)
    addi x18, x0, 1           # x18 = 1
d2_t:

    addi x0, x0, 5            # write to x0 must be discarded, never forwarded
    beq  x0, x25, d3_t        # x0 reads 0, x25 was never written (0) -> TAKEN
    addi x19, x0, 99
    addi x28, x0, 99
d3_t:
    addi x19, x19, 1          # x19 = 1

    addi x20, x0, 1           # producer
    bne  x20, x0, d4_t        # 1 != 0 -> TAKEN
    addi x21, x0, 99
    addi x28, x0, 99
d4_t:
    addi x21, x21, 1          # x21 = 1

    # ---- E: EX/MEM must beat MEM/WB when both write the same register ----
    addi x22, x0, 1           # older write -> MEM/WB
    addi x22, x0, 7           # newer write -> EX/MEM (x22 = 7)
    beq  x22, x2, e1_t        # must see 7 -> TAKEN (wrong priority sees 1)
    addi x23, x0, 99
    addi x28, x0, 99
e1_t:
    addi x23, x23, 1          # x23 = 1

    ebreak