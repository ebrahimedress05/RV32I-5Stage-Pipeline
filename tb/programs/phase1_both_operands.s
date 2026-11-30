addi x1, x0, 5
add  x3, x1, x1     # Test A: both from EX/MEM -> 10

addi x2, x0, 7
addi x4, x0, 5
add  x6, x4, x2     # Test B: rs1 from EX/MEM, rs2 from MEM/WB -> 12

addi x7, x0, 1
addi x8, x0, 2
add  x9, x7, x10    # Test C: EX/MEM unrelated, MEM/WB matches -> 1 + x10
ebreak