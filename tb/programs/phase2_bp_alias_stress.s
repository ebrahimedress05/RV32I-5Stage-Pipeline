# ============================================================
# phase2_bp_alias_stress.s — Forced BTB/BHT aliasing stress test
# Run:
#   make test PROGRAM=tb/programs/phase2_bp_alias_stress.s BP_ENTRIES=64
#   make test PROGRAM=tb/programs/phase2_bp_alias_stress.s BP_ENTRIES=4
#
# Branch b_a (0x10) and branch b_b (0x20) are separated by 16 bytes,
# so they map to distinct entries with BP_ENTRIES=64 (idx 4 vs 8)
# and collide on idx 0 with BP_ENTRIES=4, forcing BTB target thrashing
# on every loop iteration while remaining architecturally exact.
# Expected: x4 = 10, x28 = 0, x29 = 0.
# ============================================================
    addi x1, x0, 1          # 0x00: non-zero
    addi x2, x0, 10         # 0x04: limit = 10
    addi x3, x0, 0          # 0x08: i = 0
    addi x4, x0, 0          # 0x0c: acc = 0
loop:
    bne  x1, x0, tgt_a      # 0x10: always taken (idx=0 at E=4, idx=4 at E=64)
    addi x28, x0, 99        # 0x14: poison slot 1
    addi x29, x0, 99        # 0x18: poison slot 2
tgt_a:
    addi x3, x3, 1          # 0x1c: i++
    blt  x3, x2, loop       # 0x20: 9 T, 1 NT (idx=0 at E=4, idx=8 at E=64)
    addi x4, x3, 0          # 0x24: x4 = 10
    ebreak                  # 0x28
