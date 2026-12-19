# ============================================================
# phase2_exc_misaligned_mix.s - every misaligned case traps, legal ones do not
# Run: make test PROGRAM=tb/programs/phase2_exc_misaligned_mix.s
#
# Resume trick (there is no mepc/mret): before each risky instruction,
# "jal x31, next" puts the address of that instruction in x31. The handler
# counts traps in x30 and returns to x31 + 4 = the instruction AFTER it.
#
# 6 traps expected (x30 = 1..6): lw+1, lw+2, lh+1, lhu+3, sw+2, sh+1.
# x3 must never be written (faulting loads write nothing).
# The legal accesses afterwards must all complete normally.
# ============================================================
    addi x1, x0, 64           # base address
    li   x2, 0x01020304
    sw   x2, 0(x1)            # mem[64] = 0x01020304
    sw   x2, 4(x1)            # mem[68] = 0x01020304
    addi x6, x0, 0x34         # small byte value (see note below)
    li   x7, 0x0506           # small halfword value
# NOTE: the course golden_model.py crashes (OverflowError in store()) on
# sb/sh when the register value does not fit the access size, so every
# sb/sh below uses x6 / x7 instead of the 32-bit x2.

    jal  x31, t1
t1: lw   x3, 1(x1)            # TRAP: lw offset 1
    jal  x31, t2
t2: lw   x3, 2(x1)            # TRAP: lw offset 2
    jal  x31, t3
t3: lh   x3, 1(x1)            # TRAP: lh offset 1
    jal  x31, t4
t4: lhu  x3, 3(x1)            # TRAP: lhu offset 3
    jal  x31, t5
t5: sw   x2, 2(x1)            # TRAP: sw offset 2 (must not write memory)
    jal  x31, t6
t6: sh   x7, 1(x1)            # TRAP: sh offset 1 (must not write memory)

    lw   x10, 0(x1)           # legal: still 0x01020304 (no faulting store leaked)
    lh   x11, 2(x1)           # legal aligned half
    lhu  x12, 0(x1)           # legal aligned half
    lb   x13, 3(x1)           # legal byte (never misaligned)
    lbu  x14, 1(x1)           # legal byte at an odd address
    sb   x6, 7(x1)            # legal byte store at an odd address
    sh   x7, 6(x1)            # legal aligned half store
    lw   x15, 4(x1)           # legal word, shows both stores
    ebreak

    .org 0x100
handler:
    addi x30, x30, 1          # count the trap
    jalr x0, x31, 4           # resume after the faulting instruction