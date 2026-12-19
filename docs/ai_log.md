# AI Usage Log (Verbatim): Phase 2 Branches + Flush

**Tool:** Claude (Anthropic), chat interface
**Task:** Phase 2, branch execution and misprediction flush (static always-not-taken predictor)

Each entry shows the prompt exactly as sent, followed by the AI's reply exactly as given.

---

## Entry 1: RTL implementation (`id_stage.sv`, `ex_stage.sv`)

### Prompt 1

````text
We are starting the Phase 2 execution of the RV32I 5-stage pipeline project (EECG341). I need you to write the exact SystemVerilog code additions for conditional branches based on the static always-not-taken predictor. Please provide the code for the following two files, avoiding the known pitfalls:

1. For `rtl/id_stage.sv` (Decode Stage):
- Add the decode case for the branch opcode `7'b1100011`.
- Set `is_branch = 1` and map `branch_funct3 = funct3`.
- **CRITICAL:** Set `opa_sel = OP_A_PC`. If you leave it as the default `OP_A_RS1`, the target mux in EX will wrongly interpret it as JALR (rs1 + imm).
- Keep `reg_write = 0` and all `mem_* = 0` so branches don't pollute the register file or memory trace.
- Flag `illegal = 1` for unused funct3 values `3'b010` and `3'b011`.
- Ensure all default assignments are present to avoid Verilator inferred latch errors (-Wall).

2. For `rtl/ex_stage.sv` (Execute Stage):
- Implement the branch comparator logic. **CRITICAL:** You must use the forwarded operands `rs1_fwd` and `rs2_fwd`, not the raw ID/EX register values!
- Carefully handle signed (BLT, BGE) vs unsigned (BLTU, BGEU) comparisons.
- Calculate the branch target as `PC + imm_b`. 
- Set `jump_taken = is_jump || (is_branch && condition_met)`. 
- Structure the redirect output so it includes both "taken" and the "target" address, making it future-proof for dynamic predictors later.

Please provide the specific code blocks I need to insert or replace in both `id_stage.sv` and `ex_stage.sv`.
````

### Reply 1

````markdown
Here are the two edits. `core_top.sv` needs no change: I kept the `jump_taken` / `jump_target` port names, so the existing flush wiring picks up branches automatically.

## 1. `rtl/id_stage.sv`

**Insert** this case inside `unique case (opcode)`, right after the JALR case and before the SYSTEM case:

```systemverilog
      7'b1100011: begin // Branches: BEQ/BNE/BLT/BGE/BLTU/BGEU
        if (funct3 == 3'b010 || funct3 == 3'b011) begin
          ctrl.illegal = 1'b1;           // unused funct3 encodings
        end else begin
          ctrl.is_branch     = 1'b1;
          ctrl.branch_funct3 = funct3;
          ctrl.opa_sel       = OP_A_PC;  // PC-relative; NOT the default OP_A_RS1
          ctrl.opb_sel       = OP_B_RS2; // ALU result unused for branches
          ctrl.alu_op        = ALU_ADD;
          imm                = imm_b;
          // reg_write, mem_read, mem_write stay 0 from ctrl = '0
        end
      end
```

**Replace** the `default` case, which only changes its comment:

```systemverilog
      default: begin
        ctrl.illegal = 1'b1;
      end
```

Latch safety: the `always_comb` already starts with `ctrl = '0; imm = 32'd0;`. That gives every field a default, so `reg_write`, `mem_*`, and the other control signals are 0 for branches without extra lines, and no latches are inferred.

Optional cleanup: the `imm_b_phase2_unused` block is now redundant. You can delete it, but it is harmless because `-Wno-UNUSEDSIGNAL` is set.

## 2. `rtl/ex_stage.sv`

**Replace** everything from the comment `// JAL target = PC + imm` down to (but not including) `endmodule` with:

