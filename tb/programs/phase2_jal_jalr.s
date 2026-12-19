# ============================================================
# phase2_jal_jalr.s - JAL / JALR coverage through the shared
#                     jump_taken / jump_target logic
# Run: make test PROGRAM=tb/programs/phase2_jal_jalr.s
#
# A  : standard jal (call) and jalr (ret)
# B  : jalr with an ODD target: (rs1 + imm) & ~1 must clear the LSB
#      B1 imm = 1, B2 odd rs1 forwarded from EX/MEM, B3 odd rs1 from MEM/WB
# C  : a jal and a jalr in the shadow of a taken branch (both slots,
#      both orders): they must not execute, write a link or redirect
# D  : a branch that consumes a link value (PC+4) written by a jump
#
# Wrong-path writes go to x20/x21/x23/x24 (link registers of shadow
# jumps) and x28, so none of them may appear in the trace.
# Expected at the end: x10 x11 x12 x13 x14 x16 x22 x25 x26 x27 = 1
# ============================================================
    addi x3, x0, 5            # always-equal operand for the shadow tests
    nop
    nop
    nop

    # ---- A: standard jal (call) and jalr (ret) ----
    jal  x1, fn_a             # x1 = address of the 'addi x10' below
    addi x10, x10, 1          # return point: runs ONCE, after the return -> x10 = 1
    j    end_a                # skip the function body
fn_a:
    addi x11, x0, 1           # function body -> x11 = 1
    ret                       # jalr x0, x1, 0 -> back to the 'addi x10' above
    addi x28, x0, 99          # SHADOW of ret (must not execute)
    addi x28, x0, 98          # SHADOW of ret
end_a:

    # ---- B1: jalr with imm = 1 -> odd target, LSB must be masked ----
    jal  x1, fn_b1
    addi x12, x12, 1          # return point -> x12 = 1
    j    end_b1
fn_b1:
    addi x13, x0, 1           # x13 = 1
    jalr x0, x1, 1            # (x1 + 1) & ~1 must equal x1
    addi x28, x0, 99          # SHADOW
    addi x28, x0, 98          # SHADOW
end_b1:

    # ---- B2: odd rs1 forwarded from EX/MEM into the jalr ----
    jal  x1, fn_b2
    addi x14, x14, 1          # return point -> x14 = 1
    j    end_b2
fn_b2:
    addi x15, x1, 1           # x15 = x1 + 1 (odd)
    jalr x0, x15, 0           # target = x15 & ~1 = x1
    addi x28, x0, 99          # SHADOW
    addi x28, x0, 98          # SHADOW
end_b2:

    # ---- B3: odd rs1 forwarded from MEM/WB into the jalr ----
    jal  x1, fn_b3
    addi x16, x16, 1          # return point -> x16 = 1
    j    end_b3
fn_b3:
    addi x17, x1, 1           # odd copy of the return address
    nop                       # one instruction between producer and jalr
    jalr x0, x17, 0           # target = x17 & ~1 = x1
    addi x28, x0, 99          # SHADOW
    addi x28, x0, 98          # SHADOW
end_b3:

    # ---- C1: shadow = [jal in ID slot, jalr in IF slot] ----
    beq  x3, x3, c1_t         # TAKEN
    jal  x20, bad             # SHADOW slot 1: must not write x20 or redirect
    jalr x21, x0, 0           # SHADOW slot 2: must not write x21 or jump to PC 0
c1_t:
    addi x22, x0, 1           # x22 = 1

    # ---- C2: shadow = [jalr in ID slot, jal in IF slot] ----
    beq  x3, x3, c2_t         # TAKEN
    jalr x23, x0, 0           # SHADOW slot 1
    jal  x24, bad             # SHADOW slot 2
c2_t:
    addi x25, x0, 1           # x25 = 1

    # ---- D1: a branch consumes the link value written by a jal ----
    jal  x6, d_a              # x6 = address of d_a (target is the next instruction)
d_a:
    addi x6, x6, 8            # x6 = addr(d_a) + 8 = the link the jal below produces
    jal  x5, d_t              # x5 = (PC of this jal) + 4 = addr(d_a) + 8
    addi x28, x0, 99          # SHADOW
    addi x28, x0, 98          # SHADOW
d_t:
    beq  x5, x6, d_ok         # first instruction at the target reads the link -> TAKEN
    addi x26, x0, 99          # SHADOW slot 1
    addi x28, x0, 97          # SHADOW slot 2
d_ok:
    addi x26, x26, 1          # x26 = 1

    # ---- D2: a branch consumes the link value written by a jalr ----
    jal  x1, fn_d             # x1 = address of the 'beq' below
    beq  x7, x8, d2_ok        # first instruction after the return reads x7 -> TAKEN
    addi x27, x0, 99          # SHADOW slot 1
    addi x28, x0, 97          # SHADOW slot 2
d2_ok:
    addi x27, x27, 1          # x27 = 1
    j    end_d2               # skip the function body
fn_d:
    jal  x8, fn_d2            # x8 = address of fn_d2 (target is the next instruction)
fn_d2:
    addi x8, x8, 8            # x8 = addr(fn_d2) + 8 = the link the jalr below produces
    jalr x7, x1, 0            # return to the caller, x7 = (PC of this jalr) + 4
    addi x28, x0, 99          # SHADOW
    addi x28, x0, 98          # SHADOW
end_d2:

    ebreak
bad:
    addi x28, x0, 77          # only reachable if a shadow jump leaked
    ebreak