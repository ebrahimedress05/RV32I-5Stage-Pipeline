# AI Usage Log: Phase 2 Dynamic Branch Predictor (2-Bit BHT + Tagged BTB) & CPI Benchmarking

**Tool:** Gemini (Google), chat interface
**Task:** Phase 2 — Parameterized 64-entry 2-bit BHT + tagged BTB implementation, pipeline integration (`IF`/`EX`/`core_top`), Static vs. Dynamic CPI benchmarking, waveform verification, and corner-case stress testing.

> **Note on format:** Entries 1–3 below are **abridged summaries** of the AI prompts and outputs (not verbatim transcripts as requested by `README.md`). Before final course submission, the owner of the branch should replace each summarized section with the exact original prompt/reply if required by the rubric.

---

## Entry 1: RTL Architecture & Pipeline Integration (`branch_predictor.sv`, `if_stage.sv`, `ex_stage.sv`, `core_top.sv`, `tb_core.sv`)

### Prompt Summary
Requested a parameterized SystemVerilog dynamic branch predictor (`rtl/branch_predictor.sv`) combining a 64-entry 2-bit saturating counter BHT (initialized to `01` Weakly Not-Taken) and a direct-mapped tagged BTB (valid bit, 24-bit full tag `pc[31:8]`, 32-bit target), along with a `BP_DYNAMIC` parameter to toggle between Static Always-Not-Taken and Dynamic prediction. Asked for integration into `if_stage.sv` (0-cycle predicted-taken redirect), `ex_stage.sv` (misprediction detection and `PC+4` recovery on false-taken predictions), `core_top.sv` (`!mem_stall` update gating), and `tb_core.sv` (`[PHASE2 BP STATS]` performance counters).

### AI Output Summary
- Provided `rtl/branch_predictor.sv` with combinational `IF` lookup (`pred_taken = btb_hit && bht[idx][1]`) and clocked `EX` update gated by `!mem_stall`.
- Propagated `pred_taken` and `pred_target` through `IF/ID` and `ID/EX` registers.
- Updated `ex_stage.sv` so `branch_mispred` fires only on outcome or target mismatch, driving `jump_taken_ex` and recovering to `branch_target` (when actually taken) or `pc + 4` (when actually not-taken).
- Added `[PHASE2 BP STATS]` reporting (`Cycles`, `Retired`, `CPI`, `Branches`, `Mispreds`, `MispredRate`) without modifying existing Phase 3 stats or `retire_log.txt`.

> **Verification & Correction Note:** During Static vs. Dynamic compilation with `-GBP_DYNAMIC=1`, Verilator `-Wall` flagged `%Warning-WIDTHTRUNC` because `BP_DYNAMIC` and `ENABLE_DYNAMIC` were declared as `parameter bit` (1-bit) while CLI overrides pass 32-bit integers. Fixed by changing both parameters to `parameter int` and using explicit `== 0` / `!= 0` comparisons, achieving a clean warning-free build.

---

## Entry 2: CPI Benchmark Suite & Waveform Verification

### Prompt Summary
Requested assembly benchmarks (`tb/programs/phase2_bp_loop.s`, `phase2_bp_nested.s`, `phase2_bp_alternating.s`) using only supported assembler instructions to compare Static Not-Taken vs. Dynamic 2-Bit + BTB CPI, plus GTKWave signal lists and timestamps to capture both 0-cycle hits and loop-exit misprediction recovery.

### AI Output Summary
- Generated 3 benchmarks covering steady loops (50 iterations), nested loops (6 × 8), and alternating branch patterns, and ran both modes against `sw/golden_model.py`.
- Guided GTKWave inspection of `if_pc`, `if_pred_taken`, `if_pred_target`, `idex_pc_q`, `ex_branch_taken`, `ex_branch_mispred`, `jump_taken_ex`, `bp_branch_count`, and `bp_mispred_count`.

### Verification Results
- All 4 benchmarks passed golden-model verification in both modes (`Results/phase2_bp_static_PASS.png`, `Results/phase2_bp_dynamic_PASS.png`):
  - `phase2_bp_loop.s`: Cycles dropped from **255** (CPI `1.66`, 98.0% mispred) to **161** (CPI `1.05`, 4.0% mispred).
  - `phase2_bp_nested.s`: Cycles dropped from **264** (CPI `1.58`, 87.0% mispred) to **188** (CPI `1.13`, 16.7% mispred).
  - `phase2_bp_alternating.s`: Cycles dropped from **196** (CPI `1.70`, 78.0% mispred) to **144** (CPI `1.25`, 26.0% mispred).
  - `sample_branch.s`: Cycles dropped from **52** (CPI `2.60`, 80.0% mispred) to **48** (CPI `2.40`, 40.0% mispred).
- Verified `WFs/Phase_2/bp_dynamic_hits.png` (`0–220 ns`) showing 0-cycle predicted-taken redirects (`0x14 -> 0x0C`) and `WFs/Phase_2/bp_dynamic_exit_recovery.png` (`1530–1625 ns`) showing 2-cycle flush and recovery to `0x18` (`ebreak`).

---

## Entry 3: Corner-Case Stress Testing & Full Regression

### Prompt Summary
Asked to verify that the predictor does not break any existing pipeline functionality or fail under hard corner cases beyond the basic CPI benchmarks.

### AI Output Summary & Verification
- Built and ran a stress test combining: (1) a tight 2-instruction loop (same branch in `IF` and `EX` simultaneously), (2) `lw` cache-miss stalls (`mem_stall`) + load-use stalls directly feeding a branch, (3) back-to-back branches with a wrong-path `jal` in the shadow, (4) signed vs. unsigned (`blt`/`bltu`) negative loops, and (5) forced BTB/BHT aliasing with `-GBP_ENTRIES=4`.
- Both 64-entry (`365 cycles`, 10 mispreds) and 4-entry aliased (`377 cycles`, 16 mispreds — exact `+12 cycles` for 6 extra mispredictions) passed `golden_model.py` (51 retirements). *(historical local temporary stress test during PR #9)*
- Reproducible aliasing stress test added later as `tb/programs/phase2_bp_alias_stress.s`: `E=64` dynamic runs in **45 cycles** (`3/20` = 15.0% mispreds) vs `E=4` aliased **77 cycles** (`19/20` = 95.0% mispreds, exact `+32 cycles` for `+16` extra mispreds), matching static Not-Taken (**77 cycles**, `19/20`).
- Current full regression across all 35 `.s` programs in `tb/programs/` (Phase 0, 1, 2, 3): **35/35 PASS** (was 22/22 at PR #9 time).
