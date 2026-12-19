# RV32I Pipelined Processor — Final Project Report

---

## Cover Page

* **Course:** [EECG341] Advanced Processor Architecture (Cairo University — Faculty of Engineering - EECE Department)
* **Project:** 5-Stage Pipelined RV32I Processor 
* **Group Name:** `[Insert Group Name]`
* **Demo Video Link:** `[Insert Google Drive / Unlisted YouTube Link — Ensure View Access Is Enabled]`

### Group Members & Contributions

| # | Full Name | Student ID | Primary Contribution(s) |
| :---: | :--- | :--- | :--- |
| 1 | | | |
| 2 | | | |
| 3 | | | |
| 4 | | | |
| 5 | | | |
| 6 | | | |

---

## 0. Phase 0: Baseline Hazard-Free Datapath Verification

### 0.1 Test Program Design (`tb/programs/phase0_basic.s`)
* Explain the instructions included in your Phase 0 program (ALU ops, `lui`, `sw`, `lw`, `ebreak`) and how you ensured there were no data hazards, control hazards, or exceptions.

### 0.2 Verification Results & Waveforms
* Confirm that `make test PROGRAM=tb/programs/phase0_basic.s` passed on the unmodified starter RTL, and include a waveform screenshot (`dump.vcd`) tracing one instruction moving cleanly through `IF → ID → EX → MEM → WB`.

### 0.3 Explicit AI Usage (Phase 0)
* **Tool(s) Used:** (e.g., Claude, Gemini, ChatGPT)
* **Prompts / Questions Asked:**
* **AI Output Summary:**
* **Verification & Corrections:** Explain what you checked against Verilator waveforms or `sw/golden_model.py`, and anything you adjusted or corrected.

---

## 1. Phase 1: Pipeline Hazards, Forwarding & Load-Use Stalling

### 1.1 Design Summary
* Briefly describe your `rtl/hazard_unit.sv` forwarding priority (`EX/MEM` vs. `MEM/WB`), `x0` handling, and load-use stall/bubble insertion.

### 1.2 Verification Testbenches & Test Cases
| Test File (`.s`) | Target Hazard / Scenario | Expected Result | Status (PASS/FAIL) |
| :--- | :--- | :--- | :---: |
| `tb/programs/sample_hazards.s` | Baseline RAW + load-use | Matches `golden_model.py` | |
| `tb/programs/...` | | | |

* Include key waveform screenshots (`dump.vcd`) demonstrating forwarding muxes (`fwd_a_sel`, `fwd_b_sel`) and load-use stalling (`stall_if`, `stall_id`, `bubble_ex`).

### 1.3 Explicit AI Usage (Phase 1)
* **Tool(s) Used:**
* **Prompts / Questions Asked:**
* **AI Output Summary:**
* **Verification & Corrections:** Explain what you checked against Verilator waveforms or the RV32I spec, and any bugs/inaccuracies you corrected or rejected.

---

## 2. Phase 2: Exceptions & Branch Prediction

### 2.1 Design Summary
* **Exceptions:** Explain how illegal instructions, `ECALL`, and misaligned memory accesses trigger precise pipeline flushes and PC redirect to your handler address.
* **Branch Predictor (`rtl/branch_predictor.sv`):** Parameterized 64-entry 2-bit saturating counter BHT (init `01` WNT) + 64-entry direct-mapped tagged BTB (valid + 24-bit tag `pc[31:8]` + 32-bit target), with compile-time `BP_DYNAMIC` toggle (`1` Dynamic / `0` Static). `IF` predicts taken with 0-cycle penalty on `btb_hit && bht[idx][1]`; `EX` flags `branch_mispred` on outcome/target mismatch, triggers a 2-cycle flush, and recovers to `branch_target` or `PC+4`. All BHT/BTB updates and counters are gated by `!mem_stall`.

### 2.2 Verification Testbenches, Test Cases & CPI Comparison
| Test File (`.s`) | Target Scenario (Branch / Exception / Shadow) | Expected Behavior | Status (PASS/FAIL) |
| :--- | :--- | :--- | :---: |
| `tb/programs/sample_branch.s` | Loop branch (`BNE`) | `mem[4] == 15`; matches golden (14 retirements) | PASS |
| `tb/programs/phase2_bp_loop.s` | 50-iteration steady loop (`BNE`) | 2 mispreds (cold + exit, 4.0%); matches golden (103 retirements) | PASS |
| `tb/programs/phase2_bp_nested.s` | Nested loops (6x8 `BLT`) | 2-bit hysteresis reduces exit/re-entry penalty; matches golden (112 retirements) | PASS |
| `tb/programs/phase2_bp_alternating.s` | Alternating branch (`T/NT`) + loop | Tests BHT hysteresis; matches golden (64 retirements) | PASS |
| `tb/programs/phase2_bp_alias_stress.s` | Forced BTB/BHT aliasing (`0x10` vs `0x20`, `E=4` vs `E=64`) | `E=64`: 45 cyc (3/20 mispreds); `E=4`: 77 cyc (19/20 mispreds); matches golden (15 retirements) | PASS |
| `tb/programs/phase2_exc_*.s` | Precise exceptions (ecall, illegal, misaligned load/store/fetch/branch, wrongpath, cache-miss, load-use, two-in-flight, illegal shift) | Matches golden + `mepc`/`mcause` checks (TODO: fill detailed table & waveforms) | PASS |

