# ============================================================
# phase2_exc_fetch_misaligned.s - jump to a non word-aligned target
# Run: make test PROGRAM=tb/programs/phase2_exc_fetch_misaligned.s
#
# The jump itself retires (writes x6); the fetch of the misaligned target
# traps, so the handler runs and nothing at the target executes.
# The handler counts the trap in x30 and resumes at x29 (the addi x25).
# ============================================================
    addi x29, x0, 0x28        # resume point
    addi x5, x0, 0x22         # misaligned target (bit 1 set)
    jalr x6, x5, 0            # jump retires (x6 = 0xc), then the fetch traps
    addi x10, x0, 99          # must NOT run
    addi x11, x0, 99          # must NOT run
    addi x12, x0, 99          # must NOT run
    addi x13, x0, 99          # must NOT run
    addi x14, x0, 99          # must NOT run
    addi x15, x0, 99          # must NOT run
    addi x16, x0, 99          # must NOT run
    addi x25, x30, 0          # x25 = trap count, must be 1
    ebreak

    .org 0x100
handler:
    addi x30, x30, 1
    jalr x0, x29, 0