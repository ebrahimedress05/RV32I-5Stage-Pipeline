# RV32I Pipelined Processor — Final Project Report

---

## Cover Page

* **Course:** [EECG341] Advanced Processor Architecture (Cairo University — Faculty of Engineering - EECE Department)
* **Project:** 5-Stage Pipelined RV32I Processor
* **Group Name:** `[FILL: group name]`
* **Demo Video Link:** `[FILL: demo video link]`

### Group Members & Contributions

<!-- Team poll sub-task list (not yet assigned to named members except Mohamed Mohamed Raafat Hal):
     Phase 1: forwarding unit / load-use stall + hazard testing
     Phase 2: branches + flush / exceptions + handler redirect / BHT + BTB + CPI testing
     Phase 3: cache / TLB + page table -->

| Name | Student ID | Phase(s) | Contribution |
| :--- | :---: | :--- | :--- |
| Mohamed Mohamed Raafat Hal | 91240686 | Phase 0, Phase 3, Bonus | Phase 0 baseline datapath check; Phase 3 memory hierarchy (TLB + page table); Bonus assertions & coverage |
| Mohamed Hossam Elsawy Omran | 91240645 | Phase 1 | Phase 1 pipeline hazards |
| Mohamed Ahmed Mohamed Ahmed Mahmoud | 91240630 | Phase 2 | Phase 2 exceptions & branch prediction |
| Ebrahim Sami Abdelraouf Idris | 91240054 | Phase 2 | Phase 2 exceptions & branch prediction |
| Mohamed Hamdi Fathi | 91240651 | Phase 2 | Phase 2 exceptions & branch prediction |
| Aly Khaled Aly Ahmed Gano | 91240475 | Phase 3 | Phase 3 memory hierarchy |

### Per-Phase Contributions
* **Phase 0 baseline datapath check:** Mohamed Mohamed Raafat Hal (91240686)
* **Phase 1 pipeline hazards:** Mohamed Hossam Elsawy Omran (91240645)
* **Phase 2 exceptions & branch prediction:** Mohamed Ahmed Mohamed Ahmed Mahmoud (91240630), Ebrahim Sami Abdelraouf Idris (91240054), Mohamed Hamdi Fathi (91240651)
* **Phase 3 memory hierarchy:** Aly Khaled Aly Ahmed Gano (91240475), Mohamed Mohamed Raafat Hal (91240686 — TLB + page table)
* **Bonus assertions & coverage:** Mohamed Mohamed Raafat Hal (91240686)

---

## 0. Phase 0: Baseline Hazard-Free Datapath Verification

### 0.1 Test Program Design (`tb/programs/phase0_basic.s`)
* `tb/programs/phase0_basic.s` exercises a hazard-free RV32I subset: 5 `addi` + 1 `lui` setup instructions (`x1..x5`, data base `x10 = 0x400`), 5 R-type ALU ops (`add`, `sub`, `xor`, `and`, `or`), 3 `sw` and 3 `lw` to `0x400..0x408`, and 3 ALU ops consuming the loaded values (`add`, `sub`, `xor`), followed by `ebreak`. Instruction groups are separated by `3 × nop` so no forwarding or load-use stall is needed.
* **Verified Phase 0 branch run** (`phase0_Baseline_DatapathCheck` @ `bbb73a3`, unmodified pipeline without cache/TLB): `EBREAK` at `PC=0x00000080` after **36 cycles**, 20 logged retirements — **PASS**.
* **Verified final integrated run** (`make test PROGRAM=tb/programs/phase0_basic.s`, `main` @ `09bf915`, default `BP_DYNAMIC=1 TLB_ENABLE=1`): `EBREAK` at `PC=0x00000080` after **62 cycles**, 33 retired instructions (20 logged retirements in `retire_log.txt`), `CPI=1.88 (Base=1.09)`, `TLB: Hits=5 Misses=1 (83.3%, StallCycles=5)`, `Cache: Hits=5 Misses=1 (83.3%, StallCycles=21, DeltaCPI=+0.64)` — **PASS**.