```systemverilog
  // ---------------- Branch comparator (Phase 2) ----------------
  // Uses the FORWARDED operands, never the raw ID/EX values.
  logic        branch_cond;    // condition result (valid only if is_branch)
  logic        branch_taken;   // branch resolved taken
  logic [31:0] branch_target;  // PC + imm_b (decode puts imm_b on `imm`)

  always_comb begin
    unique case (ctrl.branch_funct3)
      3'b000:  branch_cond = (rs1_fwd == rs2_fwd);                    // BEQ
      3'b001:  branch_cond = (rs1_fwd != rs2_fwd);                    // BNE
      3'b100:  branch_cond = ($signed(rs1_fwd) <  $signed(rs2_fwd));  // BLT
      3'b101:  branch_cond = ($signed(rs1_fwd) >= $signed(rs2_fwd));  // BGE
      3'b110:  branch_cond = (rs1_fwd <  rs2_fwd);                    // BLTU
      3'b111:  branch_cond = (rs1_fwd >= rs2_fwd);                    // BGEU
      default: branch_cond = 1'b0;
    endcase
  end

  assign branch_taken  = ctrl.is_branch && branch_cond;
  assign branch_target = pc + imm;

  // ---------------- Redirect (taken + target pair) ----------------
  // JAL    target = PC + imm
  // JALR   target = (rs1 + imm) & ~1
  // Branch target = PC + imm_b, redirect only when taken
  always_comb begin
    jump_taken = ctrl.is_jump || branch_taken;

    if (ctrl.is_branch)                jump_target = branch_target;
    else if (ctrl.opa_sel == OP_A_RS1) jump_target = (rs1_fwd + imm) & ~32'd1;
    else                               jump_target = pc + imm;
  end
```

Also update the header comment of the file if you like (the "Phase 2: Add branch comparator" line no longer applies).

## Design notes

