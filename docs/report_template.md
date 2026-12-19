# RV32I Pipelined Processor — Final Project Report

---

## Cover Page

* **Course:** [EECG341] Advanced Processor Architecture (Cairo University — Faculty of Engineering - EECE Department)
* **Project:** 5-Stage Pipelined RV32I Processor
* **Group Name:** `TODO(owner): Insert Group Name`
* **Demo Video Link:** `TODO(owner): Insert Google Drive / Unlisted YouTube Link — Ensure View Access Is Enabled`

### Group Members & Contributions

| # | Full Name | Student ID | Primary Contribution(s) |
| :---: | :--- | :--- | :--- |
| 1 | `TODO(owner)` | | |
| 2 | `TODO(owner)` | | |
| 3 | `TODO(owner)` | | |
| 4 | `TODO(owner)` | | |
| 5 | `TODO(owner)` | | |
| 6 | `TODO(owner)` | | |

---

## 0. Phase 0: Baseline Hazard-Free Datapath Verification

### 0.1 Test Program Design (`tb/programs/phase0_basic.s`)
* `TODO(owner): Summarize instruction mix and hazard-free spacing design rationale in your own words.`
* **Verified baseline run** (`make test PROGRAM=tb/programs/phase0_basic.s`, `main` @ `09bf915`, default `BP_DYNAMIC=1 TLB_ENABLE=1`): `EBREAK` at `PC=0x00000080` after **62 cycles**, 33 retired instructions (20 logged retirements in `retire_log.txt`), `CPI=1.88 (Base=1.09)`, `TLB: Hits=5 Misses=1 (83.3%, StallCycles=5)`, `Cache: Hits=5 Misses=1 (83.3%, StallCycles=21, DeltaCPI=+0.64)` — **PASS**.

### 0.2 Verification Results & Waveforms
* `make test PROGRAM=tb/programs/phase0_basic.s` → **PASS** (20 logged retirements match `sw/golden_model.py`).
* Waveform screenshot: `TODO(owner): Capture and link Phase 0 IF → ID → EX → MEM → WB waveform screenshot.`

### 0.3 Explicit AI Usage (Phase 0)
* `TODO(owner): Fill in Phase 0 AI usage (tool, verbatim prompt/output or reference to docs/ai_log.md, verification & corrections).`

---

## 1. Phase 1: Pipeline Hazards, Forwarding & Load-Use Stalling

