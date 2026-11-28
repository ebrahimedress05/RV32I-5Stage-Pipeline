# ============================================================
# phase0_basic.s - Phase 0 hazard-free smoke test
# Run with: make test PROGRAM=tb/programs/phase0_basic.s
# ============================================================


    # ---- Immediates (no dependencies between these) ----
    addi x1, x0, 5            # x1 = 5
    addi x2, x0, 10           # x2 = 10
    addi x3, x0, -3           # x3 = -3 (0xFFFFFFFD)
    lui  x4, 0x12345          # x4 = 0x12345000
    addi x5, x0, 0x7ff        # x5 = 2047
    addi x10, x0, 0x400       # x10 = 0x400 (data base address)

    # ---- ALU ops: x1/x2/x3/x5 were written 3+ instructions ago ----
    add  x6, x1, x2           # x6 = 15
    sub  x7, x2, x1           # x7 = 5
    xor  x8, x1, x2           # x8 = 15
    and  x9, x3, x5           # x9 = 0x7FD (2045)
    or   x11, x1, x3          # x11 = -3

    nop
    nop
    nop

    # ---- Stores: x6, x7, x4 and x10 are all ready by now ----
    sw   x6, 0(x10)           # mem[0x400] = 15
    sw   x7, 4(x10)           # mem[0x404] = 5
    sw   x4, 8(x10)           # mem[0x408] = 0x12345000

    nop
    nop
    nop

    # ---- Loads: the stores completed several instructions ago ----
    lw   x12, 0(x10)          # x12 = 15
    lw   x13, 4(x10)          # x13 = 5
    lw   x14, 8(x10)          # x14 = 0x12345000

    nop
    nop
    nop

    # ---- Consume loaded values (3+ instructions after each lw) ----
    add  x15, x12, x13        # x15 = 20
    sub  x16, x12, x13        # x16 = 10
    xor  x17, x14, x12        # x17 = 0x1234500F

    nop
    nop
    nop

    ebreak