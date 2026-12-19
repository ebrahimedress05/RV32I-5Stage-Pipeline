# RV32I 5-Stage Pipelined Processor

A 5-stage pipelined **RV32I** processor written in **SystemVerilog**, with data forwarding, a dynamic branch predictor, precise exceptions, a write-back data cache and a data TLB. Every feature is verified in **Verilator 5** against a Python golden model, and guarded by simulation-time assertions and functional coverage.

![SystemVerilog](https://img.shields.io/badge/HDL-SystemVerilog-1f6feb)
![Verilator](https://img.shields.io/badge/simulator-Verilator%205.0%2B-2ea043)
![ISA](https://img.shields.io/badge/ISA-RV32I-8957e5)
![Tests](https://img.shields.io/badge/test%20programs-40-brightgreen)
![Assertions](https://img.shields.io/badge/assertions-23-blue)
![Coverage](https://img.shields.io/badge/functional%20bins-44%2F44-brightgreen)

> Built for **EECG341 Advanced Processor Architecture** (Cairo University, Faculty of Engineering, EECE Department), starting from the [course skeleton](https://github.com/helmenier-cufe-fa26/eecg341-rv32i-core).

---

## Contents

- [Highlights](#highlights)
- [Quick start](#quick-start)
- [Architecture](#architecture)
- [Microarchitecture in detail](#microarchitecture-in-detail)
- [Configuration](#configuration)
- [Verification](#verification)
- [Results](#results)
- [Waveforms](#waveforms)
- [Repository layout](#repository-layout)
- [Documentation](#documentation)
- [Limitations](#limitations)
- [Team and credits](#team-and-credits)

---

## Highlights

| Area | What is implemented |
| :--- | :--- |
| **Pipeline** | Classic IF / ID / EX / MEM / WB with pipeline registers between every stage |
| **Hazards** | Independent per-operand forwarding from EX/MEM and MEM/WB (EX/MEM wins), 1-cycle load-use stall, write-first register file bypass, `x0` never forwarded |
| **Branch prediction** | 2-bit saturating BHT plus tagged BTB, 0-cycle penalty on a correct prediction, 2-cycle flush on a misprediction, switchable to static not-taken at build time |
| **Exceptions** | Precise traps for illegal instruction, `ecall`, misaligned load/store and misaligned fetch target, with `mepc`/`mcause` capture and a configurable trap vector |
| **Data cache** | Write-back, write-allocate, direct-mapped or 2-way set-associative (1-bit LRU), parameterized sets and line size |
| **Data TLB** | Fully associative, true LRU, per-entry R/W permissions, hardware page-table walker that stalls the pipeline |
| **Verification** | 40 assembly programs diffed against `sw/golden_model.py`, two standalone unit testbenches, 23 pipeline assertions, 44 functional-coverage bins, fault-injection evidence |
| **Quality gates** | 0 Verilator `-Wall` warnings, elaboration-time parameter guards, regression across 5 hardware configurations |

---

## Quick start

On Ubuntu 24.04 (native or WSL 2) with Verilator 5.0+, GCC 11+, GNU Make and Python 3.8+:

```bash
git clone https://github.com/ebrahimedress05/RV32I-5Stage-Pipeline.git
cd RV32I-5Stage-Pipeline

make test                                                 # default program: sample_hazards.s
make test PROGRAM=tb/programs/phase2_exc_ecall.s          # any program in tb/programs/
make test PROGRAM=tb/programs/phase3_conflict.s CACHE_ASSOC=2 MAX_CYCLES=2000
```

A passing run ends with a line like:

```text
PASS: tb/programs/phase2_exc_ecall.hex matches golden_model.py (3 retirements, 1 trap(s) checked).
```

Step by step, `make test` runs `sw/run_test.py`, which:

1. assembles the `.s` file to `.hex` with `sw/asm.py`,
2. builds and runs the Verilator model, producing `retire_log.txt` and `dump.vcd`,
3. runs the Python reference (`sw/golden_model.py`), producing `golden_log.txt`,
4. diffs the retirement traces and, for trapping programs, also checks every `(mepc, mcause)` pair against the golden model's traps.

Tool installation, VS Code setup and waveform viewing are covered in [`docs/SETUP.md`](docs/SETUP.md).

### Make targets

| Command | Purpose |
| :--- | :--- |
| `make test [PROGRAM=...] [MAX_CYCLES=...]` | Build, simulate and verify one program |
| `make build` | Build the Verilator model only |
| `make test-assoc2` | Run every program on the 2-way cache build |
| `make coverage` | Build the 5 coverage configurations and run all programs on each |
| `make coverage-report` | Merge the coverage data and print the per-file and per-bin summary |
| `make assemble PROGRAM=...` | Assemble a `.s` file to `.hex` |
| `make build TOP_MODULE=tb_cache` / `tb_tlb` | Build a standalone unit testbench (run `./obj_dir_tb_cache/Vtb_cache`) |
| `make clean` | Remove generated files |

To write your own test, add a `.s` file to `tb/programs/`, end it with `ebreak`, and run `make test PROGRAM=tb/programs/<name>.s`.

---

## Architecture

```mermaid
flowchart LR
    IF["<b>IF</b><br/>PC, imem<br/>BHT + BTB lookup"]
    ID["<b>ID</b><br/>decode, immgen<br/>regfile"]
    EX["<b>EX</b><br/>ALU, forward muxes<br/>branch resolve, trap detect"]
    MEM["<b>MEM</b><br/>TLB + PTW<br/>write-back cache, dmem"]
    WB["<b>WB</b><br/>writeback mux"]
    HZ{{"hazard_unit"}}

    IF -->|"IF/ID"| ID -->|"ID/EX"| EX -->|"EX/MEM"| MEM -->|"MEM/WB"| WB

    HZ -.->|"fwd_a_sel, fwd_b_sel"| EX
    HZ -.->|"stall / bubble (load-use)"| ID
    EX -.->|"mispredict, jump, trap: redirect + flush"| IF
    EX -.->|"predictor update"| IF
    MEM -.->|"mem_stall"| IF
    WB -.->|"write-first bypass"| ID
```

Each stage is its own module under [`rtl/`](rtl); [`rtl/core_top.sv`](rtl/core_top.sv) owns the pipeline registers and the control that ties the stages together.

---

## Microarchitecture in detail

### Hazard handling ([`rtl/hazard_unit.sv`](rtl/hazard_unit.sv), [`rtl/regfile.sv`](rtl/regfile.sv))

- **Forwarding.** Each source operand has its own select (`fwd_a_sel`, `fwd_b_sel`). A match on EX/MEM (`2'b01`) takes priority over MEM/WB (`2'b10`). Writes to `x0` are never forwarded.
- **Load-use stall.** If the instruction in EX is a load whose destination matches a source of the instruction in ID, `stall_if`, `stall_id` and `bubble_ex` assert for one cycle, after which the loaded value is forwarded.
- **Register file bypass.** The register file is write-first, so a value being written back in the same cycle is visible to the reader in ID. This covers the third (3-cycle) RAW distance without a forwarding path.
- **Store data** is forwarded as well, so a `sw` immediately after the producer of its data stays correct.

### Control flow and branch prediction ([`rtl/branch_predictor.sv`](rtl/branch_predictor.sv))

- **Structure.** A 2-bit saturating-counter BHT (initial state weakly not-taken) and a direct-mapped, tagged BTB (valid bit, upper PC tag, 32-bit target). `BP_ENTRIES` must be a power of two.
- **Predict in IF, resolve in EX.** A branch is predicted taken only on `btb_hit && bht[idx][1]`, so a correct prediction costs zero cycles. EX compares the real outcome and target with the prediction; on a mismatch it raises `branch_mispred`, flushes IF/ID and ID/EX (a **2-cycle penalty**) and restarts fetch from the correct target or `PC+4`.
- **Static mode.** `BP_DYNAMIC=0` turns the predictor into always-not-taken for a clean CPI baseline.
- **Jumps** (`jal`, `jalr`) resolve in EX with the same flush mechanism.
- Predictor state is only updated for real branches that actually retire: updates are blocked while the pipeline is stalled and for any branch that traps.

### Precise exceptions (`rtl/core_top.sv`, `rtl/ex_stage.sv`, `rtl/id_stage.sv`)

There are no CSR instructions: `mepc` and `mcause` are internal registers, observable in simulation through the `TRAP:` log line.

| Cause (`mcause`) | Condition | Detected in |
| :---: | :--- | :--- |
| `0` | Taken jump or branch to a target that is not word-aligned | EX (the jump itself retires, the fetch of its target traps) |
| `2` | Illegal instruction, including reserved `funct3` and `funct7` encodings (for example `slli` with a bad `funct7`) | ID, carried to EX as a cause tag |
| `4` | Load address misaligned | EX |
| `6` | Store address misaligned | EX |
| `11` | `ecall` | ID, carried to EX as a cause tag |

- A trap in EX **squashes the faulting instruction** (no register or memory write), flushes IF/ID and ID/EX, and redirects fetch to `TRAP_VECTOR` (default `0x100`).
- `mepc` and `mcause` are captured **once**, and not while the memory system is stalling the pipeline.
- Wrong-path instructions have a zeroed control word, so an instruction in a branch shadow can never trap.
- If two exceptions are in flight, the older one wins and the younger is flushed.
- The misaligned-fetch check uses the branch's **actual** outcome rather than the predicted redirect, so the BTB can never learn a misaligned target and silently skip the trap on a second execution. Branches that trap do not update the predictor.

### Memory hierarchy ([`rtl/cache.sv`](rtl/cache.sv), [`rtl/tlb.sv`](rtl/tlb.sv), [`rtl/mem_stage.sv`](rtl/mem_stage.sv))

- **Data cache.** Write-back, write-allocate. Default geometry is 16 sets × 16-byte lines (4 words per line); `CACHE_ASSOC=1` is direct-mapped and `CACHE_ASSOC=2` is 2-way with 1-bit LRU. A miss refills the line one word per `MEM_LAT` (default 4) cycles and writes back a dirty victim first. The pipeline stalls through `mem_stall` while the cache works.
- **Data TLB.** Fully associative (default 8 entries, 4 KB pages) with valid, VPN, PPN and R/W bits, true LRU replacement via a rank array, and update-in-place for a duplicate VPN. `TLB_ENABLE=0` bypasses it.
- **Page-table walker.** A single-level walker stalls the pipeline on a miss: 1 detection cycle plus `PTW_LAT` (default 4) walk cycles, 5 cycles in total. It refills an identity mapping (`PPN = VPN`, `R = W = 1`) so the architectural results still match the golden model. A permission fault from the TLB blocks the cache request.
- The instruction side uses an ideal memory (`imem`, 4096 words); data memory (`dmem`) is 16 KB behind the cache.

---

## Configuration

Hardware parameters are plain Make variables. They are passed to Verilator as `-G` overrides, and each distinct combination builds into its own `obj_dir_*` directory, so configurations never overwrite one another.

| Variable | Default | Meaning |
| :--- | :---: | :--- |
| `BP_DYNAMIC` | `1` | `1` = 2-bit BHT + BTB, `0` = static not-taken |
| `BP_ENTRIES` | `64` | BHT/BTB entries (power of two) |
| `CACHE_ASSOC` | `1` | `1` = direct-mapped, `2` = 2-way LRU |
| `TLB_ENABLE` | `1` | `0` bypasses the TLB |
| `TLB_ENTRIES` | `8` | TLB entries (at least 2) |
| `TLB_PAGE_BITS` | `12` | log2 of the page size (4 to 20) |
| `PTW_LAT` | `4` | Page-walk latency in cycles (at least 1) |
| `TRAP_VECTOR` | `0x100` | Exception handler address (shared with `sw/run_test.py`) |
| `ASSERTIONS` | `1` | `0` removes the pipeline checker from the build |
| `PROGRAM` | `tb/programs/sample_hazards.s` | Program to run |
| `MAX_CYCLES` | `1000` | Simulation cycle limit |

```bash
make test PROGRAM=tb/programs/phase2_bp_loop.s BP_DYNAMIC=0              # static baseline
make test PROGRAM=tb/programs/phase3_tlb_evict.s TLB_ENTRIES=4 TLB_PAGE_BITS=8 MAX_CYCLES=2000
```

Invalid parameter values are rejected at elaboration with `$fatal` guards (for example a non-power-of-two `BP_ENTRIES`, `ASSOC` outside `{1, 2}`, or `PTW_LAT < 1`) instead of failing quietly in simulation.

---

## Verification

### Methodology

```text
 .s program ──▶ sw/asm.py ──▶ .hex ──▶ Verilator RTL  ──▶ retire_log.txt + TRAP lines + dump.vcd
                                  └──▶ sw/golden_model.py ──▶ golden_log.txt
                                                   └── trace diff + (mepc, mcause) check ──▶ PASS / FAIL
```

1. **Golden-model co-simulation.** Every program retires through the RTL and through an independent Python RV32I model; the retirement traces must match exactly. For trapping programs the runner derives the expected `(mepc, mcause)` from the golden model's trap objects and compares them with the RTL.
2. **Directed test programs.** 40 assembly programs in [`tb/programs/`](tb/programs) target one behaviour each (see the table below).
3. **Unit testbenches.** [`tb/tb_cache.sv`](tb/tb_cache.sv) and [`tb/tb_tlb.sv`](tb/tb_tlb.sv) exercise the cache and TLB on their own, including non-identity remaps, permission faults, LRU eviction, duplicate VPNs, reset and bypass.
4. **Assertions.** [`rtl/pipeline_checker.sv`](rtl/pipeline_checker.sv) holds 23 simulation-only pipeline invariants (compiled out with `SYNTHESIS` or `ASSERTIONS=0`).
5. **Functional coverage.** [`rtl/func_coverage.sv`](rtl/func_coverage.sv) defines 44 bins; Verilator 5.020 does not support `covergroup`, so the bins are built from `cover()` statements plus a sticky bit vector.
6. **Fault injection.** Three deliberate RTL bugs (see [the report](docs/report_template.md)) each trip a distinct assertion, which shows the checkers do detect real faults. A further set of mutations of the trap logic is caught by the `mepc`/`mcause` check.

### Test programs

| Group | Programs | What they cover |
| :--- | :--- | :--- |
| Baseline | `phase0_basic`, `sample_hazards`, `sample_branch` | Hazard-free datapath, mixed hazards, a basic loop |
| Hazards and forwarding | `phase1_fwd_exmem`, `phase1_fwd_memwb`, `phase1_both_operands`, `phase1_priority`, `phase1_load_use`, `phase1_store_data`, `phase1_x0`, `phase1_store_subword_mask`, `phase1_cov_rv32i_ops` | Each forwarding path, EX/MEM priority, both operands at once, load-use stall, store-data forwarding, `x0`, `sb`/`sh` masking, full RV32I operation coverage |
| Branches and flush | `phase2_branch_{edge,flush,fwd,stall,types}`, `phase2_jal_jalr` | All six branch types, boundary compares, forwarding into branches, stalls, `jal`/`jalr`, branch-shadow poisoning |
| Branch prediction | `phase2_bp_{loop,nested,alternating,alias_stress}` | Steady loop, nested loops, alternating pattern, forced BTB/BHT aliasing |
| Exceptions | `phase2_exc_{ecall,illegal,illegal_shift,illegal_funct3,fetch_misaligned,branch_misaligned,store_misaligned,misaligned_mix,wrongpath,two_in_flight,load_use,cache_miss}` | Every cause, repeated misaligned branch, traps on the wrong path, two exceptions in flight, a trap after a load-use stall, traps during a cache miss, a fault inside the handler |
| Memory system | `phase3_{spatial,temporal,conflict}`, `phase3_tlb_{hit_miss,evict,stall_exc}` | Spatial and temporal locality, conflict misses, TLB cold miss and hits, forced TLB eviction, a trap during a TLB stall |

### Regression

All 40 programs pass on every hardware configuration the project exercises: `BP_DYNAMIC=0/1` × `BP_ENTRIES=64/4` (TLB on), `BP_DYNAMIC=0/1` with the TLB off, `CACHE_ASSOC=2`, and `ASSERTIONS=0`. `make coverage` additionally builds five coverage configurations (including a 4-entry, 256-byte-page TLB) and runs all 40 programs on each, 200 runs in total, all passing. The build has **0 Verilator `-Wall` warnings**, also with `-DSYNTHESIS`. Exact commands, per-test cycle counts and the coverage before/after table are in [`docs/report_template.md`](docs/report_template.md).

### Assertions and coverage

| Group | Invariants (examples) |
| :--- | :--- |
| PC and regfile | Word-aligned fetch PC; `x0` always reads 0 |
| Writeback | No register write from an invalid MEM/WB slot |
| Traps | Legal `mcause`, aligned `mepc`, no back-to-back trap, faulting instruction squashed in EX/MEM, no trap capture during a stall |
| Flush and stall | A redirect flushes IF/ID and ID/EX; every stage holds its state during `mem_stall` |
| Branch predictor | No predictor update on a trap, a stall, or a non-branch |
| Memory | No data-memory write from an invalid slot, outside a cache write-back, or during a TLB miss or fault |

Functional coverage reaches **44 of 44 bins**: 11 instruction classes, 5 hazards, 11 branch-predictor events, 7 exception events, 6 cache events and 4 TLB events. After closing the last bin the merged Verilator line coverage was 90.9% and branch coverage 92.9%; the remaining gaps are parameter-dependent code that a single configuration cannot reach. Reproduce with `make coverage && make coverage-report`.

---

## Results

All figures below were measured with Verilator 5.020 on `main` at commit `09bf915` with the default configuration (`BP_ENTRIES=64`, `CACHE_ASSOC=1`, `TLB_ENABLE=1`, 8 entries, 4 KB pages). CPI is cycles per retired instruction. Per-test tables are in [`docs/report_template.md`](docs/report_template.md).

### Branch prediction: static not-taken vs dynamic 2-bit + BTB

| Benchmark | Static cycles | Static CPI | Static mispredict | Dynamic cycles | Dynamic CPI | Dynamic mispredict |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| `phase2_bp_loop` | 255 | 1.66 | 98.0% | **161** | **1.05** | 4.0% |
| `phase2_bp_nested` | 264 | 1.58 | 87.0% | **188** | **1.13** | 16.7% |
| `phase2_bp_alternating` | 196 | 1.70 | 78.0% | **144** | **1.25** | 26.0% |
| `phase2_bp_alias_stress` | 77 | 2.14 | 95.0% | **45** | **1.25** | 15.0% |

On a steady loop the dynamic predictor removes about **37% of the cycles** and brings CPI from 1.66 to 1.05, close to the ideal of 1. The alias-stress program shows the cost of a small table: with only 4 entries the same code falls back to 77 cycles and a 95% mispredict rate because the branches evict each other from the BTB.

### Memory hierarchy

| Program | Config | Cache hit rate | TLB hit rate | CPI |
| :--- | :--- | :---: | :---: | :---: |
| `phase3_spatial` | direct-mapped | 75.0% | 93.8% | 3.79 |
| `phase3_temporal` | direct-mapped | 95.0% | 95.0% | 2.12 |
| `phase3_conflict` | direct-mapped | 0.0% | 95.0% | 12.57 |
| `phase3_conflict` | **2-way LRU** | **90.0%** | 95.0% | **2.62** |
| `phase3_tlb_evict` | TLB 8 × 4 KB | 0.0% | 90.0% | 16.14 |
| `phase3_tlb_evict` | TLB 4 × 256 B | 0.0% | 0.0% | 18.29 |

Two behaviours stand out. The conflict program thrashes a direct-mapped cache (0% hits) but fits comfortably in the 2-way cache, which takes CPI from 12.57 to 2.62. Shrinking the TLB and its page size turns a 90% TLB hit rate into 0% and pushes TLB stall cycles from 5 to 50.

---

## Waveforms

Waveform captures live in [`WFs/`](WFs) and PASS screenshots in [`Results/`](Results). A few examples:

| Exception: `ecall` trap and redirect | Branch predictor: dynamic hits | Cache: clean miss and refill |
| :---: | :---: | :---: |
| ![ecall trap](WFs/Phase_2/Phase_2_exc_ecall.png) | ![dynamic hits](WFs/Phase_2/bp_dynamic_hits.png) | ![clean miss refill](WFs/Phase_3/phase3_wf1_clean_miss_refill.png) |

To capture your own, run a program and open `dump.vcd` (see [`docs/SETUP.md`](docs/SETUP.md#3-viewing-waveforms)). [`WFs/Phase_3/README.md`](WFs/Phase_3/README.md) lists the exact commands and GTKWave save files for the TLB captures.

---

## Repository layout

```text
.
├── rtl/
│   ├── rv32i_pkg.sv           # shared enums and the ctrl_t control struct
│   ├── if_stage.sv            # fetch
│   ├── id_stage.sv            # decode, immediate generation, illegal-instruction detection
│   ├── ex_stage.sv            # ALU, forwarding muxes, branch/jump resolution
│   ├── mem_stage.sv           # TLB, page-table walker and data cache
│   ├── wb_stage.sv            # writeback
│   ├── hazard_unit.sv         # forwarding selects and load-use stall
│   ├── branch_predictor.sv    # 2-bit BHT + tagged BTB
│   ├── cache.sv               # write-back data cache (direct-mapped / 2-way)
│   ├── tlb.sv                 # fully associative data TLB
│   ├── regfile.sv, alu.sv     # register file (write-first) and ALU
│   ├── imem.sv, dmem.sv       # ideal instruction memory, backing data memory
│   ├── pipeline_checker.sv    # 23 simulation-only assertions
│   ├── func_coverage.sv       # 44 functional-coverage bins
│   └── core_top.sv            # pipeline registers, flush/stall/trap control, top level
├── tb/
│   ├── tb_core.sv             # full-core testbench (retire log, VCD, statistics)
│   ├── tb_cache.sv            # cache unit testbench
│   ├── tb_tlb.sv              # TLB unit testbench
│   └── programs/              # 40 assembly test programs
├── sw/
│   ├── asm.py                 # RV32I assembler (.s to .hex)
│   ├── golden_model.py        # reference RV32I simulator with trap model
│   ├── run_test.py            # assemble + simulate + diff + trap check
│   └── cov_report.py          # coverage runner and summarizer
├── docs/
│   ├── SETUP.md               # tools, VS Code, waveform viewing, Git workflow
│   ├── report_template.md     # final report with measured results
│   ├── ai_log.md              # AI usage log
│   └── ai_log_bp.md           # AI usage log for the branch predictor
├── WFs/                       # waveform screenshots and GTKWave save files
├── Results/                   # PASS screenshots
└── Makefile                   # Verilator 5 build, test and coverage targets
```

---

## Documentation

| Document | Contents |
| :--- | :--- |
| [`docs/report_template.md`](docs/report_template.md) | Final report: design summary, per-test results, CPI and hit-rate tables, assertion list, coverage closure |
| [`docs/SETUP.md`](docs/SETUP.md) | Toolchain installation, repository access, VS Code, viewing waveforms, Git workflow |
| [`docs/ai_log.md`](docs/ai_log.md), [`docs/ai_log_bp.md`](docs/ai_log_bp.md) | Prompts, outputs and how each AI-assisted result was verified or corrected |
| [`WFs/Phase_3/README.md`](WFs/Phase_3/README.md) | How to reproduce the cache and TLB waveforms |

---

## Limitations

- **ISA scope.** RV32I only: no M, A or C extensions, no CSR instructions and no privilege modes. `mepc` and `mcause` are internal registers and the trap vector is a build-time constant.
- **Exception set.** Follows the golden model: illegal instruction, `ecall`, misaligned load/store and misaligned jump target. There is no `mret`.
- **Page faults.** RV32I page-fault causes (13 and 15) are not wired into the core because the course specification defines neither a PTE format nor those causes. The TLB's `tlb_fault` output is verified in `tb/tb_tlb.sv` and blocks the cache request.
- **Instruction side.** There is an ideal instruction memory, with no instruction cache and no instruction TLB.
- **Page table.** The walker is single-level and refills an identity mapping.
- **Simulation only.** The design is verified in simulation; it has not been synthesized or placed on an FPGA, and assertions, coverage and `TRAP:` logging are compiled out under `SYNTHESIS`.

---

## Team and credits

Developed by the project team through pull requests on this repository; see the [contributors graph](https://github.com/ebrahimedress05/RV32I-5Stage-Pipeline/graphs/contributors) and the commit history. Per-feature authorship and the AI-assistance disclosure are recorded in [`docs/ai_log.md`](docs/ai_log.md) and [`docs/ai_log_bp.md`](docs/ai_log_bp.md).

Based on the starter skeleton from [`helmenier-cufe-fa26/eecg341-rv32i-core`](https://github.com/helmenier-cufe-fa26/eecg341-rv32i-core).