### 1.1 Design Summary
* **`rtl/hazard_unit.sv`:** Independent per-operand forwarding (`fwd_a_sel`, `fwd_b_sel`) with `EX/MEM` (`2'b01`) prioritized over `MEM/WB` (`2'b10`), `x0` writes suppressed (`rd_addr != 5'd0`), and 1-cycle load-use stall (`stall_if = stall_id = bubble_ex = 1` when `idex_mem_read && idex_rd_addr != 0 && (idex_rd_addr == id_rs1_addr || idex_rd_addr == id_rs2_addr)`).
* **`rtl/regfile.sv`:** Combinational WB-to-ID write-first bypass handles the 3-cycle hazard.
* **`rtl/id_stage.sv` & `sw/golden_model.py`:** Added full 7-bit `funct7` validation for `slli`/`srli`/`srai` and `sb`/`sh` subword store masking (PR #13).

### 1.2 Verification Testbenches & Test Cases
All runs measured on `main` @ `09bf915` via `make test PROGRAM=tb/programs/<file> MAX_CYCLES=2000` (default `BP_DYNAMIC=1, BP_ENTRIES=64, CACHE_ASSOC=1, TLB_ENABLE=1, TLB_ENTRIES=8, TLB_PAGE_BITS=12`):

| Test File (`.s`) | Target Hazard / Scenario | Cycles | Retired (Logged) | Status |
| :--- | :--- | :---: | :---: | :---: |
| `tb/programs/sample_hazards.s` | Baseline RAW + load-use | 38 | 8 (7) | PASS |
| `tb/programs/phase1_fwd_exmem.s` | EX/MEM forwarding | 8 | 5 (4) | PASS |
| `tb/programs/phase1_fwd_memwb.s` | MEM/WB forwarding | 12 | 9 (5) | PASS |
| `tb/programs/phase1_both_operands.s` | Both rs1 & rs2 forwarded simultaneously | 12 | 9 (8) | PASS |
| `tb/programs/phase1_priority.s` | EX/MEM priority over MEM/WB | 7 | 4 (3) | PASS |
| `tb/programs/phase1_load_use.s` | Load-use 1-cycle stall + forward | 40 | 9 (8) | PASS |
| `tb/programs/phase1_store_data.s` | Store-data forwarding | 35 | 6 (5) | PASS |
| `tb/programs/phase1_x0.s` | Writes to `x0` ignored / never forwarded | 10 | 7 (3) | PASS |
| `tb/programs/phase1_store_subword_mask.s` | `sb`/`sh` with upper bits set (`0xDEADBEEF`) | 44 | 15 (14) | PASS |

* **Waveforms:** `WFs/Phase_1/Phase_1_{both_operands,fwd_exmem,fwd_memwb,load_use,priority}.png`.
* **PASS screenshots:** `Results/Sample_HazardsDothex_PASS.png`, `Results/phase1_*_PASS.png`.

### 1.3 Explicit AI Usage (Phase 1)
* `TODO(owner): Summarize Phase 1 AI usage or link exact entries in docs/ai_log.md.`

---

## 2. Phase 2: Exceptions & Branch Prediction

### 2.1 Design Summary
* **Exceptions (`rtl/core_top.sv`, `rtl/ex_stage.sv`, PR #10):**
  * Detects `illegal` (cause `2`, including reserved `slli`/`srli`/`srai` `funct7` after PR #13) and `ecall` (cause `11`) in ID and carries the 4-bit cause tag `idex_exc_cause_q` through `ID/EX`.
  * Detects misaligned load (cause `4`) and store (cause `6`) effective addresses in EX (`ex_misaligned`) before reaching the cache in MEM.
  * Detects misaligned jump/branch fetch targets (cause `0`) as `fetch_misaligned_ex` using the **actual taken** `is_jump`/`ex_branch_taken` target (not `jump_taken_ex`), preventing the BTB from learning misaligned branch targets and skipping traps on repeated execution.
  * `trap_ex` squashes the faulting instruction in `EX/MEM` (no regfile/memory write); `fetch_misaligned_ex` lets the jump/branch itself retire to match `sw/golden_model.py`. Both flush `IF/ID` and `ID/EX`, redirect to `TRAP_VECTOR` (default `0x100`, configurable via `Makefile`), and save `mepc_q`/`mcause_q` **once** under `!mem_stall`.
  * `bp_update_en` is gated by `!trap_ex && !fetch_misaligned_ex && !mem_stall`.
  * Simulation-only assertions (`ifndef SYNTHESIS`) check legal `mcause_q`, `mepc_q` alignment, and no back-to-back trap (`!(trap_ex || fetch_misaligned_ex)`).
* **Branch Predictor (`rtl/branch_predictor.sv`, PR #9):** Parameterized 64-entry 2-bit saturating counter BHT (init `01` WNT) + 64-entry direct-mapped tagged BTB (valid + 24-bit tag `pc[31:8]` for default `ENTRIES=64` + 32-bit target), with compile-time `BP_DYNAMIC` toggle (`1` Dynamic / `0` Static). `IF` predicts taken with 0-cycle penalty on `btb_hit && bht[idx][1]`; `EX` flags `branch_mispred` on outcome/target mismatch, triggers a 2-cycle flush, and recovers to `branch_target` or `PC+4`. All BHT/BTB updates and counters are gated by `!mem_stall`.

### 2.2 Verification Testbenches, Test Cases & CPI Comparison

**Branch & BP Tests** (measured via `make test PROGRAM=tb/programs/<file> MAX_CYCLES=2000`):

| Test File (`.s`) | Target Scenario | Status |
| :--- | :--- | :---: |
| `tb/programs/sample_branch.s` | Loop branch (`BNE`), `mem[4] == 15` (14 logged retirements) | PASS |
| `tb/programs/phase2_bp_loop.s` | 50-iteration steady loop (`BNE`) (103 logged retirements) | PASS |
| `tb/programs/phase2_bp_nested.s` | Nested loops (`6×8`, `BLT`) (112 logged retirements) | PASS |
| `tb/programs/phase2_bp_alternating.s` | Alternating branch (`T/NT`) + loop (64 logged retirements) | PASS |
| `tb/programs/phase2_bp_alias_stress.s` | Forced BTB/BHT aliasing (`0x10` vs `0x20`, `E=4` vs `E=64`, 15 logged retirements) | PASS |
| `tb/programs/phase2_branch_{edge,flush,fwd,stall,types}.s` & `phase2_jal_jalr.s` | All 6 branch types, edge comparisons, forwarding, stalls, `jal`/`jalr`, 2-slot shadow poisons | PASS |

**Exception Tests** (measured via `make test PROGRAM=tb/programs/<file> MAX_CYCLES=2000`, `main` @ `09bf915`):

| Test File (`.s`) | Target Scenario | Observed `TRAP:` (`mepc`, `mcause`) | Cycles | Logged Ret. | Status |
| :--- | :--- | :--- | :---: | :---: | :---: |
| `phase2_exc_ecall.s` | `ecall` trap & redirect | `0x08 / 11` | 10 | 3 | PASS |
| `phase2_exc_illegal.s` | Illegal opcode | `0x04 / 2` | 9 | 2 | PASS |
| `phase2_exc_illegal_shift.s` | Reserved `slli`/`srli` `funct7` (3×) | `0x18 / 2`, `0x20 / 2`, `0x28 / 2` | 40 | 12 | PASS |
| `phase2_exc_store_misaligned.s` | Misaligned `sw` (no write commit) | `0x14 / 6` | 39 | 6 | PASS |
| `phase2_exc_misaligned_mix.s` | 4 misaligned loads + 2 stores + legal accesses | `0x20,0x28,0x30,0x38 / 4`; `0x40,0x48 / 6` | 105 | 27 | PASS |
| `phase2_exc_fetch_misaligned.s` | `jalr` to `0x22` (jump retires) | `0x22 / 0` | 14 | 5 | PASS |
| `phase2_exc_branch_misaligned.s` | Not-taken + 3× taken `beq +6` | `3× 0x1a / 0` | 38 | 8 | PASS |
| `phase2_exc_wrongpath.s` | Exceptions in branch/jump shadows + 1 real trap | `0x64 / 11` | 39 | 13 | PASS |
| `phase2_exc_cache_miss.s` | `ecall` & misaligned `sw` during cache miss stall | `0x24 / 11`, `0x38 / 6` | 207 | 17 | PASS |
| `phase2_exc_load_use.s` | Trap after load-use stall + fault inside handler | `0x18 / 11`, `0x110 / 4` | 59 | 13 | PASS |
| `phase2_exc_two_in_flight.s` | Two exceptions in flight (older wins) | `0x08 / 11`, `0x1c / 4` | 29 | 9 | PASS |

**Static (Always Not-Taken) vs. Dynamic (2-Bit Predictor) Comparison** (measured on `main` @ `09bf915`, `TLB_ENABLE=1, TLB_ENTRIES=8, TLB_PAGE_BITS=12`):

*Command:* `make test PROGRAM=tb/programs/<bench> MAX_CYCLES=2000 BP_DYNAMIC=<0|1> BP_ENTRIES=<64|4>`

| Benchmark | Predictor Config | Total Cycles | Retired Instrs | CPI | Misprediction Rate (%) |
| :--- | :--- | :---: | :---: | :---: | :---: |
| `sample_branch.s` | Static Not-Taken (`E=64`) | 57 | 20 | 2.85 | 80.0% (4/5) |
| `sample_branch.s` | Dynamic 2-Bit + BTB (`E=64`) | 53 | 20 | 2.65 | 40.0% (2/5) |
| `phase2_bp_loop.s` | Static Not-Taken (`E=64`) | 255 | 154 | 1.66 | 98.0% (49/50) |
| `phase2_bp_loop.s` | Dynamic 2-Bit + BTB (`E=64`) | 161 | 154 | 1.05 | 4.0% (2/50) |
| `phase2_bp_nested.s` | Static Not-Taken (`E=64`) | 264 | 167 | 1.58 | 87.0% (47/54) |
| `phase2_bp_nested.s` | Dynamic 2-Bit + BTB (`E=64`) | 188 | 167 | 1.13 | 16.7% (9/54) |
| `phase2_bp_alternating.s` | Static Not-Taken (`E=64`) | 196 | 115 | 1.70 | 78.0% (39/50) |
| `phase2_bp_alternating.s` | Dynamic 2-Bit + BTB (`E=64`) | 144 | 115 | 1.25 | 26.0% (13/50) |
| `phase2_bp_alias_stress.s` | Static Not-Taken (`E=64`) | 77 | 36 | 2.14 | 95.0% (19/20) |
| `phase2_bp_alias_stress.s` | Dynamic 2-Bit + BTB (`E=64`) | 45 | 36 | 1.25 | 15.0% (3/20) |
| `phase2_bp_alias_stress.s` | Dynamic 2-Bit + BTB (`E=4`, aliased) | 77 | 36 | 2.14 | 95.0% (19/20) |

*(Note: `sample_branch.s` runs 5 cycles slower than pre-TLB snapshots — 57/53 vs 52/48 — due to the 1 cold TLB miss on `sw x3, 4(x0)`; the other 4 benchmarks have no data-memory accesses and are identical with `TLB_ENABLE=0` or `1`.)*

* **Evidence:**
  * Branch Predictor: `WFs/Phase_2/bp_dynamic_hits.png`, `WFs/Phase_2/bp_dynamic_exit_recovery.png`, `Results/phase2_bp_static_PASS.png`, `Results/phase2_bp_dynamic_PASS.png`
  * Exceptions: `WFs/Phase_2/Phase_2_exc_{ecall,cache_miss,store_misaligned,fetch_misaligned}.png`
  * **Full regression (`main` @ `09bf915`):** **38/38 PASS** across `BP_DYNAMIC=0/1 × BP_ENTRIES=64/4` (`TLB=1`), `BP_DYNAMIC=0/1` (`TLB=0`), and `make test-assoc2` (`CACHE_ASSOC=2`), with **0 Verilator `-Wall` warnings**.

### 2.3 Explicit AI Usage (Phase 2)
* **Branch Prediction:** Gemini (Google) — see `docs/ai_log_bp.md` *(note: Entries 1–3 are abridged summaries; `TODO(owner)` to replace with verbatim text if required by the rubric)*.
* **Exceptions (Part B):** Claude (Anthropic) — see `docs/ai_log.md` Entry 6 *(English rewrites / abridged replies transparently disclosed in Entry 6)*.
* **Branch & Flush (Part A):** See `docs/ai_log.md` Entries 1–5 (verbatim).

---

## 3. Phase 3: Memory Hierarchy (Caches & TLB)

### 3.1 Design Summary
* **Data Cache (`rtl/cache.sv`):** Configurable direct-mapped (`ASSOC=1`) or 2-way set-associative with 1-bit LRU (`ASSOC=2`), write-back / write-allocate, default `NUM_SETS=16`, `BLOCK_SIZE=16 B` (4 words/line), backing `dmem` latency `MEM_LAT=4` cycles per word beat. Elaboration guards enforce `ASSOC ∈ {1, 2}`, power-of-2 `NUM_SETS >= 1`, `BLOCK_SIZE >= 4`, and `MEM_LAT >= 1`.
* **Data TLB (`rtl/tlb.sv` + PTW in `rtl/mem_stage.sv`, PR #12):** Fully-associative data TLB (`ENTRIES=8`, `PAGE_BITS=12` = 4 KB pages, `ENABLE_TLB=1` / `0` bypass) with valid bit, VPN/PPN, R/W permission bits (`tlb_fault`), true LRU rank-array replacement, duplicate-VPN update-in-place, and elaboration guards (`ENTRIES >= 2`, `4 <= PAGE_BITS <= 20`, `PTW_LAT >= 1`). Single-level hardware PTW stalls via `mem_stall` (1 miss-detection cycle + `PTW_LAT=4` walk cycles = 5 cycles total miss penalty) and refills with default identity mapping (`PPN = VPN, R = W = 1`) so all architectural tests match `sw/golden_model.py`.
* **Out of scope (documented limitation):** Architectural full-core page-fault traps (RV32I causes 13/15) are **not** wired into `core_top.sv` because neither `README.md`, the starter `rtl/tlb.sv` stub, nor `sw/golden_model.py` defines page-fault causes or a PTE memory layout. `tlb_fault` is verified in `tb/tb_tlb.sv` and gates `cache_inst.req_valid`. No instruction-side TLB is implemented.

### 3.2 Verification Testbenches, Test Cases & Hit-Rate Measurements

**Standalone unit testbenches (`main` @ `09bf915`):**
* `make build TOP_MODULE=tb_cache && ./obj_dir_tb_cache/Vtb_cache` → **ALL CACHE TESTS PASSED!** (`Hits=6, Misses=4, HitRate=60.0%, StallCycles=104`, 0 warnings)
* `make build TOP_MODULE=tb_tlb && ./obj_dir_tb_tlb/Vtb_tlb` → **ALL TLB TESTS PASSED!** (non-identity VPN→PPN remap, R/W permission faults, LRU eviction, duplicate-VPN update-in-place, reset, bypass; 0 warnings)

**Full-core measurements (`main` @ `09bf915`, `TLB_ENABLE=1, BP_DYNAMIC=1, BP_ENTRIES=64`):**

*Commands:*
* DM (`ASSOC=1`): `make test PROGRAM=tb/programs/<file> MAX_CYCLES=2000`
* 2-Way (`ASSOC=2`): `make test PROGRAM=tb/programs/<file> MAX_CYCLES=2000 CACHE_ASSOC=2`
* Forced TLB eviction: `make test PROGRAM=tb/programs/phase3_tlb_evict.s MAX_CYCLES=2000 TLB_ENTRIES=4 TLB_PAGE_BITS=8`

| Test File (`.s`) | Config | Cache Hit Rate (H/M) | Cache Stall | TLB Hit Rate (H/M) | TLB Stall | CPI (Base / ΔCache) | Status |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| `phase3_spatial.s` | `ASSOC=1`, TLB `8/4 KB` | 75.0% (12/4) | 84 | 93.8% (15/1) | 5 | 3.79 (1.09 / +2.55) | PASS |
| `phase3_spatial.s` | `ASSOC=2`, TLB `8/4 KB` | 75.0% (12/4) | 84 | 93.8% (15/1) | 5 | 3.79 (1.09 / +2.55) | PASS |
| `phase3_temporal.s` | `ASSOC=1`, TLB `8/4 KB` | 95.0% (19/1) | 21 | 95.0% (19/1) | 5 | 2.12 (1.50 / +0.50) | PASS |
| `phase3_temporal.s` | `ASSOC=2`, TLB `8/4 KB` | 95.0% (19/1) | 21 | 95.0% (19/1) | 5 | 2.12 (1.50 / +0.50) | PASS |
| `phase3_conflict.s` | `ASSOC=1`, TLB `8/4 KB` | 0.0% (0/20) | 460 | 95.0% (19/1) | 5 | 12.57 (1.50 / +10.95) | PASS |
| `phase3_conflict.s` | `ASSOC=2`, TLB `8/4 KB` | 90.0% (18/2) | 42 | 95.0% (19/1) | 5 | 2.62 (1.50 / +1.00) | PASS |
| `phase3_tlb_hit_miss.s` | `ASSOC=1`, TLB `8/4 KB` | 87.5% (7/1) | 21 | 87.5% (7/1) | 5 | 3.23 (1.23 / +1.62) | PASS |
| `phase3_tlb_evict.s` | `ASSOC=1`, TLB `8/4 KB` | 0.0% (0/10) | 310 | 90.0% (9/1) | 5 | 16.14 (1.14 / +14.76) | PASS |
| `phase3_tlb_evict.s` | `ASSOC=1`, TLB `4/256 B` | 0.0% (0/10) | 310 | 0.0% (0/10) | 50 | 18.29 (1.14 / +14.76) | PASS |
| `phase3_tlb_stall_exc.s` | `ASSOC=1`, TLB `8/4 KB` | 25.0% (1/3) | 83 | 25.0% (1/3) | 15 | 6.75 (1.85 / +4.15) | PASS |
| `phase3_tlb_stall_exc.s` | `ASSOC=2`, TLB `8/4 KB` | 25.0% (1/3) | 63 | 25.0% (1/3) | 15 | 5.75 (1.85 / +3.15) | PASS |

* **Cache waveforms (committed):** `WFs/Phase_3/phase3_wf{1..5}_*.png`; PASS screenshots `Results/phase3_{DM,2way,tb_cache}_PASS.png`.
* **TLB waveforms (needs manual capture in GTKWave):** Save files `WFs/Phase_3/tlb_hit_miss.gtkw` and `WFs/Phase_3/tlb_evict.gtkw` + exact commands in `WFs/Phase_3/README.md`.

### 3.3 Explicit AI Usage (Phase 3)
* `TODO(owner): Document Phase 3 cache AI usage and add verbatim/summary log entry if required.` *(TLB implementation and verification were produced during the PR #12 engineering session.)*

---

## 4. Bonus: Assertions & Functional Coverage

### 4.1 Pipeline Invariants & Assertions (implemented in RTL, `ifndef SYNTHESIS`)
* `rtl/core_top.sv`:
  * Legal `mcause_q` values (`0, 2, 4, 6, 11`).
  * Word-aligned `mepc_q` whenever `mcause_q != 0`.
  * No back-to-back trap (`assert (!(trap_ex || fetch_misaligned_ex))` on `trap_taken_q`).
  * `pred_taken` never reaches EX on a non-branch (`assert (!(idex_pred_taken_q && !idex_ctrl_q.is_branch))`).
* Elaboration parameter guards (`$fatal` in `generate`):
  * `rtl/branch_predictor.sv`: power-of-2 `ENTRIES >= 2`.
  * `rtl/cache.sv`: `ASSOC ∈ {1, 2}`, power-of-2 `NUM_SETS >= 1`, `BLOCK_SIZE >= 4`.
  * `rtl/mem_stage.sv`: `MEM_LAT >= 1`, `PTW_LAT >= 1`.
  * `rtl/tlb.sv`: `ENTRIES >= 2`, `4 <= PAGE_BITS <= 20`.

### 4.2 Functional Coverage Results
* `TODO(owner): Not run with Verilator --coverage yet. Run --coverage if submitting Bonus track.`

### 4.3 Explicit AI Usage (Bonus)
* `TODO(owner): Document if submitting Bonus track.`
