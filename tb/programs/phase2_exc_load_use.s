# ============================================================
# phase2_exc_load_use.s - trap right after a load-use stall, and a
# fault inside the handler itself
# Run: make test PROGRAM=tb/programs/phase2_exc_load_use.s
#
# Part 1: lw x3 / add x4,x3,x3 forces a load-use stall; an ecall follows
#         immediately. The load and the add must retire, the ecall must not.
# Part 2: the handler's first run does a misaligned load (a fault INSIDE
#         the handler). It traps again; the second run takes a clean path.
# Resume: "jal x31, p" puts the ecall's address in x31; handler returns
#         to x31 + 4.
# ============================================================
    addi x1, x0, 64
    addi x2, x0, 21
    sw   x2, 0(x1)            # mem[64] = 21

    jal  x31, p1
p1: lw   x3, 0(x1)            # x3 = 21 (retires)
    add  x4, x3, x3           # load-use stall; x4 = 42 (retires)
    ecall                     # TRAP right after the stall
    addi x21, x0, 1           # resume point: x21 = 1
    ebreak

    .org 0x100
handler:
    addi x30, x30, 1
    addi x29, x31, 12         # save the return address first
    addi x9, x0, 1
    bne  x30, x9, done
    lw   x8, 1(x0)            # fault inside the handler (1st entry only)
done:
    jalr x0, x29, 0