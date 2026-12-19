# Development Setup

Environment setup, repository access, waveform viewing and the team Git workflow. For the project itself, see the [main README](../README.md).

---

## 1. Installation & environment setup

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

## 2. Getting the project and opening it in VS Code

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

## 3. Viewing waveforms

Every simulation writes **`dump.vcd`** to the repository root.

### 3.1 WaveTrace (inside VS Code)

1. Run `make test`.
2. In the **Explorer** (`Ctrl+Shift+E`), double-click **`dump.vcd`**.
3. Click **Add Signals**, expand the top-level testbench module, select signals, and confirm.
4. Click **Zoom Fit** (bottom toolbar) to fit the simulation on screen.
5. After re-running `make test`, click **Refresh** in WaveTrace to reload the file.

> WaveTrace is free for up to **8 unique signals**. Use GTKWave for larger views.

### 3.2 GTKWave (external viewer)

```bash
gtkwave dump.vcd
```

Select the module in the **SST** panel, select signals, click **Append** (or **Insert**), then **Zoom Fit**. GTKWave needs a display and works out of the box on **Windows 11 (WSLg)**. If you see `cannot open display`, run `wsl --update` then `wsl --shutdown` in PowerShell, or use WaveTrace.

---

## 4. Git workflow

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
