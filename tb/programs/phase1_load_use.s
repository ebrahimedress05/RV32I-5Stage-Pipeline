addi x2, x0, 64     # keep the address inside dmem (check dmem size)
addi x5, x0, 7
sw   x5, 0(x2)
lw   x1, 0(x2)
add  x3, x1, x1     # stall once -> 14
lw   x4, 0(x2)
sw   x4, 4(x2)      # store uses the loaded value as data -> must also stall
lw   x6, 4(x2)      # read it back -> 7
ebreak