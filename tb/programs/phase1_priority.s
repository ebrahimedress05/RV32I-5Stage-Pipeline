addi x1, x0, 5
addi x1, x0, 9
add  x2, x1, x1     # must use 9 -> 18 (wrong priority gives 10)
ebreak