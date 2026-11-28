# RV32I 5-Stage Pipelined Processor

A 5-stage pipelined **RV32I** processor in **SystemVerilog**, verified with **Verilator 5** against a Python golden model.

**ISA:** RV32I · **Toolchain:** SystemVerilog + Verilator 5.0+ + Python 3

> Based on the starter skeleton from [`helmenier-cufe-fa26/eecg341-rv32i-core`](https://github.com/helmenier-cufe-fa26/eecg341-rv32i-core).

---

## Table of Contents

1. [Installation & Environment Setup](#1-installation--environment-setup)
2. [Getting the Project & Opening It in VS Code](#2-getting-the-project--opening-it-in-vs-code)
3. [Building, Running & Testing](#3-building-running--testing)
4. [Viewing Waveforms](#4-viewing-waveforms)
5. [Git Workflow](#5-git-workflow)
6. [Repository Layout](#6-repository-layout)

---

## Overview

Each of the five pipeline stages lives in its own module under `rtl/`. Designs are verified by running assembly programs on both the Verilator RTL simulation and a Python reference model, then diffing their retirement traces.

```
 ┌────┐   ┌────┐   ┌────┐   ┌─────┐   ┌────┐
 │ IF │ → │ ID │ → │ EX │ → │ MEM │ → │ WB │
 └────┘   └────┘   └────┘   └─────┘   └────┘
 fetch    decode   ALU +    data      register
          + imm    forward  memory    writeback
```

**Verification flow:** `.s` program → `sw/asm.py` → `.hex` → Verilator RTL (`retire_log.txt`, `dump.vcd`) ⇄ `sw/golden_model.py` (`golden_log.txt`) → trace diff → **PASS / FAIL**.

<!-- Phase sections (Phase 0–3, Bonus) are added below as each phase is completed. -->

---

## 1. Installation & Environment Setup

Development is done in **Ubuntu 24.04** (WSL 2 on Windows, or native Linux). Older releases such as 22.04 ship Verilator 4.x, which does not support `--binary --timing`.

### 1.1 Required tools

| Tool | Purpose | Requirement |
| ---- | ------- | ----------- |
| **Ubuntu 24.04** (WSL 2 or native) | Development environment | Required |
| **Verilator** | Compiles and simulates SystemVerilog | **5.0+** |
| **g++ / build-essential** | Builds the generated C++ model | GCC 11+ (C++20) |
| **GNU Make** | Runs build and test targets | Required |
| **Python 3** | Assembler, golden model, test runner | 3.8+ |
| **Git** | Version control | Required |
| **GitHub CLI (`gh`)** | GitHub authentication | Recommended |
| **Visual Studio Code** | Editor (runs on Windows, connects to WSL) | Recommended |
| **GTKWave** or **WaveTrace** | Waveform viewing | One of them |

### 1.2 Install Ubuntu 24.04 on WSL (Windows only)

In **PowerShell as Administrator**:

```powershell
wsl --install -d Ubuntu-24.04
wsl -l -v                    # VERSION must be 2 (else: wsl --set-version Ubuntu-24.04 2)
```

Reboot if prompted, then open **Ubuntu 24.04** from the Start Menu and create your Linux username and password.

### 1.3 Install and verify the toolchain

In the Ubuntu terminal:

```bash
sudo apt update
sudo apt install -y verilator build-essential make git python3 gtkwave gh

verilator --version          # must report 5.0 or higher (e.g. 5.020)
g++ --version                # GCC 11 or higher
make --version && python3 --version && git --version
```

### 1.4 Configure Git

Use the **same email** as your GitHub account so commits are attributed to you:

```bash
git config --global user.name  "Your Full Name"
git config --global user.email "your-github-email@example.com"
git config --global init.defaultBranch main
git config --global pull.rebase true
```

### 1.5 Authenticate with GitHub

GitHub no longer accepts passwords for Git operations. Log in once with the GitHub CLI:

```bash
gh auth login        # GitHub.com → HTTPS → Yes (authenticate Git) → Login with a web browser
gh auth status       # verify
```

Copy the one-time code, open <https://github.com/login/device>, paste it, and approve.

> If the terminal prints `xdg-open ... not found`, ignore it and open the URL manually in your Windows browser.

### 1.6 Install VS Code and extensions

Install **VS Code on Windows** (not inside WSL), then install these extensions (`Ctrl+Shift+X`):

| Extension | Publisher | Purpose |
| --------- | --------- | ------- |
| **WSL** | Microsoft | Edit files inside Ubuntu |
| **Verilog-HDL/SystemVerilog/Bluespec SystemVerilog** | `mshr-h` | Syntax highlighting and autocomplete |
| **WaveTrace** | `wavetrace` | View `dump.vcd` inside VS Code |

> After connecting to WSL, any extension showing **Install in WSL: Ubuntu-24.04** must be installed there too (WaveTrace and the SystemVerilog extension). Then run **Developer: Reload Window** (`Ctrl+Shift+P`).

---

## 2. Getting the Project & Opening It in VS Code

### 2.1 Clone the repository

Always work in the **Linux filesystem** (`~`), never under `/mnt/c/...`; it is faster and avoids line-ending and permission problems. The repository owner must first add you as a **Collaborator** (*Settings → Collaborators*).

```bash
mkdir -p ~/eecg341 && cd ~/eecg341
git clone https://github.com/ebrahimedress05/RV32I-5Stage-Pipeline.git
cd RV32I-5Stage-Pipeline
```

The instructor's repository is connected as `upstream` (owner only). Check, add if missing, and pull updates with:

```bash
git remote -v                # expect origin and upstream
git remote add upstream https://github.com/helmenier-cufe-fa26/eecg341-rv32i-core.git
git fetch upstream
git merge upstream/main
```

### 2.2 Open the project in VS Code (connected to WSL)

| Option | Steps |
| ------ | ----- |
| **A (recommended)** | In the Ubuntu terminal: `cd ~/eecg341/RV32I-5Stage-Pipeline && code .` |
| **B** | `Ctrl+Shift+P` → **WSL: Connect to WSL** → **File → Open Folder** → `/home/<your-user>/eecg341/RV32I-5Stage-Pipeline` |
| **C** | **File → Open Recent** → pick the entry marked `[WSL: Ubuntu-24.04]` |

Confirm that the bottom-left corner shows **`WSL: Ubuntu-24.04`**. Open the integrated terminal with `` Ctrl+` ``; it should be a `bash` prompt inside Ubuntu.

---

## 3. Building, Running & Testing

Run all commands from the repository root.

| Command | Description |
| ------- | ----------- |
| `make test` | Build the RTL and run the default test (`tb/programs/sample_hazards.s`) |
| `make test PROGRAM=tb/programs/<name>.s` | Assemble, simulate, and verify any assembly program |
| `make clean` | Remove generated build files and waveforms |

`make test` runs `sw/run_test.py`, which:

1. Assembles the `.s` file into a `.hex` program (`sw/asm.py`).
2. Builds and runs the Verilator simulation, producing `retire_log.txt` and `dump.vcd`.
3. Runs the reference simulator (`sw/golden_model.py`), producing `golden_log.txt`.
4. Diffs the two logs and prints **`PASS`** or **`FAIL`**.

**Writing your own test:** create a `.s` file in `tb/programs/`, end it with `ebreak`, then run `make test PROGRAM=tb/programs/<name>.s`.

---

## 4. Viewing Waveforms

Every simulation writes **`dump.vcd`** to the repository root.

### 4.1 WaveTrace (inside VS Code)

1. Run `make test`.
2. In the **Explorer** (`Ctrl+Shift+E`), double-click **`dump.vcd`**.
3. Click **Add Signals**, expand the top-level testbench module, select signals, and confirm.
4. Click **Zoom Fit** (bottom toolbar) to fit the simulation on screen.
5. After re-running `make test`, click **Refresh** in WaveTrace to reload the file.

> WaveTrace is free for up to **8 unique signals**. Use GTKWave for larger views.

### 4.2 GTKWave (external viewer)

```bash
gtkwave dump.vcd
```

Select the module in the **SST** panel, select signals, click **Append** (or **Insert**), then **Zoom Fit**. GTKWave needs a display and works out of the box on **Windows 11 (WSLg)**. If you see `cannot open display`, run `wsl --update` then `wsl --shutdown` in PowerShell, or use WaveTrace.

---

## 5. Git Workflow

**Never commit directly to `main`.** Every change goes through a branch and a Pull Request reviewed by at least one teammate.

```bash
git checkout main && git pull                  # start from the latest main
git checkout -b <branch-name>                  # one branch per task
# ... edit, then verify ...
make test
git add <file>                                 # stage only the files you changed
git commit -m "<message>"
git pull --rebase origin main                  # sync before pushing
git push -u origin <branch-name>               # then open a Pull Request
```

**Rules**

- Run `make test` before every push.
- Do not commit generated files (`obj_dir/`, `dump.vcd`, `*.log`); `.gitignore` covers them.
- Assign each file to one owner at a time. `rtl/core_top.sv` is shared, so coordinate edits on it.
- Log every use of AI tools in `docs/ai_log.md` as you go (prompt, output, how it was verified); it is required in the final report.

---

## 6. Repository Layout

```
.
├── rtl/
│   ├── rv32i_pkg.sv          # Shared enums and ctrl_t struct
│   ├── regfile.sv            # 32x32 register file (with WB-to-ID bypass)
│   ├── alu.sv                # 32-bit RV32I ALU
│   ├── imem.sv, dmem.sv      # Ideal instruction and data memories
│   ├── if_stage.sv           # Fetch stage
│   ├── id_stage.sv           # Decode + ImmGen stage
│   ├── ex_stage.sv           # Execute + forwarding muxes
│   ├── mem_stage.sv          # Memory stage
│   ├── wb_stage.sv           # Writeback stage
│   ├── hazard_unit.sv        # Hazard detection and forwarding control
│   ├── branch_predictor.sv   # Branch prediction
│   ├── cache.sv              # Cache
│   ├── tlb.sv                # TLB
│   └── core_top.sv           # Top-level 5-stage pipeline
├── tb/
│   ├── tb_core.sv            # Verilator testbench (dumps dump.vcd and retire_log.txt)
│   └── programs/             # Assembly test programs (.s)
├── sw/
│   ├── asm.py                # RV32I assembler (.s -> .hex)
│   ├── golden_model.py       # Reference RV32I simulator
│   └── run_test.py           # Assemble + simulate + diff runner
├── docs/
│   ├── report_template.md    # Final report template
│   └── ai_log.md             # AI usage log (team-maintained)
└── Makefile                  # Verilator 5 build and test targets
```