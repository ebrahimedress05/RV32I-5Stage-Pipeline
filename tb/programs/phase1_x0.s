addi x1, x0, 10
addi x0, x1, 5      # write to x0 must be discarded
add  x2, x0, x1     # EX/MEM case -> 10 (bug gives 25)
addi x0, x1, 7
nop
add  x3, x0, x1     # MEM/WB case -> 10
ebreak