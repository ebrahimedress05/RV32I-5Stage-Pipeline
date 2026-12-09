# AI Usage Log

**Tool used:** Claude (Anthropic), chat interface.
**Task:** Phase 2, branch execution and misprediction flush (static always-not-taken predictor).

---

## Entry 1: RTL implementation (`id_stage.sv`, `ex_stage.sv`)

- **Prompt:** Asked for the exact SystemVerilog additions for conditional branches.
  In `id_stage.sv`: decode opcode `7'b1100011`, set `is_branch` and
  `branch_funct3`, set `opa_sel = OP_A_PC` (pointing out that the default
  `OP_A_RS1` would make the EX target mux treat a branch as JALR), keep
  `reg_write` and all `mem_*` at 0, flag `illegal` for funct3 `3'b010`/`3'b011`,
  and avoid inferred latches under `-Wall`. In `ex_stage.sv`: a comparator that
  uses the forwarded operands `rs1_fwd`/`rs2_fwd` (not the raw ID/EX values),
  signed vs unsigned compares, target `PC + imm_b`,
  `jump_taken = is_jump || (is_branch && condition_met)`, and a (taken, target)
  redirect pair that a dynamic predictor can reuse.
- **AI Output:** A new decode case for branches and a comparator `case` on
  `branch_funct3` (BEQ, BNE, BLT and BGE signed, BLTU and BGEU unsigned). The
  branch target is selected by `ctrl.is_branch`, so it is correct even if
  `opa_sel` were wrong, and `jump_taken` includes the branch condition. The
  existing `jump_taken`/`jump_target` port names were kept, so `core_top.sv`
  needed no change and the JAL/JALR flush is reused.
- **Verification:**
  - The Verilator build with `-Wall` completed without printing warnings.
  - Before the change, `sample_branch.s` FAILED (7 RTL retirements vs 14 golden,
    because the branch was decoded as illegal and never taken). After the change
    it PASSES with 14 retirements, including the final `sw` of `0x0f`.
  - A regression over all 17 programs in `tb/programs/` (Phase 0, 1, 2, 3) passes
    against `sw/golden_model.py`, so no earlier phase regressed.
  - GTKWave (`dump.vcd`): `jump_taken_ex` pulses with `idex_pc_q = 0x14` and
    `jump_target_ex = 0x0C`; the PC redirects to `0x0C` on the next cycle; both
    `ifid_valid_q` and `idex_valid_q` drop to 0, and `idex_valid_q` stays low for
    2 cycles (the flush penalty). The wrong-path `sw` at `0x18` is squashed.
  - **Correction:** The AI first predicted `Retired=15` for `sample_branch.s`.
    The simulation reported `Retired=20`. I recounted by hand (3 setup + 5 loop
    iterations x 3 instructions + `sw` + `ebreak` = 20): the testbench also counts
    branches, which log nothing to the trace. The AI's number was wrong; the RTL
    was correct.

---

## Entry 2: Assembly test suite

- **Prompt:** Asked for four test programs: `phase2_branch_types.s` (all six branch
  types, taken and not taken, with -1 vs 1 to separate BLT from BLTU),
  `phase2_branch_fwd.s` (EX/MEM and MEM/WB forwarding, compare against `x0`),
  `phase2_branch_stall.s` (load-use stall before a branch), and
  `phase2_branch_flush.s` (taken branch with `sw`, `lw`, `ebreak` in its shadow).
  Constraints: the assembler (`sw/asm.py`) only supports the pseudo-instructions
  `nop`, `mv`, `li`, `j`, `jr`, `ret`, so no `beqz`/`bnez`/`bgt`/`ble`; every test
  ends with `ebreak`.
- **AI Output:** Four programs using explicit branch forms only. Taken-branch tests
  write a poison value (99) on the wrong path and increment it at the target;
  not-taken tests write a marker on the fall-through path. Forwarding tests are
  built so the stale register value gives the opposite branch decision. The stall
  tests include a dependent branch behind a cache-missing load and a load-use right
  after a redirect. The flush tests include a wrong-path always-taken branch,
  back-to-back redirects, a not-taken branch that must not flush, and a store in the
  shadow of a backward branch.
- **Verification:**
  - All four assembled without errors with `sw/asm.py`, and all PASS against
    `golden_model.py`: types (27 retirements), fwd (23), stall (20), flush (14).
  - I derived the expected retirement counts by hand from each program (counting
    register writes and stores, since branches log nothing) and they match the
    counts reported by `run_test.py`.
  - The 17-program regression still passes with the new tests included.
  - **Not done yet:** mutation checks (deliberately breaking signed compare, the
    ID/EX flush, or forwarding in the RTL to confirm the matching test fails).
    [Update this line if they are run.]

---

## Entry 3: Report sections 2.1 and 2.2, CPI math, extra benchmark

- **Prompt:** Asked for report sections 2.1 (design summary) and 2.2 (test table and
  CPI row), the exact math for the misprediction rate and the CPI impact model with
  a 2-cycle flush penalty using the `sample_branch.s` data (Base CPI 1.55, 4 of 5
  branches taken), and an additional loop-heavy benchmark with explicit total
  branch and taken counts.
- **AI Output:**
  - Report text covering decode, comparator, target selection, the flush mechanism
    and a cycle-by-cycle table.
  - Math: misprediction rate 4/5 = 80%; flush cycles 4 x 2 = 8; base cycles
    52 - 21 = 31, so Base CPI = 31/20 = 1.55; model
    CPI = 1 + C0/N + P x f_taken with fitted C0 = 3, giving 1 + 3/20 + 2(0.20) =
    1.55; perfect-prediction bound 1.15.
  - `phase2_benchmark_loop.s`: nested loops with 96 branches executed, 80 taken
    (83.3% static misprediction), 285 retired instructions, and a model-predicted
    448 cycles (CPI about 1.57).
- **Verification:**
  - The `sample_branch.s` inputs come from my own measured run (52 cycles, 21 cache
    stall cycles, 20 retired, CPI 2.60, Base CPI 1.55), and I recomputed each
    figure by hand.
  - The 2-cycle penalty was checked in GTKWave (ID/EX bubble for 2 cycles after
    `jump_taken_ex`), and the report's cycle table was compared against that
    waveform.
  - **Limitations:** C0 = 3 was fitted from the same `sample_branch.s` run, so the
    1.55 match is a calibration, not independent validation. The benchmark's branch
    and instruction counts were derived by hand from the program, and its cycle
    count and CPI are model estimates (marked "est." in the report); I did not
    simulate it. [Replace with measured values if it is run.]