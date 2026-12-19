# ============================================================
# phase2_exc_store_misaligned.s - a faulting store must not write memory
# Run: make test PROGRAM=tb/programs/phase2_exc_store_misaligned.s
#
# mem[64] = 77 is written by a legal store. The next store is a
# misaligned word store of poison data (0x11111111) to address 66.
# It must NOT change memory and must NOT appear in the trace.
# The handler reads mem[64] back: x10 must be 77.
# ============================================================
    addi x1, x0, 64           # base address
    addi x2, x0, 77           # good data
    li   x5, 0x11111111       # poison data
    sw   x2, 0(x1)            # older: legal store, mem[64] = 77, must retire
    sw   x5, 2(x1)            # TRAP: misaligned word store, must not retire
    lw   x3, 0(x1)            # younger: must not write x3
    addi x4, x0, 99           # younger: must not write x4
    ebreak                    # younger: must NOT halt the run

    .org 0x100
handler:
    lw   x10, 0(x1)           # x10 = 77 if the faulting store did not leak
    ebreak