### 0.2 Verification Results & Waveforms
* `make test PROGRAM=tb/programs/phase0_basic.s` → **PASS** (20 logged retirements match `sw/golden_model.py`).
* **Baseline Phase 0 waveforms** (generated from `phase0_Baseline_DatapathCheck`'s own RTL & testbench, `36 cycles`):
  * Full run (`0–375 ns`): `WFs/Phase_0/phase0_basic_full.png`
  * Pipeline fill zoom (`0–95 ns`, `IF → ID → EX → MEM → WB` for `PC=0x0`): `WFs/Phase_0/phase0_basic_zoom.png`
  * GTKWave save file: `WFs/Phase_0/phase0_basic.gtkw`
* **Integrated `phase0_basic.s` with Phase 3 TLB signals:** `WFs/Phase_0/phase0_basic_tlb_full.png`, `WFs/Phase_0/phase0_basic_tlb_zoom.png` (moved from `docs/waveforms/`).

### 0.3 Explicit AI Usage (Phase 0)
* **Summary note:** No separate verbatim Phase 0 AI transcript was attached to the repository (abridged note kept as-is).
* **How we verified / corrected it:** Verified `tb/programs/phase0_basic.s` against `sw/golden_model.py` (`20` logged retirements, **PASS** on both `phase0_Baseline_DatapathCheck` and final integrated `main`).

---

## 1. Phase 1: Pipeline Hazards, Forwarding & Load-Use Stalling

### 1.1 Design Summary
* **`rtl/hazard_unit.sv`:** Independent per-operand forwarding (`fwd_a_sel`, `fwd_b_sel`) with `EX/MEM` (`2'b01`) prioritized over `MEM/WB` (`2'b10`), `x0` writes suppressed (`rd_addr != 5'd0`), and 1-cycle load-use stall (`stall_if = stall_id = bubble_ex = 1` when `idex_mem_read && idex_rd_addr != 0 && (idex_rd_addr == id_rs1_addr || idex_rd_addr == id_rs2_addr)`).
* **`rtl/regfile.sv`:** Combinational WB-to-ID write-first bypass handles the 3-cycle hazard.
* **`rtl/id_stage.sv` & `sw/golden_model.py`:** Added full 7-bit `funct7` validation for `slli`/`srli`/`srai` and `sb`/`sh` subword store masking (PR #13).

### 1.2 Verification Testbenches & Test Cases
All tests run via `make test PROGRAM=tb/programs/<file> MAX_CYCLES=2000` (default `BP_DYNAMIC=1, BP_ENTRIES=64, CACHE_ASSOC=1, TLB_ENABLE=1, TLB_ENTRIES=8, TLB_PAGE_BITS=12`):

| Test File (`.s`) | Target Hazard / Scenario | Cycles | Retired (Logged) | Status |
| :--- | :--- | :---: | :---: | :---: |
| `tb/programs/sample_hazards.s` | Baseline RAW + load-use | 38 | 8 (7) | PASS |
| `tb/programs/phase1_fwd_exmem.s` | EX/MEM forwarding | 8 | 5 (4) | PASS |
| `tb/programs/phase1_fwd_memwb.s` | MEM/WB forwarding | 12 | 9 (5) | PASS |
| `tb/programs/phase1_both_operands.s` | Both `rs1` & `rs2` forwarded simultaneously | 12 | 9 (8) | PASS |
| `tb/programs/phase1_priority.s` | EX/MEM priority over MEM/WB | 7 | 4 (3) | PASS |
| `tb/programs/phase1_load_use.s` | Load-use 1-cycle stall + forward | 40 | 9 (8) | PASS |
| `tb/programs/phase1_store_data.s` | Store-data forwarding | 35 | 6 (5) | PASS |
| `tb/programs/phase1_x0.s` | Writes to `x0` ignored / never forwarded | 10 | 7 (3) | PASS |
| `tb/programs/phase1_store_subword_mask.s` | `sb`/`sh` with upper bits set (`0xDEADBEEF`) | 44 | 15 (14) | PASS |
| `tb/programs/phase1_cov_rv32i_ops.s` | R/I-type shifts & compares (`sll/srl/sra/slt/sltu`, `ori/xori/slti/sltiu`, `bltu/bgeu`) | 35 | 24 (17) | PASS |

* **Waveforms:** `WFs/Phase_1/Phase_1_{both_operands,fwd_exmem,fwd_memwb,load_use,priority}.png`.
* **PASS screenshots:** `Results/Sample_HazardsDothex_PASS.png`, `Results/phase1_{both_operands,fwd_exmem,fwd_memwb,load_use,priority,store_data,X0}DOTs_PASS.png`.

### 1.3 Explicit AI Usage (Phase 1)
* **Summary note:** No separate verbatim Phase 1 AI transcript was attached to the repository (abridged note kept as-is).
* **How we verified / corrected it:** Verified all 10 Phase 1 tests against `sw/golden_model.py` (`PASS`), with waveforms in `WFs/Phase_1/`. During Bonus coverage closure (see `docs/ai_log.md` Entry 7), `phase1_cov_rv32i_ops.s` was added to exercise previously uncovered `ALU_SLT`/`ALU_SLTU` and R/I-type decode paths.

---

## 2. Phase 2: Exceptions & Branch Prediction

### 2.1 Design Summary
* **Exceptions (`rtl/core_top.sv`, `rtl/ex_stage.sv`, PR #10):**
  * Detects `illegal` (cause `2`, including reserved `slli`/`srli`/`srai` `funct7` after PR #13, illegal load/store/branch `funct3`, illegal R-type `funct7`, and unsupported `SYSTEM` encodings) and `ecall` (cause `11`) in ID and carries the 4-bit cause tag `idex_exc_cause_q` through `ID/EX`.
  * Detects misaligned load (cause `4`) and store (cause `6`) effective addresses in EX (`ex_misaligned`) before reaching the cache in MEM.
  * Detects misaligned jump/branch fetch targets (cause `0`) as `fetch_misaligned_ex` using the **actual taken** `is_jump`/`ex_branch_taken` target (not `jump_taken_ex`), preventing the BTB from learning misaligned branch targets and skipping traps on repeated execution.
  * `trap_ex` squashes the faulting instruction in `EX/MEM` (no regfile/memory write); `fetch_misaligned_ex` lets the jump/branch itself retire to match `sw/golden_model.py`. Both flush `IF/ID` and `ID/EX`, redirect to `TRAP_VECTOR` (default `0x100`, configurable via `Makefile`), and save `mepc_q`/`mcause_q` **once** under `!mem_stall`.
  * `bp_update_en` is gated by `!trap_ex && !fetch_misaligned_ex && !mem_stall`.
* **Branch Predictor (`rtl/branch_predictor.sv`, PR #9):** Parameterized 64-entry 2-bit saturating counter BHT (init `01` WNT) + 64-entry direct-mapped tagged BTB (valid + 24-bit tag `pc[31:8]` for default `ENTRIES=64` + 32-bit target), with compile-time `BP_DYNAMIC` toggle (`1` Dynamic / `0` Static). `IF` predicts taken with 0-cycle penalty on `btb_hit && bht[idx][1]`; `EX` flags `branch_mispred` on outcome/target mismatch, triggers a 2-cycle flush, and recovers to `branch_target` or `PC+4`. All BHT/BTB updates and counters are gated by `!mem_stall`.

### 2.2 Verification Testbenches, Test Cases & CPI Comparison

**Branch & BP Tests** (all **PASS** vs `sw/golden_model.py`):

| Test File (`.s`) | Target Scenario | Status |
| :--- | :--- | :---: |
| `tb/programs/sample_branch.s` | Loop branch (`BNE`), `mem[4] == 15` (14 logged retirements) | PASS |
| `tb/programs/phase2_bp_loop.s` | 50-iteration steady loop (`BNE`) (103 logged retirements) | PASS |
| `tb/programs/phase2_bp_nested.s` | Nested loops (`6×8`, `BLT`) (112 logged retirements) | PASS |
| `tb/programs/phase2_bp_alternating.s` | Alternating branch (`T/NT`) + loop (64 logged retirements) | PASS |
| `tb/programs/phase2_bp_alias_stress.s` | Forced BTB/BHT aliasing (`0x10` vs `0x20`, `E=4` vs `E=64`, 15 logged retirements) | PASS |
| `tb/programs/phase2_branch_types.s` | All 6 RV32I branch types (`beq/bne/blt/bge/bltu/bgeu`), 2-slot shadow poisons | PASS |
| `tb/programs/phase2_branch_fwd.s` | Forwarding into branch comparator (`EX/MEM`, `MEM/WB`, `x0`) | PASS |
| `tb/programs/phase2_branch_stall.s` | Load-use stall and cache-miss stall interacting with branch redirects | PASS |
| `tb/programs/phase2_branch_flush.s` | Wrong-path `sw`/`lw`/`ebreak` and branch in taken shadow | PASS |
| `tb/programs/phase2_branch_edge.s` | Signed/unsigned boundary comparisons, `PC+4` branch target | PASS |
| `tb/programs/phase2_jal_jalr.s` | `jal`/`jalr`, odd-target LSB masking, jumps in branch shadow, `WB_PC4` forwarding | PASS |

**Exception Tests** (all **PASS** vs `sw/golden_model.py`, `TRAP:` checked on `mepc_q`/`mcause_q`):

| Test File (`.s`) | Target Scenario | Observed `TRAP:` (`mepc`, `mcause`) | Cycles | Logged Ret. | Status |
| :--- | :--- | :--- | :---: | :---: | :---: |
| `phase2_exc_ecall.s` | `ecall` trap & redirect | `0x08 / 11` | 10 | 3 | PASS |
| `phase2_exc_illegal.s` | Illegal opcode | `0x04 / 2` | 9 | 2 | PASS |
| `phase2_exc_illegal_shift.s` | Reserved `slli`/`srli` `funct7` (3×) | `0x18 / 2`, `0x20 / 2`, `0x28 / 2` | 40 | 12 | PASS |
| `phase2_exc_illegal_funct3.s` | Illegal load/store/branch `funct3` (3×) | `0x0c / 2`, `0x14 / 2`, `0x1c / 2` | 37 | 9 | PASS |
| `phase2_exc_illegal_rtype.s` | Illegal R-type `funct7` (`0x021080B3`) | `0x0c / 2` | 17 | 5 | PASS |
| `phase2_exc_illegal_system.s` | Unsupported `SYSTEM` (`0xC00020F3`) | `0x0c / 2` | 17 | 5 | PASS |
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

* **Waveforms & Evidence:**
  * Branch & BP: `WFs/Phase_2/branch_flush.png`, `WFs/Phase_2/bp_dynamic_hits.png`, `WFs/Phase_2/bp_dynamic_exit_recovery.png`, `Results/phase2_bp_{static,dynamic}_PASS.png`, `Results/phase2_branch_*DOTs_PASS.png`, `Results/phase2_jal_jalrDOTs_PASS.png`.
  * Exceptions: `WFs/Phase_2/Phase_2_exc_{branch_misaligned,cache_miss,ecall,fetch_misaligned,illegal,illegal_funct3,illegal_shift,load_use,misaligned_mix,store_misaligned,two_in_flight,wrongpath}.png` and matching `Results/phase2_exc_*DOTs_PASS.png`.
  * **Full regression (`submission/stage1-prep`):** **44/44 PASS** across `BP_DYNAMIC=0/1 × BP_ENTRIES=64/4` (`TLB=1`), `BP_DYNAMIC=0/1` (`TLB=0`), `CACHE_ASSOC=2`, and `ASSERTIONS=0`, with **0 Verilator `-Wall` warnings**.

### 2.3 Explicit AI Usage (Phase 2)
* **Branch & Flush (Part A — Claude, Anthropic):**
  * **What was asked:** Verbatim prompts in `docs/ai_log.md` Entries 1–5 (branch decode/EX comparator, 4 assembly tests, regression/waveform capture, review follow-ups, PR #5 code review).
  * **What AI produced:** `rtl/id_stage.sv` and `rtl/ex_stage.sv` branch logic, `phase2_branch_{types,fwd,stall,flush,edge}.s`, `phase2_jal_jalr.s`, and PR #5 verification report.
  * **How we verified / corrected it:** Ran full regression against `sw/golden_model.py`; corrected AI's predicted `Retired=15` to `20` on `sample_branch.s` (Entry 1 correction note).
* **Exceptions (Part B — Claude, Anthropic):**
  * **What was asked:** `docs/ai_log.md` Entry 6 + Entry 6 addendum (English rewrites transparently noted).
  * **What AI produced:** Precise exception logic in `rtl/core_top.sv` / `rtl/ex_stage.sv`, `.org` in `sw/asm.py`, and 11 exception tests.
  * **How we verified / corrected it:** Mutation-checked flush/kill/redirect assertions; caught `sb`/`sh` overflow in `sw/golden_model.py` (fixed in PR #13) and fixed `fetch_misaligned_ex` + `bp_update_en` interaction in PR #10.
* **Branch Prediction (Gemini, Google):**
  * **What was asked / produced / verified:** See `docs/ai_log_bp.md` Entries 1–3 (abridged summaries kept as-is; fixed `WIDTHTRUNC` on `BP_DYNAMIC`/`ENABLE_DYNAMIC` by changing `parameter bit` → `parameter int`, fixed `8×5` → `6×8` nested loop text, committed `phase2_bp_alias_stress.s`).

---

## 3. Phase 3: Memory Hierarchy (Caches & TLB)

### 3.1 Design Summary
* **Data Cache (`rtl/cache.sv`):** Configurable direct-mapped (`ASSOC=1`) or 2-way set-associative with 1-bit LRU (`ASSOC=2`), write-back / write-allocate, default `NUM_SETS=16`, `BLOCK_SIZE=16 B` (4 words/line), backing `dmem` latency `MEM_LAT=4` cycles per word beat. Elaboration guards enforce `ASSOC ∈ {1, 2}`, power-of-2 `NUM_SETS >= 1`, `BLOCK_SIZE >= 4`, and `MEM_LAT >= 1`.
* **Data TLB (`rtl/tlb.sv` + PTW in `rtl/mem_stage.sv`, PR #12):** Fully-associative data TLB (`ENTRIES=8` default, parameterizable `4–8+`, `PAGE_BITS=12` = 4 KB pages, `ENABLE_TLB=1` / `0` bypass) with valid bit, VPN/PPN, `R`/`W` permission bits (`tlb_fault`), true LRU rank-array replacement (`lru_age[]`, `0` = MRU, `ENTRIES-1` = LRU), duplicate-VPN update-in-place, and elaboration guards (`ENTRIES >= 2`, `4 <= PAGE_BITS <= 20`, `PTW_LAT >= 1`). A single-level hardware PTW state machine (`ptw_active_q`, `ptw_cnt_q`) stalls via `mem_stall` for `1` miss-detection cycle + `PTW_LAT=4` walk cycles (`5` cycles total penalty) and refills with an identity mapping (`PPN = VPN, R = W = 1`) — see **Section 5 (Limitations)** for details.

### 3.2 Verification Testbenches, Test Cases, Hit Rates & CPI Impact

**Standalone unit testbenches (`submission/stage1-prep`, 0 warnings):**
* `make build TOP_MODULE=tb_cache && ./obj_dir_tb_cache/Vtb_cache` → **ALL CACHE TESTS PASSED!** (`Hits=6, Misses=4, HitRate=60.0%, StallCycles=104`)
* `make build TOP_MODULE=tb_tlb && ./obj_dir_tb_tlb/Vtb_tlb` → **ALL TLB TESTS PASSED!** (cold miss, non-identity VPN→PPN remap, `R`/`W` permission faults, true LRU eviction, duplicate-VPN update-in-place, reset, bypass)

**Full-core Cache + TLB measurements** (`TLB_ENABLE=1` vs `TLB_ENABLE=0`, `BP_DYNAMIC=1, BP_ENTRIES=64`):

*Commands:*
* DM (`ASSOC=1`, TLB on/off): `make test PROGRAM=tb/programs/<file> MAX_CYCLES=2000 TLB_ENABLE=<1|0>`
* 2-Way (`ASSOC=2`): `make test PROGRAM=tb/programs/<file> MAX_CYCLES=2000 CACHE_ASSOC=2`
* Forced TLB eviction (`4`-entry / `256 B`): `make test PROGRAM=tb/programs/<file> MAX_CYCLES=2000 TLB_ENTRIES=4 TLB_PAGE_BITS=8`

| Test File (`.s`) | Config | Cycles | Cache Hit Rate (H/M) | Cache Stall | TLB Hit Rate (H/M) | TLB Stall | CPI (Base / ΔCache) | Status |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| `phase3_spatial.s` | `ASSOC=1`, TLB `8/4 KB` | 125 | 75.0% (12/4) | 84 | 93.8% (15/1) | 5 | 3.79 (1.09 / +2.55) | PASS |
| `phase3_spatial.s` | `ASSOC=1`, `TLB_ENABLE=0` | 120 | 75.0% (12/4) | 84 | bypass | 0 | 3.64 (1.09 / +2.55) | PASS |
| `phase3_spatial.s` | `ASSOC=2`, TLB `8/4 KB` | 125 | 75.0% (12/4) | 84 | 93.8% (15/1) | 5 | 3.79 (1.09 / +2.55) | PASS |
| `phase3_temporal.s` | `ASSOC=1`, TLB `8/4 KB` | 89 | 95.0% (19/1) | 21 | 95.0% (19/1) | 5 | 2.12 (1.50 / +0.50) | PASS |
| `phase3_temporal.s` | `ASSOC=1`, `TLB_ENABLE=0` | 84 | 95.0% (19/1) | 21 | bypass | 0 | 2.00 (1.50 / +0.50) | PASS |
| `phase3_temporal.s` | `ASSOC=2`, TLB `8/4 KB` | 89 | 95.0% (19/1) | 21 | 95.0% (19/1) | 5 | 2.12 (1.50 / +0.50) | PASS |
| `phase3_conflict.s` | `ASSOC=1`, TLB `8/4 KB` | 528 | 0.0% (0/20) | 460 | 95.0% (19/1) | 5 | 12.57 (1.50 / +10.95) | PASS |
| `phase3_conflict.s` | `ASSOC=1`, `TLB_ENABLE=0` | 523 | 0.0% (0/20) | 460 | bypass | 0 | 12.45 (1.50 / +10.95) | PASS |
| `phase3_conflict.s` | `ASSOC=2`, TLB `8/4 KB` | 110 | 90.0% (18/2) | 42 | 95.0% (19/1) | 5 | 2.62 (1.50 / +1.00) | PASS |
| `phase3_tlb_hit_miss.s` | `ASSOC=1`, TLB `8/4 KB` | 42 | 87.5% (7/1) | 21 | 87.5% (7/1) | 5 | 3.23 (1.23 / +1.62) | PASS |
| `phase3_tlb_hit_miss.s` | `ASSOC=1`, `TLB_ENABLE=0` | 37 | 87.5% (7/1) | 21 | bypass | 0 | 2.85 (1.23 / +1.62) | PASS |
| `phase3_tlb_hit_miss.s` | `ASSOC=1`, `PTW_LAT=8` | 46 | 87.5% (7/1) | 21 | 87.5% (7/1) | 9 | 3.54 (1.23 / +1.62) | PASS |
| `phase3_tlb_evict.s` | `ASSOC=1`, TLB `8/4 KB` | 339 | 0.0% (0/10) | 310 | 90.0% (9/1) | 5 | 16.14 (1.14 / +14.76) | PASS |
| `phase3_tlb_evict.s` | `ASSOC=1`, `TLB_ENABLE=0` | 334 | 0.0% (0/10) | 310 | bypass | 0 | 15.90 (1.14 / +14.76) | PASS |
| `phase3_tlb_evict.s` | `ASSOC=1`, TLB `4/256 B` | 384 | 0.0% (0/10) | 310 | 0.0% (0/10) | 50 | 18.29 (1.14 / +14.76) | PASS |
| `phase3_tlb_lru_pattern.s` | `ASSOC=1`, TLB `4/256 B` | 320 | — | — | 25.0% (2/6) | 30 | 16.84 (1.16) | PASS |
| `phase3_tlb_mispred_stall.s` | `ASSOC=1`, TLB `8/4 KB` | 71 | 33.3% (1/2) | 42 | 33.3% (1/2) | 10 | 5.92 (1.58 / +3.50) | PASS |
| `phase3_tlb_stall_exc.s` | `ASSOC=1`, TLB `8/4 KB` | — | 25.0% (1/3) | 83 | 25.0% (1/3) | 15 | 6.75 (1.85 / +4.15) | PASS |
| `phase3_tlb_stall_exc.s` | `ASSOC=2`, TLB `8/4 KB` | — | 25.0% (1/3) | 63 | 25.0% (1/3) | 15 | 5.75 (1.85 / +3.15) | PASS |

*(Measured TLB CPI impact: +`5` cycles per miss at `PTW_LAT=4`, e.g., `phase3_tlb_evict.s` climbs from `15.90` bypass → `16.14` with 1 miss → `18.29` with 10 eviction misses; `phase3_tlb_hit_miss.s` climbs from `2.85` bypass → `3.23` at `PTW_LAT=4` → `3.54` at `PTW_LAT=8`.)*

* **Cache waveforms & results:** `WFs/Phase_3/phase3_wf{1..5}_*.png`; PASS screenshots `Results/phase3_{DM,2way,tb_cache}_PASS.png`; locality benchmark table `Results/phase3_locality_benchmark_table.png`.
* **TLB waveforms (300 DPI + GTKWave `.gtkw` save files, documented in `WFs/Phase_3/README.md`):**
  * Back-to-back hits (store miss → 7 hits): `WFs/Phase_3/tlb_b2b_hits_{full,zoom}.png`, `tlb_b2b_hits.gtkw` *(also `tlb_hit_miss.gtkw`)*
  * Forced LRU eviction (`4`-entry / `256 B`): `WFs/Phase_3/tlb_evict_{full,zoom}.png`, `tlb_evict.gtkw`
  * True LRU vs FIFO (touch page 1 → evict page 2): `WFs/Phase_3/tlb_lru_pattern_{full,zoom}.png`, `tlb_lru_pattern.gtkw`
  * PTW latency variant (`PTW_LAT=8`): `WFs/Phase_3/tlb_ptw_lat8_{full,zoom}.png`, `tlb_ptw_lat8.gtkw`
  * TLB disabled bypass (`TLB_ENABLE=0`): `WFs/Phase_3/tlb_disabled_{full,zoom}.png`, `tlb_disabled.gtkw`
  * Branch mispredict held during PTW stall: `WFs/Phase_3/tlb_mispred_stall_{full,zoom}.png`, `tlb_mispred_stall.gtkw`
  * Exceptions coinciding with TLB miss stall: `WFs/Phase_3/Phase_3_exc_tlb_stall.png`, `Results/phase3_tlb_stall_excDOTs_PASS.png`

### 3.3 Explicit AI Usage (Phase 3)
* **Data Cache:** No separate verbatim cache AI transcript was attached to the repository (abridged note kept as-is; verified via `tb_cache.sv` and `phase3_{spatial,temporal,conflict}.s`).
* **Data TLB & PTW (PR #12 + waveform follow-up):**
  * **What was asked:** Implement the parameterized data-side TLB (`rtl/tlb.sv`), single-level PTW in `rtl/mem_stage.sv`, standalone `tb/tb_tlb.sv`, full-core tests, and report-quality TLB waveforms (`sw/render_tlb_waveforms.py`).
  * **What AI produced:** `rtl/tlb.sv`, PTW integration in `rtl/mem_stage.sv`, `tb/tb_tlb.sv`, `phase3_tlb_{hit_miss,evict,stall_exc,mispred_stall,lru_pattern}.s`, `WFs/Phase_3/tlb_*.{png,gtkw}`.
  * **How we verified / corrected it:** Passed `tb_tlb`, `tb_cache`, and full 44-test regression against `sw/golden_model.py` (`TLB_ENABLE=0/1`); verified true LRU vs FIFO (`Hits=2, Misses=6`); visually inspected generated 300 DPI waveforms.

---

## 4. Bonus: Assertions & Functional Coverage

### 4.1 Pipeline Invariants & Assertions (`rtl/pipeline_checker.sv`, `` `ifndef SYNTHESIS ``)
All simulation-only pipeline invariant assertions are consolidated in `rtl/pipeline_checker.sv` (instantiated from `rtl/core_top.sv` under `` `ifndef SYNTHESIS `` and gated by `ENABLE_ASSERTIONS`, controllable via `make ASSERTIONS=1|0`). `TRAP:` logging stays active whenever `` `ifndef SYNTHESIS `` so `sw/run_test.py` can always verify `mepc_q`/`mcause_q`. Verified **0 warnings** with both `-Wall` and `-DSYNTHESIS -Wall`.

| # | Group | What it checks | `file:line` |
| :---: | :--- | :--- | :--- |
| 1 | PC | `if_pc[1:0] == 2'b00` (word-aligned fetch PC) | `rtl/pipeline_checker.sv:120` |
| 2 | Regfile | `id_rs1_addr == 0` always reads `0` | `rtl/pipeline_checker.sv:124` |
| 3 | Regfile | `id_rs2_addr == 0` always reads `0` | `rtl/pipeline_checker.sv:126` |
| 4 | WB | `wb_rd_we` never asserts on invalid `memwb_valid_q` | `rtl/pipeline_checker.sv:128` |
| 5 | Trap | `trap_taken_ex` never asserts during `mem_stall` | `rtl/pipeline_checker.sv:132` |
| 6 | Trap | No `trap_ex`/`fetch_misaligned_ex` on invalid `ID/EX` | `rtl/pipeline_checker.sv:134` |
| 7 | Trap | Legal `mcause_q ∈ {0, 2, 4, 6, 11}` | `rtl/pipeline_checker.sv:138` |
| 8 | Trap | Word-aligned `mepc_q` whenever `mcause_q != 0` | `rtl/pipeline_checker.sv:141` |
| 9 | Trap | No back-to-back trap (`!(trap_ex || fetch_misaligned_ex)` on `trap_taken_q`) | `rtl/pipeline_checker.sv:143` |
| 10 | Trap | Trapping `EX` instruction squashed in `EX/MEM` (no `valid`/`rw`/`mw`/`mr`) | `rtl/pipeline_checker.sv:148` |
| 11 | Flush | `redirect_ex` (with `!mem_stall`) flushes `IF/ID` and `ID/EX` next cycle | `rtl/pipeline_checker.sv:155` |
| 12 | Stall | `IF/ID` valid and PC hold during `mem_stall` | `rtl/pipeline_checker.sv:162` |
| 13 | Stall | `ID/EX` valid and PC hold during `mem_stall` | `rtl/pipeline_checker.sv:165` |
| 14 | Stall | `EX/MEM` valid and `pc4` hold during `mem_stall` | `rtl/pipeline_checker.sv:168` |
| 15 | Stall | `mepc_q` and `mcause_q` hold during `mem_stall` | `rtl/pipeline_checker.sv:171` |
| 16 | Stall | `MEM/WB` drains bubble (`!memwb_valid_q && !wb_rd_we`) during `mem_stall` | `rtl/pipeline_checker.sv:173` |
| 17 | BP | `idex_pred_taken_q` never reaches `EX` on a non-branch | `rtl/pipeline_checker.sv:178` |
| 18 | BP | `bp_update_en` never asserts with `trap_ex`, `fetch_misaligned_ex`, or `mem_stall` | `rtl/pipeline_checker.sv:180` |
| 19 | BP | `bp_update_en` never asserts on invalid or non-branch `ID/EX` | `rtl/pipeline_checker.sv:183` |
| 20 | Mem | `dmem_we` never asserts on invalid `EX/MEM` slot | `rtl/pipeline_checker.sv:188` |
| 21 | Mem | `dmem_we` only asserts in cache `S_WRITEBACK` (`2'b01`, includes dirty load-miss eviction) | `rtl/pipeline_checker.sv:190` |
| 22 | Mem | `dmem_we` never asserts on a non-writeback load (overlaps #21) | `rtl/pipeline_checker.sv:193` |
| 23 | TLB | `dmem_we` never asserts during TLB miss or fault | `rtl/pipeline_checker.sv:195` |

**Elaboration parameter guards (`$fatal` in `generate`):**
* `rtl/branch_predictor.sv`: power-of-2 `ENTRIES >= 2`.
* `rtl/cache.sv`: `ASSOC ∈ {1, 2}`, power-of-2 `NUM_SETS >= 1`, `BLOCK_SIZE >= 4`.
* `rtl/mem_stage.sv`: `MEM_LAT >= 1`, `PTW_LAT >= 1`.
* `rtl/tlb.sv`: `ENTRIES >= 2`, `4 <= PAGE_BITS <= 20`.

**Fault-injection evidence (3 distinct assertions triggered on `/tmp` scratch copies; default RTL untouched):**
1. Disable `ID/EX` flush (`rtl/core_top.sv`: `else if (redirect_ex || bubble_ex)` → `else if (bubble_ex)` on `tb/programs/phase2_exc_two_in_flight.s`):
   ```text
   EXIT=134
   [55000] %Fatal: pipeline_checker.sv:155: Assertion failed in TOP.tb_core.dut.pipeline_checker_inst: [ASSERT cyc=4] redirect_ex failed to flush IF/ID (0) and ID/EX (1)
   ```
2. Remove `EX/MEM` trap kill (`rtl/core_top.sv`: `idex_valid_q && !trap_ex` → `idex_valid_q` on `tb/programs/phase2_exc_store_misaligned.s`):
   ```text
   EXIT=134
   [355000] %Fatal: pipeline_checker.sv:148: Assertion failed in TOP.tb_core.dut.pipeline_checker_inst: [ASSERT cyc=34] trapping instr leaked into EX/MEM (valid=1 rw=0 mw=0 mr=0)
   ```
3. Remove `!mem_stall` from `bp_update_en` (`rtl/core_top.sv`: `&& !trap_ex && !fetch_misaligned_ex && !mem_stall;` → `&& !trap_ex && !fetch_misaligned_ex;` on `tb/programs/phase2_branch_stall.s`):
   ```text
   EXIT=134
   [645000] %Fatal: pipeline_checker.sv:180: Assertion failed in TOP.tb_core.dut.pipeline_checker_inst: [ASSERT cyc=63] bp_update_en asserted during trap/misaligned/stall (PC=0x0000007c)
   ```

### 4.2 Functional Coverage Results (Verilator 5.020 `--coverage`)
* **Methodology:** Verilator 5.020 does not support SystemVerilog `covergroup` (`%Error-UNSUPPORTED`), so `rtl/func_coverage.sv` (`` `ifndef SYNTHESIS ``) implements **44 functional bins** across instruction classes (11), hazards (5), branch predictor (11), exceptions (7), cache (6), and TLB (4) using both immediate `cover()` statements (`--coverage-user`) and a 44-bit sticky vector (`bins_seen_q`) printed at simulation end by `tb/tb_core.sv`. Coverage `.dat` files are flushed in a `` `ifdef VERILATOR `` `final` block guarded by C++ `#if VM_COVERAGE`.
* **Commands to reproduce:**
  ```bash
  make coverage        # builds 6 configs (bp1_e64, bp0_e64, bp1_e4, ca2, tlb4, tlb0) and runs all 44 .s tests (264 runs)
  make coverage-report # runs verilator_coverage merge/annotate and prints 44-bin + merged.dat breakdown
  ```
* **Before / After coverage progression:**

| Metric | Stage A (38 tests, 5 cfgs, 190 runs) | Stage B (42 tests, 5 cfgs, 210 runs) | Final (44 tests, 6 cfgs incl. `tlb0`, 264 runs) |
| :--- | :---: | :---: | :---: |
| Regression PASS | 190/190 | 210/210 | **264/264** |
| Functional bins (44-bin merged vector) | 43/44 (97.7%) | 44/44 (100.0%) | **44/44 (100.0%)** |
| `verilator_coverage` summary | 938/1139 (82.00%) | 964/1139 (84.00%) | **971/1139 (85.00%)** |
| `v_line` (`merged.dat`) | 259/297 (87.2%) | 270/297 (90.9%) | **287/321 (89.4%)* ** |
| `v_branch` (`merged.dat`) | 192/210 (91.4%) | 195/210 (92.9%) | **207/242 (85.5%)* ** |
| `v_toggle` (`merged.dat`) | 4991/7876 (63.4%) | 4996/7876 (63.4%) | **5283/8470 (62.4%)* ** |
| `v_user` (`merged.dat`, 3 specializations) | 119/132 (90.2%) | 119/132 (90.2%) | **119/132 (90.2%)** |

*\*Note: Adding `tlb0` (`TLB_ENABLE=0`) flipped `tlb.sv:111` (`ENABLE_TLB == 0`) from 0 → 44 hits and raised `verilator_coverage` to **85.00%**, while adding a new Verilator parameter specialization whose `ENABLE_TLB=1`-only lines (`mem_stage.sv:134,142`, `tlb.sv:115,143,150-158`) appear in the merged denominator. Adding `phase2_exc_illegal_rtype.s` and `phase2_exc_illegal_system.s` closed `id_stage.sv:75` (0 → 12 hits) and `id_stage.sv:202` (0 → 54/12 hits), bringing `id_stage.sv` line coverage to **37/38 (97.4%)**.*

* **Per-config breakdown (44 tests per config, 264 total):**

| Config | `v_line` | `v_branch` | `v_toggle` | `v_user` (`cover()`) |
| :--- | :---: | :---: | :---: | :---: |
| `bp1_e64` | 202/217 (93.1%) | 109/116 (94.0%) | 3603/5342 (67.4%) | 41/44 (93.2%) |
| `bp0_e64` | 196/217 (90.3%) | 106/116 (91.4%) | 3572/5342 (66.9%) | 34/44 (77.3%) |
| `bp1_e4` | 202/217 (93.1%) | 109/116 (94.0%) | 3609/5342 (67.6%) | 42/44 (95.5%) |
| `ca2` | 206/221 (93.2%) | 109/116 (94.0%) | 3611/5374 (67.2%) | 42/44 (95.5%) |
| `tlb4` | 202/217 (93.1%) | 110/116 (94.8%) | 3627/5362 (67.6%) | 42/44 (95.5%) |
| `tlb0` | 194/217 (89.4%) | 92/116 (79.3%) | 3564/5342 (66.7%) | 38/44 (86.4%) |

* **Merged per-module coverage (`merged.dat`, 264 runs):**

| Module | Line (`v_line`) | Branch (`v_branch`) | Toggle (`v_toggle`) |
| :--- | :---: | :---: | :---: |
| `rtl/if_stage.sv` | 7/7 (100.0%) | 2/2 (100.0%) | 128/229 (55.9%) |
| `rtl/id_stage.sv` | 37/38 (97.4%) | 8/8 (100.0%) | 367/381 (96.3%) |
| `rtl/ex_stage.sv` | 23/24 (95.8%) | 2/2 (100.0%) | 501/577 (86.8%) |
| `rtl/mem_stage.sv` | 34/36 (94.4%) | 52/64 (81.2%) | 934/1936 (48.2%) |
| `rtl/tlb.sv` | 36/45 (80.0%) | 34/48 (70.8%) | 229/347 (66.0%) |
| `rtl/cache.sv` | 38/42 (90.5%) | 48/52 (92.3%) | 480/974 (49.3%) |
| `rtl/hazard_unit.sv` | 7/7 (100.0%) | — | 48/48 (100.0%) |
| `rtl/branch_predictor.sv` | 25/33 (75.8%) | 9/12 (75.0%) | 173/399 (43.4%) |
| `rtl/wb_stage.sv` | 4/4 (100.0%) | — | 123/150 (82.0%) |
| `rtl/alu.sv` | 12/14 (85.7%) | — | 100/100 (100.0%) |
| `rtl/regfile.sv` | 10/10 (100.0%) | 2/2 (100.0%) | 113/113 (100.0%) |
| `rtl/core_top.sv` | 27/27 (100.0%) | 18/18 (100.0%) | 990/1331 (74.4%) |
| `rtl/dmem.sv` | 6/10 (60.0%) | 2/2 (100.0%) | 94/221 (42.5%) |
| `rtl/imem.sv` | 2/2 (100.0%) | — | 46/96 (47.9%) |
| `rtl/pipeline_checker.sv` | 5/6 (83.3%) | 4/4 (100.0%) | 223/529 (42.2%) |
| `rtl/func_coverage.sv` | 3/3 (100.0%) | 18/18 (100.0%) | 702/1005 (69.9%) |

* **Remaining uncovered lines and why:**
  * Compile-time parameter branches: `branch_predictor.sv:55,58,79-82` (`ENABLE_DYNAMIC == 0`), `mem_stage.sv:134,142` and `tlb.sv:115,143,150-158` (`ENABLE_TLB == 1` inside the `tlb0` specialization).
  * Defensive / unused defaults: `alu.sv:24-25` (`ALU_COPY_B` never decoded; `default`), `cache.sv:175,294` (unused FSM state `2'b11`), `ex_stage.sv:92` (branch `funct3` `default`, blocked by `id_stage.sv`), `id_stage.sv:113` (all 8 3-bit `funct3` values covered).
  * Word-only cache backing interface: `dmem.sv:44,46,55,58` (byte/halfword paths are unreachable behind `cache.sv`, which always issues 32-bit word requests).

### 4.3 Explicit AI Usage (Bonus)
* **What was asked:** Implement Verilator-compatible pipeline invariant assertions (`assert`) and functional coverage (`--coverage`), then close remaining easy coverage holes.
* **What AI produced:** `rtl/pipeline_checker.sv`, `rtl/func_coverage.sv`, `sw/cov_report.py`, `Makefile` `coverage`/`coverage-report` targets, and `phase1_cov_rv32i_ops.s`, `phase2_exc_illegal_{funct3,rtype,system}.s`. See `docs/ai_log.md` Entry 7 *(honest abridged summary — no fabricated verbatim prompts or replies)*.
* **How we verified / corrected it:** Fault-injection proved 3 distinct assertions fire; fixed `dmem_we` assertion for dirty `S_WRITEBACK` load-miss evictions, fixed `inst.ebreak` sampling edge, and fixed `#if VM_COVERAGE` for non-coverage builds.

---

## 5. Limitations & Design Scope

1. **Data-side TLB only (no iTLB / no `X` bit):** Only data loads and stores pass through `tlb_inst` (`rtl/mem_stage.sv:63-81`). Instruction fetches in `rtl/if_stage.sv:19-22` address `imem_inst` directly using `pc_q`, with no execute-permission (`X`) bit or instruction page fault (cause 12).
2. **Identity-refill PTW latency model:** The PTW in `rtl/mem_stage.sv:59-80,134-147` models a single-level walk with a configurable stall (`1` miss-detection cycle + `PTW_LAT` walk cycles) and refills with an identity mapping (`PPN = VPN`, `R = W = 1`), rather than reading page-table entries (PTEs) out of `dmem`. This preserves exact compatibility with the course `sw/golden_model.py`, which has no virtual-memory page-table layout or paging CSRs (`satp`/`mstatus`).
3. **Full-core page-fault traps out of scope (and verified current behavior if `tlb_fault == 1`):** Architectural RV32I page-fault traps (causes 13/15) are not wired from `mem_stage` into `core_top.sv`. `R`/`W` permission checking and `tlb_fault` generation are implemented in `rtl/tlb.sv:117` and verified standalone in `tb/tb_tlb.sv:121-129`. Today, if `tlb_fault` ever asserted in `core_top`, `mem_stage.sv:101` sets `cache_inst.req_valid = 0`; in `S_IDLE` with `!req_valid`, `rtl/cache.sv:129,138-139` returns `resp_ready = 1'b1` and `resp_rdata = 32'd0`, so `mem_stall` stays `0` (`mem_stage.sv:117`). Thus a faulting store would be **silently dropped**, a faulting load would **silently return `0x00000000`**, and `mem_stage.sv:148-151` would still increment `tlb_hit_count` — no trap occurs.
4. **No RISC-V CSRs:** `mepc_q` and `mcause_q` are internal registers only (`rtl/core_top.sv:264`), and `TRAP_VECTOR` is a compile-time parameter (default `0x100`). Unsupported `SYSTEM` instructions (e.g., `csrrs`) raise illegal-instruction trap (cause `2`).
5. **Word-only `dmem` backing interface & unused ALU enum:** `rtl/cache.sv` always transfers 32-bit aligned words to `rtl/dmem.sv`, leaving `dmem.sv`'s byte/halfword cases (`44,46,55,58`) unused behind the cache. `ALU_COPY_B` in `rtl/alu.sv:24` is never decoded.
6. **Assertion #22 overlaps #21:** In `rtl/pipeline_checker.sv`, line `193` (`dmem_we` on a non-writeback load) is subsumed by line `190` (`dmem_we` only in `S_WRITEBACK`).
7. **`TLB_ENABLE=0` coverage specialization:** Now included as a 6th `make coverage` config (`tlb0`), covering `tlb.sv:111` bypass while introducing `ENABLE_TLB=1`-only lines in the merged specialization denominator.
