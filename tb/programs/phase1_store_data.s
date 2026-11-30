addi x2, x0, 64
addi x5, x0, 7
addi x6, x5, 1      # x6 = 8
sw   x6, 0(x2)      # store data forwarded from EX/MEM
lw   x7, 0(x2)      # read back -> 8
ebreak