- **Target selection is double-safe.** The branch target is chosen by `ctrl.is_branch`, so it doesn't depend on `opa_sel`. If someone forgets `OP_A_PC` in decode, taken branches still go to the right place. Decode still sets `OP_A_PC`, as you asked, so the ALU operands stay consistent.
- **Bubbles can't fire.** A flushed or bubble instruction has `ctrl = '0`, so `is_branch = 0` and `branch_taken = 0`. Wrong-path branches in ID are squashed before reaching EX.
- **Future-proofing.** `(jump_taken, jump_target)` is already the redirect pair that `core_top` consumes. For a dynamic predictor later, `branch_taken` and `branch_target` are the resolved outcome. The predictor teammate would add predicted-taken and predicted-target inputs and change the redirect to fire on a mismatch, which is the only part that changes. If you want the names to say "redirect", rename `jump_taken`/`jump_target` to `redirect_*` in both `ex_stage` and `core_top` in one commit. It is purely cosmetic, so only do it if the team agrees.

## What to expect when you run it

```bash
make test PROGRAM=tb/programs/sample_branch.s
```

- Golden has 14 retirements. The diff should be empty and print **PASS**, with `mem[4]` stored as `0000000f`.
- Expect `Retired=15` in the stats line: 14 retirements plus the EBREAK. If you see `Retired` around 8 again, the branch isn't redirecting.
- Then run a regression of the other programs under `tb/programs/`, for example `phase1_*.s`, `phase0_basic.s`, `sample_hazards.s`, and the `phase3_*.s` files. None of them contain branches, so they should still pass. Any new failure points to a decode or `-Wall` problem from the edit.

If the build fails on `-Wall`, paste the warning here and I'll fix it. After that, the next step is writing the test programs from section 6 of the guide.
````

> **Correction note (added by the student, not part of the AI reply):** The reply above predicted `Retired=15` for `sample_branch.s`. The simulation reported `Retired=20`. The testbench counts every instruction that reaches write-back, including branches, which write nothing to the trace: 3 setup + 5 iterations x 3 (`add`, `addi`, `bne`) + 1 `sw` + 1 `ebreak` = 20. The AI acknowledged and corrected this in the next message. The RTL itself was correct; only the predicted count was wrong.

---

## Entry 2: Assembly test suite

### Prompt 2

````text
The RTL for ID and EX stages is implemented. Now, I need you to write the comprehensive assembly test files (`tb/programs/*.s`) to verify the branch logic and the flush mechanism. 

Please generate the code for the following test files. 
**CRITICAL CONSTRAINTS:** 
- The assembler only supports `nop`, `mv`, `li`, `j`, `jr`, and `ret`. Do NOT use pseudo-instructions like `beqz`, `bnez`, `bgt`, or `ble`. Write the explicit forms (e.g., `beq x1, x0, label`).
- End every test with an `ebreak` instruction.

1. `phase2_branch_types.s`: Test all 6 branch types (BEQ, BNE, BLT, BGE, BLTU, BGEU). Include both taken and not-taken scenarios. Make sure to test signed vs unsigned with a negative operand (e.g., -1 vs 1) to prove BLT and BLTU behave differently.
2. `phase2_branch_fwd.s`: Test EX/MEM forwarding (branch right after an `addi` it depends on) and MEM/WB forwarding (branch two instructions after its producer). Also include a test comparing against `x0`.
3. `phase2_branch_stall.s`: Test the load-use stall interacting with a redirect (an `lw` immediately followed by a dependent branch).
4. `phase2_branch_flush.s`: The shadow flush test. Write a taken branch immediately followed by an `sw`, an `lw`, and an `ebreak` in its shadow (the wrong-path). If the flush fails, the ebreak will trigger early or the store will pollute the trace.

Provide the raw assembly code for each of these 4 files.
````

### Reply 2

````markdown
Here are the four files. Each result register is written exactly once on the correct path, so a wrong decision shows up as a different line in the retirement trace. The checking is done by the golden diff; the expected values in the comments are for your own reading.

## 1. `tb/programs/phase2_branch_types.s`

```asm
# ============================================================
# phase2_branch_types.s - all 6 branch types, taken and not taken
# Run: make test PROGRAM=tb/programs/phase2_branch_types.s
#
# Operands (set up first, 3 nops so no forwarding is involved):
#   x1 = 5, x2 = 5 (equal to x1), x3 = 6
#   x4 = -1 (0xFFFFFFFF: -1 signed, max unsigned), x5 = 1
#
# TAKEN tests:     wrong path writes 99 into the result register,
#                  the target increments it -> result = 1
# NOT-TAKEN tests: the fall-through instruction writes 1
#                  (if the branch is wrongly taken it is skipped)
# Expected at the end: x6..x21 = 1, x22 = 3, x24 = 1
# ============================================================
    li   x1, 5
    li   x2, 5
    li   x3, 6
    li   x4, -1
    li   x5, 1
    nop
    nop
    nop

    # ---- BEQ ----
    beq  x1, x2, t01          # 5 == 5 -> TAKEN
    addi x6, x0, 99           # wrong path
t01:
    addi x6, x6, 1            # x6 = 1

    beq  x1, x3, t02          # 5 != 6 -> NOT taken
    addi x7, x0, 1            # x7 = 1
t02:

    # ---- BNE ----
    bne  x1, x3, t03          # 5 != 6 -> TAKEN
    addi x8, x0, 99
t03:
    addi x8, x8, 1            # x8 = 1

    bne  x1, x2, t04          # 5 == 5 -> NOT taken
    addi x9, x0, 1            # x9 = 1
t04:

    # ---- BLT (signed) ----
    blt  x4, x5, t05          # -1 < 1 signed -> TAKEN
    addi x10, x0, 99
t05:
    addi x10, x10, 1          # x10 = 1

    blt  x5, x4, t06          # 1 < -1 signed is false -> NOT taken
    addi x11, x0, 1           # x11 = 1
t06:

    blt  x1, x2, t07          # 5 < 5 is false (equal) -> NOT taken
    addi x12, x0, 1           # x12 = 1
t07:

    # ---- BGE (signed) ----
    bge  x5, x4, t08          # 1 >= -1 signed -> TAKEN
    addi x13, x0, 99
t08:
    addi x13, x13, 1          # x13 = 1

    bge  x4, x5, t09          # -1 >= 1 signed is false -> NOT taken
    addi x14, x0, 1           # x14 = 1
t09:

    bge  x1, x2, t10          # 5 >= 5 (equal) -> TAKEN
    addi x15, x0, 99
t10:
    addi x15, x15, 1          # x15 = 1

    # ---- BLTU (unsigned): same operands as BLT, opposite outcomes ----
    bltu x5, x4, t11          # 1 < 0xFFFFFFFF unsigned -> TAKEN (BLT was NOT)
    addi x16, x0, 99
t11:
    addi x16, x16, 1          # x16 = 1

    bltu x4, x5, t12          # 0xFFFFFFFF < 1 unsigned is false -> NOT taken (BLT was taken)
    addi x17, x0, 1           # x17 = 1
t12:

    bltu x1, x2, t13          # 5 < 5 is false (equal) -> NOT taken
    addi x18, x0, 1           # x18 = 1
t13:

    # ---- BGEU (unsigned): same operands as BGE, opposite outcomes ----
    bgeu x4, x5, t14          # 0xFFFFFFFF >= 1 unsigned -> TAKEN (BGE was NOT)
    addi x19, x0, 99
t14:
    addi x19, x19, 1          # x19 = 1

    bgeu x5, x4, t15          # 1 >= 0xFFFFFFFF is false -> NOT taken (BGE was taken)
    addi x20, x0, 1           # x20 = 1
t15:

    bgeu x1, x2, t16          # 5 >= 5 (equal) -> TAKEN
    addi x21, x0, 99
t16:
    addi x21, x21, 1          # x21 = 1

    # ---- Bonus: backward branch with a different type (BLT) ----
    li   x22, 0
    li   x23, 3
back_loop:
    addi x22, x22, 1
    blt  x22, x23, back_loop  # taken twice, falls through when x22 == 3
    addi x24, x0, 1           # x24 = 1 (fall-through reached once)

    ebreak
```

## 2. `tb/programs/phase2_branch_fwd.s`

```asm
# ============================================================
# phase2_branch_fwd.s - forwarding into the branch comparator
# Run: make test PROGRAM=tb/programs/phase2_branch_fwd.s
#
# Every test is built so that reading the STALE register value
# (no forwarding) gives the opposite branch decision.
# x2 = 7 is the reference value. Expected at the end:
#   x10 x12 x13 x14 x15 x16 x19 x21 x23 = 1, x11 = 1, x18 = 1
# ============================================================
    li   x2, 7
    nop
    nop
    nop

    # ---- A1: rs1 from EX/MEM (producer directly before the branch) ----
    addi x1, x0, 7            # producer (old x1 = 0)
    beq  x1, x2, a1_t         # 7 == 7 -> TAKEN (stale 0 would not take it)
    addi x10, x0, 99
a1_t:
    addi x10, x10, 1          # x10 = 1

    # ---- A2: rs2 from EX/MEM, NOT-taken case ----
    addi x3, x0, 7            # producer
    bne  x2, x3, a2_t         # 7 vs 7 -> NOT taken (stale 0 would take it)
    addi x11, x0, 1           # x11 = 1
a2_t:

    # ---- A3: rs1 from MEM/WB and rs2 from EX/MEM in the same branch ----
    addi x5, x0, 3            # older producer -> MEM/WB when branch is in EX
    addi x6, x0, 4            # newer producer -> EX/MEM
    blt  x5, x6, a3_t         # 3 < 4 -> TAKEN (stale 0 < 0 is false)
    addi x12, x0, 99
a3_t:
    addi x12, x12, 1          # x12 = 1

    # ---- B1: rs1 from MEM/WB (branch two instructions after producer) ----
    addi x7, x0, 7
    nop
    beq  x7, x2, b1_t         # 7 == 7 -> TAKEN
    addi x13, x0, 99
b1_t:
    addi x13, x13, 1          # x13 = 1

    # ---- B2: rs2 from MEM/WB ----
    addi x8, x0, 20
    nop
    blt  x2, x8, b2_t         # 7 < 20 -> TAKEN (stale 0: 7 < 0 is false)
    addi x14, x0, 99
b2_t:
    addi x14, x14, 1          # x14 = 1

    # ---- C: register-file WB->ID bypass (branch three after producer) ----
    addi x9, x0, 7
    nop
    nop
    beq  x9, x2, c1_t         # 7 == 7 -> TAKEN
    addi x15, x0, 99
c1_t:
    addi x15, x15, 1          # x15 = 1

    # ---- D: comparisons against x0 ----
    beq  x0, x0, d1_t         # always TAKEN
    addi x16, x0, 99
d1_t:
    addi x16, x16, 1          # x16 = 1

    addi x17, x0, 5           # producer
    beq  x17, x0, d2_t        # 5 vs 0 -> NOT taken (stale 0 would take it)
    addi x18, x0, 1           # x18 = 1
d2_t:

    addi x0, x0, 5            # write to x0 must be discarded, never forwarded
    beq  x0, x25, d3_t        # x0 reads 0, x25 was never written (0) -> TAKEN
    addi x19, x0, 99
d3_t:
    addi x19, x19, 1          # x19 = 1

    addi x20, x0, 1           # producer
    bne  x20, x0, d4_t        # 1 != 0 -> TAKEN
    addi x21, x0, 99
d4_t:
    addi x21, x21, 1          # x21 = 1

    # ---- E: EX/MEM must beat MEM/WB when both write the same register ----
    addi x22, x0, 1           # older write -> MEM/WB
    addi x22, x0, 7           # newer write -> EX/MEM (x22 = 7)
    beq  x22, x2, e1_t        # must see 7 -> TAKEN (wrong priority sees 1)
    addi x23, x0, 99
e1_t:
    addi x23, x23, 1          # x23 = 1

    ebreak
```

## 3. `tb/programs/phase2_branch_stall.s`

```asm
# ============================================================
# phase2_branch_stall.s - load-use stall and cache-miss stall
#                         interacting with branch redirects
# Run: make test PROGRAM=tb/programs/phase2_branch_stall.s
#
# mem[64] = 7, mem[68] = 9 (same 16B cache block, set 4).
# Blocks at 128 (set 8) and 192 (set 12) are cold -> cache misses.
# Expected at the end: x10 x12 x14 x17 x20 = 1, x11 = 1, x13 = 0
# ============================================================
    addi x2, x0, 64           # base address
    addi x5, x0, 7
    addi x6, x0, 9
    sw   x5, 0(x2)            # mem[64] = 7  (cold write miss)
    sw   x6, 4(x2)            # mem[68] = 9  (hit)
    nop
    nop
    nop

    # ---- S1: lw immediately followed by a dependent branch (rs1), TAKEN ----
    lw   x1, 0(x2)            # x1 = 7
    beq  x1, x5, s1_t         # load-use stall, then forward: 7 == 7 -> TAKEN
    addi x10, x0, 99
s1_t:
    addi x10, x10, 1          # x10 = 1

    # ---- S2: dependent branch on rs2, NOT taken ----
    lw   x3, 0(x2)            # x3 = 7
    bne  x5, x3, s2_t         # 7 vs 7 -> NOT taken
    addi x11, x0, 1           # x11 = 1
s2_t:

    # ---- S3: loaded value is nonzero, compared against x0, TAKEN ----
    lw   x4, 4(x2)            # x4 = 9
    bne  x4, x0, s3_t         # 9 != 0 -> TAKEN (stale 0 would not take it)
    addi x12, x0, 99
s3_t:
    addi x12, x12, 1          # x12 = 1

    # ---- S4: load-use hazard right after a redirect ----
    beq  x0, x0, s4_t         # TAKEN
    addi x13, x0, 99          # wrong path (x13 must stay 0)
s4_t:
    lw   x7, 0(x2)            # first real instruction after the flush
    beq  x7, x5, s4_u         # load-use right after redirect: 7 == 7 -> TAKEN
    addi x14, x0, 99
s4_u:
    addi x14, x14, 1          # x14 = 1

    # ---- S5: independent taken branch behind a load that MISSES ----
    # The redirect must be held until the miss stall ends.
    addi x15, x0, 128         # cold cache block
    lw   x16, 0(x15)          # miss: pipeline stalls ~20 cycles, x16 = 0
    beq  x5, x5, s5_t         # TAKEN, independent of the load
    addi x17, x0, 99
s5_t:
    addi x17, x17, 1          # x17 = 1

    # ---- S6: dependent branch behind a load that MISSES ----
    addi x18, x0, 192         # another cold block
    addi x19, x0, 55          # stale value that must NOT be used
    lw   x19, 0(x18)          # miss, x19 = 0
    beq  x19, x0, s6_t        # 0 == 0 -> TAKEN (stale 55 would not take it)
    addi x20, x0, 99
s6_t:
    addi x20, x20, 1          # x20 = 1

    ebreak
```

## 4. `tb/programs/phase2_branch_flush.s`

```asm
# ============================================================
# phase2_branch_flush.s - wrong-path (shadow) flush tests
# Run: make test PROGRAM=tb/programs/phase2_branch_flush.s
#
# Pipeline view: when a branch is in EX, the instruction in ID
# (branch+4) and the one in IF (branch+8) are the shadow. They
# must never retire, never write memory, never halt the run.
# Expected at the end: x10 = 1, x11 = 3, x12 = 1, x13 = 1,
#   x14 = 2, x15 = 3, x16 = 2, x4 = 0, mem[72] = 2,
#   and NO store of 77 to mem[64].
# ============================================================
    addi x1, x0, 5
    addi x2, x0, 64           # base address
    addi x3, x0, 77           # distinctive store data
    nop
    nop
    nop

    # ---- F1: sw, lw, ebreak in the shadow of a taken branch ----
    beq  x1, x1, f1_t         # always TAKEN
    sw   x3, 0(x2)            # SHADOW: must not store 77 to mem[64]
    lw   x4, 0(x2)            # SHADOW: must not write x4
    ebreak                    # SHADOW: must not halt the run
f1_t:
    addi x10, x0, 1           # x10 = 1 (redirect landed on the right target)

    # ---- F2: a wrong-path branch must never redirect the PC ----
    bne  x1, x0, f2_t         # TAKEN (5 != 0)
    beq  x0, x0, f2_w         # SHADOW: always-taken wrong-path branch
    addi x11, x0, 99          # SHADOW
f2_w:
    addi x11, x0, 88          # only reachable via the wrong-path branch
f2_t:
    addi x11, x0, 3           # x11 = 3

    # ---- F3: back-to-back taken branches (target is another taken branch) ----
    beq  x1, x1, f3_a         # TAKEN
    addi x12, x0, 99          # SHADOW
f3_a:
    beq  x1, x1, f3_b         # TAKEN again, right at the target
    addi x12, x0, 98          # SHADOW
f3_b:
    addi x12, x12, 1          # x12 = 1

    # ---- F4: a NOT-taken branch must not flush anything ----
    bne  x1, x1, f4_t         # never taken
    addi x13, x0, 1           # must execute: x13 = 1
    addi x14, x0, 2           # must execute: x14 = 2
f4_t:
    addi x15, x0, 3           # x15 = 3

    # ---- F5: store in the shadow of a BACKWARD taken branch ----
    addi x16, x0, 0
    addi x17, x0, 2
f5_loop:
    addi x16, x16, 1
    bne  x16, x17, f5_loop    # taken once (x16 = 1), falls through at x16 = 2
    sw   x16, 8(x2)           # must execute exactly ONCE with x16 = 2;
                              # a leaked shadow copy would store 1 first
    ebreak
```

## How to run

```bash
for t in types fwd stall flush; do
  make test PROGRAM=tb/programs/phase2_branch_$t.s 2>&1 | grep -E "^(PASS|FAIL)"
done
```

## Notes

- **In `flush`, the `ebreak` is a third line of defense.** With the 2-cycle flush, only `sw` (in ID) and `lw` (in IF) are actually squashed, and the `ebreak` is never fetched. If the flush were one stage short, the `sw` would retire. If it were a cycle late, the `ebreak` would be reached.
- **`stall` tests S5 and S6 are the most likely to expose a real bug.** They combine a redirect with a 21-cycle cache-miss freeze, which is the least-tested interaction in the design. If one fails, paste the diff and I'll trace it with you.
- **All four programs finish well inside the default `MAX_CYCLES` of 1000.** `stall` is the longest, because of its three cold misses.
````

---

## Entry 3: Regression and waveform capture

### Prompt 3

````text
I need your help to execute Steps 1 and 2 locally on my machine. Since I am a bit unsure how to run these, 

1. **For the Regression (Step 1):** Provide the exact bash loop command I should paste into my terminal to run `make test` over every `.s` file in `tb/programs/` (Phase 0, Phase 1, Phase 3, and sample_branch.s) to ensure there are no regressions.
2. **For the Waveform Capture (Step 2):** Provide step-by-step instructions on:
   - How to ensure the trace file (.vcd or .fst) is generated when I run `sample_branch.s`.
   - How to open it in GTKWave and exactly which hierarchical paths/signals I need to add to the viewer to show the PC redirect, `jump_taken`, `jump_target`, and the bubbles in the IF/ID and ID/EX registers.
   - How to identify the exact clock cycle to screenshot for my report.
````

### Reply 3

````markdown
## Step 1: Regression over every program

Paste this at the repo root. It runs every `.s` file, prints one line per program, and counts failures:

```bash
pass=0; fail=0
for f in tb/programs/*.s; do
  name=$(basename "$f" .s)
  if make -s test PROGRAM="$f" > "/tmp/reg_$name.log" 2>&1; then
    echo "PASS  $f"; pass=$((pass+1))
  else
    echo "FAIL  $f   (log: /tmp/reg_$name.log)"; fail=$((fail+1))
  fi
done
echo "---- $pass passed, $fail failed ----"
```

- **Expected result:** every line says PASS. Among the files I've seen there are 17 `.s` programs (hazards, branch, phase0, 7 × phase1, 3 × phase3, 4 × phase2), so you should see `17 passed, 0 failed`. Your count may differ if teammates added files.
- **How it decides:** `make` exits non-zero when `run_test.py` reports a FAIL, so the `if` catches mismatches. A build error also lands in the FAIL branch.
- **If something fails**, read its log: `cat /tmp/reg_<name>.log`. To find out whether your branch edit caused it, check the old RTL:

  ```bash
  git stash                                   # shelves your id_stage/ex_stage edits
  make test PROGRAM=tb/programs/<name>.s      # does it fail on the original RTL too?
  git stash pop                               # bring your edits back
  ```

  If it fails on the original RTL as well, it's not your regression. Tell your team.
- **Side effect:** the loop overwrites `dump.vcd` with the last program's waveform. Re-run `sample_branch.s` alone before Step 2.

## Step 2: Waveform capture

### 2.1 Generate the trace

You don't need to change anything. `tb_core.sv` already calls `$dumpfile("dump.vcd")` and `$dumpvars(0, tb_core)`, and the Makefile builds with `--trace`.

```bash
make test PROGRAM=tb/programs/sample_branch.s
ls -l dump.vcd          # must exist, in the repo root
```

It's a `.vcd`, so no FST flag is needed. It is already in `.gitignore`.

### 2.2 Open it and add signals

```bash
gtkwave dump.vcd &
```

(On Windows 11 this uses WSLg. If you get `cannot open display`, use the fix from the README.)

In GTKWave:

1. In the **SST** panel (top-left), click `tb_core`, then expand it and click **`dut`**. The `dut` module is `core_top`.
2. In the signal list below it, select the signals in the table below (Ctrl+click for several) and press **Append**.
3. Multi-bit signals show in hex by default. Right-click a trace, then Data Format, to change it.

Add these under `tb_core.dut`, plus the clock from `tb_core`, in this order:

| Signal | Why it's in the screenshot |
| :--- | :--- |
| `tb_core.clk` | Cycle reference |
| `dut.if_pc` | The PC being fetched. Shows the redirect. |
| `dut.jump_taken_ex` | The redirect flag, high for one cycle |
| `dut.jump_target_ex` | Target address (`0x0000000c` for this program) |
| `dut.ifid_valid_q` | IF/ID bubble indicator |
| `dut.ifid_pc_q` | PC currently in ID |
| `dut.idex_valid_q` | ID/EX bubble indicator |
| `dut.idex_pc_q` | PC currently in EX. The branch shows as `0x14`. |

Optionally also add `ifid_instr_q` (it shows `00000013`, a NOP, during the bubble) and, under `dut.ex_stage_inst`, `branch_cond`.

If you use **WaveTrace** instead (free for 8 signals), the eight above are the exact set, with `clk` counted.

Click **Zoom Fit** to see the whole run. The loop will show four redirect pulses.

### 2.3 Find the cycle to screenshot

Pick the **first** pulse of `jump_taken_ex`.

1. Zoom into the first rising edge of `jump_taken_ex` and click on that high cycle.
2. Confirm in the value column: `idex_pc_q = 00000014` (the `bne`) and `jump_target_ex = 0000000c`.
3. Roughly, this should be near **85 ns**, about 7 cycles after reset. If you're a cycle or two off, trust the signals, not the time.

Call that cycle **t** and capture t−1 to t+3 (5 cycles). The signal values you should see:

| Cycle | `if_pc` | `ifid_pc_q` (valid) | `idex_pc_q` (valid) | `jump_taken_ex` |
| :---: | :---: | :---: | :---: | :---: |
| t−1 | 0x18 | 0x14 (1) | 0x10 (1) | 0 |
| **t** | 0x1c | 0x18 (1) | **0x14 (1)** | **1** |
| t+1 | **0x0c** | 0 (**0**) | 0 (**0**) | 0 |
| t+2 | 0x10 | 0x0c (1) | 0 (**0**) | 0 |
| t+3 | 0x14 | 0x10 (1) | 0x0c (1) | 0 |

How to read this for the report:

- **Cycle t:** the `bne` is in EX and `jump_taken_ex` is high. The `sw` (0x18) and `ebreak` (0x1c) are in the shadow, and both are wrong-path.
- **Cycle t+1:** the PC jumps back to `0x0c`, and both pipeline registers show bubbles, so the shadow instructions were squashed.
- **Cycles t+1 and t+2:** `idex_valid_q` is low for two cycles, which is the **2-cycle penalty**.
- **Cycle t+3:** the redirected instruction `0x0c` finally reaches EX.

Take the screenshot with **Win+Shift+S** on Windows. Annotate it with the cycle labels (t−1 through t+3) and a caption such as "Taken `bne` at PC 0x14 redirects to 0x0c; ID/EX holds bubbles for 2 cycles". That annotated image is the evidence for section 2.2 of the report.

### 2.4 Save the signal setup

In GTKWave press **Ctrl+S** (Write Save File) and save as `docs/branch_flush.gtkw`. After you rerun the simulation, reopen with:

```bash
gtkwave dump.vcd docs/branch_flush.gtkw &
```

Or press **Ctrl+Shift+R** (Reload Waveform) inside the open window.

Send me the numbers or a screenshot if the cycle table doesn't match what you see, and I'll help you work out why.
````
---

# AI Usage Log: Phase 2 Dynamic Branch Predictor (2-Bit BHT + Tagged BTB)

See [`docs/ai_log_bp.md`](./ai_log_bp.md) for the complete Phase 2 dynamic branch predictor, CPI benchmarking, waveform verification, and stress-testing AI usage log.
