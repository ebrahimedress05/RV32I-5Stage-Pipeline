addi x4, x0, 100
nop
nop
nop
addi x1, x0, 5
addi x2, x0, 6
add  x3, x1, x4     # x1 from MEM/WB -> 105
add  x5, x2, x1     # x2 from MEM/WB, x1 via regfile bypass -> 11
ebreak