**Static (Always Not-Taken) vs. Dynamic (2-Bit Predictor) Comparison:**

| Benchmark | Predictor Type | Total Cycles | Retired Instrs | CPI | Misprediction Rate (%) |
| :--- | :--- | :---: | :---: | :---: | :---: |
| `sample_branch.s` | Static Not-Taken | 52 | 20 | 2.60 | 80.0% (4/5) |
| `sample_branch.s` | Dynamic 2-Bit + BTB | 48 | 20 | 2.40 | 40.0% (2/5) |
| `phase2_bp_loop.s` | Static Not-Taken | 255 | 154 | 1.66 | 98.0% (49/50) |
| `phase2_bp_loop.s` | Dynamic 2-Bit + BTB | 161 | 154 | 1.05 | 4.0% (2/50) |
| `phase2_bp_nested.s` | Static Not-Taken | 264 | 167 | 1.58 | 87.0% (47/54) |
| `phase2_bp_nested.s` | Dynamic 2-Bit + BTB | 188 | 167 | 1.13 | 16.7% (9/54) |
| `phase2_bp_alternating.s` | Static Not-Taken | 196 | 115 | 1.70 | 78.0% (39/50) |
| `phase2_bp_alternating.s` | Dynamic 2-Bit + BTB | 144 | 115 | 1.25 | 26.0% (13/50) |
| `phase2_bp_alias_stress.s` | Dynamic 2-Bit + BTB (`E=64`) | 45 | 36 | 1.25 | 15.0% (3/20) |
| `phase2_bp_alias_stress.s` | Dynamic 2-Bit + BTB (`E=4`, aliased) | 77 | 36 | 2.14 | 95.0% (19/20) |
| `phase2_bp_alias_stress.s` | Static Not-Taken (`E=64`) | 77 | 36 | 2.14 | 95.0% (19/20) |

* **Evidence:** Waveforms `WFs/Phase_2/bp_dynamic_hits.png` (0-cycle hits) and `WFs/Phase_2/bp_dynamic_exit_recovery.png` (2-cycle exit recovery to `0x18`); pass logs `Results/phase2_bp_static_PASS.png` and `Results/phase2_bp_dynamic_PASS.png` (historical PR #9 snapshot; current suite is **35/35 PASS** across `BP_DYNAMIC=0/1` × `BP_ENTRIES=4/64` and `CACHE_ASSOC=2`).

### 2.3 Explicit AI Usage (Phase 2)
* **Tool(s) Used:** Gemini (Google), chat interface (Dynamic Branch Prediction — see `docs/ai_log_bp.md`).
* **Prompts / Questions Asked:** Parameterized 2-bit BHT + tagged BTB design, `IF`/`EX`/`core_top` integration, Static vs. Dynamic CPI benchmarks, GTKWave inspection, and corner-case stress testing.
* **AI Output Summary:** Generated `rtl/branch_predictor.sv`, pipeline redirect/recovery wiring, `[PHASE2 BP STATS]` counters, and `phase2_bp_*.s` benchmarks.
* **Verification & Corrections:** Verified **35/35** regression tests against `sw/golden_model.py` (including `phase2_bp_alias_stress.s` for reproducible 4-entry aliasing), inspected GTKWave waveforms, and fixed Verilator `-Wall` `WIDTHTRUNC` by changing `BP_DYNAMIC`/`ENABLE_DYNAMIC` from `bit` to `int`. *(TODO: complete Phase 0, 1, 2-Exceptions, 3, and Bonus report sections with real data/waveforms.)*

---

## 3. Phase 3: Memory Hierarchy (Caches & TLB)

### 3.1 Design Summary
* **Cache (`rtl/cache.sv`):** Organization (direct-mapped vs. 2-way, block size, number of sets, replacement/write policy, backing memory latency).
* **TLB (`rtl/tlb.sv`):** Number of entries, page size, replacement policy, and page-table walk mechanism (hardware walker vs. software-managed).

### 3.2 Verification Testbenches, Test Cases & Hit-Rate Measurements
| Test File / Trace | Access Pattern (Spatial / Temporal / Conflict) | Cache Hit Rate (%) | TLB Hit Rate (%) | CPI Impact |
| :--- | :--- | :---: | :---: | :---: |
| | | | | |

* Include waveform screenshots showing a cache miss stall (`resp_ready == 0`) followed by line fill and hit, and a TLB hit vs. miss.

### 3.3 Explicit AI Usage (Phase 3)
* **Tool(s) Used:**
* **Prompts / Questions Asked:** (e.g., generating memory-access stimulus/traces or debugging cache FSMs)
* **AI Output Summary:**
* **Verification & Corrections:** How you verified the stimulus locality distribution and cache/TLB correctness.

---

## 4. Bonus: Assertions & Functional Coverage (Optional)

*(Complete this section if your group attempted the Bonus track.)*

### 4.1 Pipeline Invariants & Assertions
List the Verilator-compatible assertions (`assert(...)` / clocked checks) added (e.g., no instruction retires twice, no forwarding from squashed instructions, PC redirect within $N$ cycles on exception).

### 4.2 Functional Coverage Results
Report the coverage points exercised (hazard types, exception causes, branch outcomes, cache/TLB hits and misses) using Verilator `--coverage` or custom cover counters.

### 4.3 Explicit AI Usage (Bonus)
* **Tool(s) Used / Prompts / Verification & Corrections:**
