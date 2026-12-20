# RV32I Pipelined Core: Phase 1 Conversation Log

A record of the conversation about the EECG341 RV32I 5-stage pipeline group project, focused on **Phase 1 (pipeline hazards)**. Long terminal logs are summarized rather than pasted.

**Starter repo:** https://github.com/helmenier-cufe-fa26/eecg341-rv32i-core
**Final deadline:** Tuesday, December 22, 2026 (no late submissions)

---

## 1. Project overview

**Q: Could you tell me an overview about the project?**

You are building a **5-stage pipelined RV32I processor in SystemVerilog** (IF, ID, EX, MEM, WB), verified with Verilator and a Python golden model.

### How verification works
Each test is a `.s` assembly file. `sw/run_test.py`:
1. Assembles it to `.hex` with `sw/asm.py`.
2. Runs the RTL in Verilator, producing `retire_log.txt` and `dump.vcd`.
3. Runs the reference simulator `sw/golden_model.py`.
4. Diffs the retire log against `golden_log.txt` and prints **PASS** or **FAIL**.

Run with `make test PROGRAM=tb/programs/<file>.s`. Inspect waveforms with GTKWave or WaveTrace.

### The phases

| Phase | What you do | Main files |
|---|---|---|
| **0** | Write a hazard-free smoke test (ALU ops, `lui`, `sw`, `lw`, `ebreak`, 3+ instructions or `nop`s between dependent ops). | `tb/programs/phase0_basic.s` |
| **1** | Implement forwarding (EX/MEM and MEM/WB into EX, priority, `x0` protection) and a 1-cycle load-use stall. At least 5 directed hazard tests. | `hazard_unit.sv`, `core_top.sv` |
| **2** | Branches, precise exceptions (ECALL, illegal instruction, misaligned load/store) with flush and handler redirect, 2-bit BHT + BTB, static vs. dynamic CPI. | `branch_predictor.sv`, `id_stage.sv`, `ex_stage.sv` |
| **3** | Direct-mapped or 2-way cache and 4-8 entry TLB with single-level page walk. Measure hit rates and CPI impact. | `cache.sv`, `tlb.sv`, `if_stage.sv`, `mem_stage.sv` |
| **Bonus** | At least 4 Verilator assertions and functional coverage. | `core_top.sv`, `tb_core.sv` |

The starter already includes the regfile, ALU, imem/dmem and the stage modules. `hazard_unit`, `branch_predictor`, `cache` and `tlb` are stubs. `sample_hazards.s` is meant to fail until Phase 1 is done.

### Deliverables (one per group)
1. **ZIP** (`Group<Name>_rv32i.zip`): `rtl/`, `tb/` (including `phase0_basic.s` and all tests), `sw/`, `Makefile`, after `make clean`.
2. **PDF report** (from `docs/report_template.md`): cover page with names, IDs and contributions; documentation of every testbench with waveforms; CPI comparisons (Phase 2) and hit rates (Phase 3); an **AI Usage section in every phase**.
3. **Demo video link** (~15 min, view access enabled), with every member presenting their own contribution.

### Suggestions given
- Do Phase 0 first to confirm the toolchain works.
- Get Phase 1 solid before splitting work.
- Phases 2 and 3 touch different files, so they parallelize.
- Keep notes on AI prompts and outputs as you go.

---

## 2. Should I also do Phase 0 locally?

**Q: My friend has done Phase 0. Should I also make it on my local machine?**

Yes, set it up and run it locally, but you don't need to write Phase 0 from scratch.

1. Install the toolchain (Verilator 5.0+, Python 3, GTKWave) and clone the repo.
2. Get your friend's `phase0_basic.s` through git.
3. Run `make test PROGRAM=tb/programs/phase0_basic.s` and confirm **PASS**.
4. Open `dump.vcd` in GTKWave and trace a few instructions through the stages.

Why: you need a working environment for Phases 1-3 anyway, the demo requires every member to walk through waveforms, and reading the program teaches you the datapath. Also set up a shared group repo so everyone works from the same `rtl/` files.

---

## 3. Phase 1 explained

**Q: I'm assigned Phase 1. Could you explain the phase?**

### The problem
Several instructions are in flight at once. A **RAW (read-after-write) hazard** occurs when an instruction needs a register that an earlier instruction hasn't written back yet:

```
add x1, x2, x3     # x1 is only written in WB (cycle 5)
sub x4, x1, x5     # needs x1 in EX (cycle 4 for this one)
```

### Two mechanisms
1. **Forwarding (bypassing):** route results straight to the EX inputs from EX/MEM (distance 1) and MEM/WB (distance 2). The starter already has the muxes in `ex_stage.sv`. You write the control logic that picks the selects.
2. **Load-use stall:** forwarding can't fix `lw` followed immediately by a dependent instruction, so stall one cycle and insert a bubble.

### Where the work is
- `rtl/hazard_unit.sv` holds the forwarding selects and stall/bubble signals.
- `rtl/core_top.sv` wires them: stall and flush into the pipeline registers, forwarding selects into `ex_stage`.

### Testing
`sample_hazards.s` fails on the stub (x3-x6 wrong) and should pass when done. You must write at least 5 directed `.s` tests.

---

## 4. Forwarding in depth

**Q: Could you explain this part better?** (forwarding)

### Why it's needed
Each instruction reads registers in ID but writes in WB, three stages later:

```
              c1   c2   c3   c4   c5   c6   c7
add x1,x2,x3  IF   ID   EX   MEM  WB
sub x4,x1,x5       IF   ID   EX   MEM  WB
and x6,x1,x7            IF   ID   EX   MEM  WB
or  x8,x1,x9                 IF   ID   EX   MEM
```

- `sub` needs `x1` in c4, and the value sits in the **EX/MEM** register.
- `and` needs `x1` in c5, and the value has moved to the **MEM/WB** register.
- `or` needs `x1` in c6, and the regfile has already been written (WB-to-ID bypass).

| Consumer | Where the value is | Name |
|---|---|---|
| 1 behind | EX/MEM register | forward from EX/MEM |
| 2 behind | MEM/WB register | forward from MEM/WB |
| 3 behind | register file | WB-to-ID bypass |

### Logic for `rs1` (`rs2` is identical)
```
if (EX/MEM.RegWrite && EX/MEM.rd != 0 && EX/MEM.rd == ID/EX.rs1)
    forward_a = FROM_EXMEM
else if (MEM/WB.RegWrite && MEM/WB.rd != 0 && MEM/WB.rd == ID/EX.rs1)
    forward_a = FROM_MEMWB
else
    forward_a = NO_FORWARD
```

- **RegWrite:** the older instruction must actually write a register (a `sw` doesn't).
- **rd != 0:** see section 5.
- **rd == rs1:** the older instruction's destination is what I'm reading.

### Why priority matters
```
addi x1, x0, 5      # older
addi x1, x0, 9      # newer
add  x2, x1, x1     # which x1?
```
Both older instructions match, but the correct value is 9 (the most recent write), so EX/MEM is checked first.

---

## 5. x0 protection

**Q: Could you explain this part? I didn't get it.**

`x0` always reads as 0, and writes to it are discarded. Without the `rd != 0` check:

```
addi x0, x1, 5     # computes 15 (x1 = 10), write to x0 discarded
add  x2, x0, x3    # should see x0 = 0
```

Forwarding compares register **numbers** only, so it matches `x0 == x0` and forwards 15. The result is `x2 = 15 + x3` instead of `0 + x3`, and the trace mismatches the golden model. Forwarding bypasses the regfile, so it skips the regfile's x0 protection and you must add it back with `rd != 0`.

Test:
```
addi x1, x0, 10
addi x0, x1, 5      # tries to write 15 into x0
add  x2, x0, x1     # x0 must read 0 -> x2 = 10 (bug gives 25)
ebreak
```

---

## 6. Load-use stall in depth

**Q: I want to understand this part better.**

### Why forwarding isn't enough
An ALU result is ready at the end of EX. A load's data is only ready at the **end of MEM**:

```
              c1   c2   c3   c4   c5
lw  x1,0(x2)  IF   ID   EX   MEM  WB
add x3,x1,x4       IF   ID   EX   MEM  WB
```
`add` wants `x1` at the start of c4, but the load has it at the end of c4. One cycle must be wasted.

### The fix
Hold `add` in ID for one cycle and send a bubble into EX:

```
              c1   c2   c3   c4     c5   c6   c7
lw  x1,0(x2)  IF   ID   EX   MEM    WB
add x3,x1,x4       IF   ID   ID*    EX   MEM  WB
bubble                      EX   MEM    WB
```
In c5 the load is in MEM/WB, so normal MEM/WB forwarding delivers `x1`.

### What a stall does
| Action | Why |
|---|---|
| Freeze the PC | Don't fetch a new instruction, or you skip one. |
| Freeze IF/ID | Keep `add` in ID for next cycle. |
| Zero ID/EX controls | Send a bubble (`RegWrite = 0`, `MemRead = 0`, `MemWrite = 0`, and so on). |

### Detection condition
Checked while the dependent instruction is in ID and the load is in EX:
```
if (ID/EX.MemRead && ID/EX.rd != 0 &&
    (ID/EX.rd == IF/ID.rs1 || ID/EX.rd == IF/ID.rs2))
    stall = 1
```

### When there is no stall
- `lw` followed by an unrelated instruction.
- `lw`, a `nop`, then the dependent `add` (the load is already in MEM when `add` is in ID).
- `lw x1` followed by `sw x1, 0(x5)` **does** stall, because the store's data operand needs it.

---

## 7. To-do list

**Q: Make bullet points of what I want to do.**

### Setup
- Clone the group repo and confirm Phase 0 passes.
- Run `make test` once to see `sample_hazards.s` fail (baseline screenshot).
- Read `hazard_unit.sv`, `ex_stage.sv`, `core_top.sv`.

### Forwarding logic
- `forward_a` and `forward_b` for `rs1` and `rs2`.
- EX/MEM first, else MEM/WB, with priority and no forwarding when `rd == x0`.

### Load-use stall
- Detect a load in EX whose `rd` matches `rs1` or `rs2` in ID.
- Output a stall lasting exactly one cycle.

### Integration (`core_top.sv`)
- Wire forwarding selects into `ex_stage`.
- Freeze the PC and IF/ID on stall.
- Zero ID/EX controls for the bubble.

### Verification
- `make test` passes `sample_hazards.s`.
- At least 5 directed `.s` tests.
- Check waveforms in `dump.vcd`.

### Report and demo
- Waveform screenshots, the Phase 1 AI Usage section, a demo walkthrough, and a push to the group repo.

---

## 8. Code review of `hazard_unit.sv`

**Q: I modified `hazard_unit.sv`. Read it and check if there is an optimized version.**

Two real bugs were found in the first version. The stall logic was already correct.

### Bug 1: `rs1` and `rs2` checked with `else if`
```systemverilog
if (idex_rs1_addr == exmem_rd_addr)      fwd_a_sel = 2'b01;
else if (idex_rs2_addr == exmem_rd_addr) fwd_b_sel = 2'b01;   // skipped if rs1 matched
```
If `rs1` matches, `rs2` is never checked:
```
addi x1, x0, 5
add  x3, x1, x1      # rs1 and rs2 both need x1, but fwd_b_sel stays 00
```

### Bug 2: the MEM/WB check sat in an `else` of the EX/MEM check
MEM/WB was only checked when EX/MEM wasn't writing at all, but the condition should be that EX/MEM doesn't match **this operand**:
```
addi x1, x0, 5
addi x2, x0, 6
add  x3, x1, x4      # EX/MEM holds x2 (no match), MEM/WB holds x1 (match), never checked
```

### Corrected and simplified version
```systemverilog
module hazard_unit import rv32i_pkg::*; (
    input  logic [4:0] id_rs1_addr,
    input  logic [4:0] id_rs2_addr,

    input  logic [4:0] idex_rs1_addr,
    input  logic [4:0] idex_rs2_addr,
    input  logic [4:0] idex_rd_addr,
    input  logic       idex_mem_read,

    input  logic [4:0] exmem_rd_addr,
    input  logic       exmem_reg_write,

    input  logic [4:0] memwb_rd_addr,
    input  logic       memwb_reg_write,

    output logic [1:0] fwd_a_sel,
    output logic [1:0] fwd_b_sel,
    output logic       stall_if,
    output logic       stall_id,
    output logic       bubble_ex
);

  // A stage can forward only if it writes a register other than x0
  logic exmem_fwd_ok, memwb_fwd_ok;
  assign exmem_fwd_ok = exmem_reg_write && (exmem_rd_addr != 5'd0);
  assign memwb_fwd_ok = memwb_reg_write && (memwb_rd_addr != 5'd0);

  // FORWARDING: each operand is decided independently, EX/MEM has priority
  always_comb begin
    if (exmem_fwd_ok && (exmem_rd_addr == idex_rs1_addr))
      fwd_a_sel = 2'b01;
    else if (memwb_fwd_ok && (memwb_rd_addr == idex_rs1_addr))
      fwd_a_sel = 2'b10;
    else
      fwd_a_sel = 2'b00;

    if (exmem_fwd_ok && (exmem_rd_addr == idex_rs2_addr))
      fwd_b_sel = 2'b01;
    else if (memwb_fwd_ok && (memwb_rd_addr == idex_rs2_addr))
      fwd_b_sel = 2'b10;
    else
      fwd_b_sel = 2'b00;
  end

  // LOAD-USE STALL: one cycle, all three signals move together
  logic load_use;
  assign load_use = idex_mem_read && (idex_rd_addr != 5'd0) &&
                    ((idex_rd_addr == id_rs1_addr) || (idex_rd_addr == id_rs2_addr));

  assign stall_if  = load_use;
  assign stall_id  = load_use;
  assign bubble_ex = load_use;

endmodule : hazard_unit
```

### What changed
- `rs1` and `rs2` are independent.
- The priority chain is "EX/MEM matches this operand, else MEM/WB matches, else none".
- `exmem_fwd_ok` and `memwb_fwd_ok` are computed once.
- One `load_use` wire drives all three stall outputs.

### Tests that expose the old bugs
```
# Test A: both operands from EX/MEM (Bug 1)
addi x1, x0, 5
add  x3, x1, x1        # expect x3 = 10

# Test B: rs1 from EX/MEM, rs2 from MEM/WB (Bug 2)
addi x2, x0, 7
addi x1, x0, 5
add  x3, x1, x2        # expect x3 = 12

# Test C: EX/MEM writes an unrelated register, MEM/WB matches (Bug 2)
addi x1, x0, 5
addi x2, x0, 6
add  x3, x1, x4        # expect x3 = 5 + x4
```

---

## 9. First test run and the integration check

`make test` ran `sample_hazards.s` successfully: 7 retirements, 12 cycles, **PASS**.

**Q: I ran it and it passes. Should I check integration also?**

Yes, a light check. The PASS shows the forwarding selects reach `ex_stage` with a working encoding. It doesn't prove:
- The stall path (unless the sample program contains a load-use pair).
- Both operands forwarding independently.
- Priority and `x0` protection.
- That the stall lasts exactly one cycle (the diff only compares the final trace).

Quick check (about 10 minutes):
1. In `core_top.sv`, confirm `stall_if` gates the PC, `stall_id` gates IF/ID, and `bubble_ex` zeroes the ID/EX controls.
2. Run the load-use test.
3. Check the waveform: the stall signals high for exactly one cycle, PC and IF/ID held, a bubble in EX.

---

## 10. Planned directed tests

**Q: This part is remaining now. Tell me what is in your mind about it.**

Principles: one feature per test, each test must fail without the feature, use distinct easy-to-check values, and name files `phase1_*.s`.

**1. `phase1_fwd_exmem.s` (distance 1)**
```
addi x1, x0, 5
addi x2, x1, 3      # x1 from EX/MEM -> 8
addi x3, x2, 2      # x2 from EX/MEM -> 10
addi x4, x3, 1      # -> 11
ebreak
```

**2. `phase1_fwd_memwb.s` (distance 2)**
```
addi x4, x0, 100
nop
nop
nop
addi x1, x0, 5
addi x2, x0, 6
add  x3, x1, x4     # x1 from MEM/WB -> 105
add  x5, x2, x1     # x2 from MEM/WB, x1 via regfile bypass -> 11
ebreak
```

**3. `phase1_priority.s` (EX/MEM beats MEM/WB)**
```
addi x1, x0, 5
addi x1, x0, 9
add  x2, x1, x1     # must use 9 -> 18 (wrong priority gives 10)
ebreak
```

**4. `phase1_x0.s` (x0 protection)**
```
addi x1, x0, 10
addi x0, x1, 5
add  x2, x0, x1     # EX/MEM case -> 10 (bug gives 25)
addi x0, x1, 7
nop
add  x3, x0, x1     # MEM/WB case -> 10
ebreak
```

**5. `phase1_load_use.s` (stall)**
```
addi x2, x0, 64
addi x5, x0, 7
sw   x5, 0(x2)
lw   x1, 0(x2)
add  x3, x1, x1     # stall once -> 14
lw   x4, 0(x2)
sw   x4, 4(x2)      # store data is the loaded value -> must also stall
lw   x6, 4(x2)      # read back -> 7
ebreak
```

**6. `phase1_both_operands.s` (rs1 and rs2 independently)**
```
addi x1, x0, 5
add  x3, x1, x1     # Test A: rs1 and rs2 both forwarded from EX/MEM (sel = 01, 01); expect x3 = 10 (decimal)

addi x2, x0, 7
addi x4, x0, 5
add  x6, x4, x2     # Test B: rs1 from EX/MEM (01), rs2 from MEM/WB (10); expect x6 = 12

addi x7, x0, 1
addi x8, x0, 2
add  x9, x7, x10    # Test C: rs1 from MEM/WB (10), rs2 none (00); expect x9 = 1
ebreak
```

**7. `phase1_store_data.s` (forwarding into a store's data)**
```
addi x2, x0, 64
addi x5, x0, 7
addi x6, x5, 1      # x6 = 8
sw   x6, 0(x2)      # store data forwarded from EX/MEM
lw   x7, 0(x2)      # read back -> 8
ebreak
```

Before running, verify that `asm.py` supports `nop`, `ebreak` and `sw`/`lw`, that address 64 is valid for `dmem`, and that the tests fail on a broken version.

---

## 11. Test results

All seven tests assembled and passed against the golden model.

| Test | Instructions | Cycles | Cycles - instructions | Retirements | Result |
|---|---|---|---|---|---|
| `phase1_fwd_exmem` | 5 | 8 | 3 | 4 | PASS |
| `phase1_priority` | 4 | 7 | 3 | 3 | PASS |
| `phase1_x0` | 7 | 10 | 3 | 3 | PASS |
| `phase1_store_data` | 6 | 9 | 3 | 5 | PASS |
| `phase1_fwd_memwb` | 9 | 12 | 3 | 5 | PASS |
| `phase1_both_operands` | 9 | 12 | 3 | 8 | PASS |
| `phase1_load_use` | 9 | 14 | **5** | 8 | PASS |

### What the cycle counts show
- Forwarding adds no cycles. The 3-cycle offset is just pipeline fill.
- The load-use test has exactly 2 extra cycles, one for each of its two load-use hazards (`lw x1` then `add`, and `lw x4` then `sw x4`). This confirms the stall lasts exactly one cycle and doesn't fire when it shouldn't.
- The golden model logs only writes that change state (register writes and stores), so `x0` writes, `nop` and `ebreak` don't appear as retirements. That is why the x0 test shows 3 retirements.

### Break-it checks (to do for the report)
- Remove `rd != 0` and run `phase1_x0.s`: it should fail.
- Swap the forwarding priority and run `phase1_priority.s`: it should fail.
- Use the old `hazard_unit.sv` and run `phase1_both_operands.s`: it should fail.
- Disable the stall (`load_use = 0`) and run `phase1_load_use.s`: it should fail.

---

## 12. Clarifying the comment in `phase1_both_operands.s`

**Q: The comment says `# Test A: both from EX/MEM -> 10`, but the waveform shows `01`, not `10`.**

The `10` in `-> 10` is the **result value** (decimal ten, `x3 = 5 + 5`), not the select encoding `2'b10`. For Test A, `01` on both selects is correct (both from EX/MEM). Test B `-> 12` is `x6 = 5 + 7`, and Test C `-> 1 + x10` is `x9 = 1`.

Expected selects for each `add`, in the cycle when it is in EX:

| Instruction | `fwd_a_sel` | `fwd_b_sel` | Why |
|---|---|---|---|
| `add x3, x1, x1` (A) | `01` | `01` | `addi x1` directly ahead (EX/MEM) |
| `add x6, x4, x2` (B) | `01` | `10` | `addi x4` directly ahead, `addi x2` two ahead (MEM/WB) |
| `add x9, x7, x10` (C) | `10` | `00` | `addi x8` unrelated, `addi x7` two ahead (MEM/WB), `x10` has no producer |

Clearer comments:
```
add  x3, x1, x1     # Test A: rs1 and rs2 both forwarded from EX/MEM (sel=01,01); expect x3 = 10 (decimal)
add  x6, x4, x2     # Test B: rs1 from EX/MEM (01), rs2 from MEM/WB (10); expect x6 = 12
add  x9, x7, x10    # Test C: rs1 from MEM/WB (10), rs2 none (00); expect x9 = 1
```

---

## 13. Waveform: `phase1_fwd_exmem`

**Q: Why here are both operands set to forward for one clock cycle?**

Reading the screenshot (assuming purple = `fwd_a_sel`, cyan = `fwd_b_sel`):
- **`fwd_a_sel`** is `01` for about 3 cycles (35 to 65 ns).
- **`fwd_b_sel`** is `01` for just 1 cycle (45 to 55 ns).

### `fwd_a_sel` is correct
```
addi x1, x0, 5
addi x2, x1, 3     # rs1 = x1, from EX/MEM
addi x3, x2, 2     # rs1 = x2, from EX/MEM
addi x4, x3, 1     # rs1 = x3, from EX/MEM
```
Three dependent instructions each spend a cycle in EX with `rs1` from EX/MEM.

### The `fwd_b_sel` pulse is a false match
`addi` has no `rs2`. Its bits [24:20] hold the low bits of the immediate, but the hazard unit still reads them as `idex_rs2_addr`:

| Instruction in EX | Immediate | Bits read as "rs2" | EX/MEM `rd` | Match? |
|---|---|---|---|---|
| `addi x2, x1, 3` | 3 | x3 | x1 | no |
| `addi x3, x2, 2` | 2 | **x2** | **x2** | **yes, so `fwd_b_sel = 01`** |
| `addi x4, x3, 1` | 1 | x1 | x3 | no |

It's harmless for correctness because the ALU's second input comes from the immediate for `addi`.

### Where it could matter
The same false match can trigger an unnecessary load-use stall:
```
lw   x1, 0(x2)
addi x3, x4, 1     # immediate 1 looks like rs2 = x1 -> unneeded stall
```
The result is still correct, but it costs a cycle. An optimization is for the decoder to output `uses_rs1` / `uses_rs2` flags (`rs2` is only used by R-type, stores and branches) and AND them into the forwarding and stall conditions. This is optional for Phase 1, but worth mentioning in the report.

For the report, label this waveform "chained EX/MEM forwarding on `rs1`" with a note about the `rs2` false match. A true "both operands" example is Test A in `phase1_both_operands.s`.

---

## 14. Waveform: `phase1_priority`

**Q: Why has `fwd_b` worked twice, while `fwd_a` should take this instead? And why didn't it use the EX/MEM one in the second pulse?**

The test:
```
addi x1, x0, 5     # I0
addi x1, x0, 9     # I1
add  x2, x1, x1    # I2
ebreak             # I3
```

### Pulse 1 (about 46-56 ns): `fwd_a_sel = 01` and `fwd_b_sel = 01`
The `add` is in EX. `I1` (x1 = 9) is in EX/MEM and `I0` (x1 = 5) is in MEM/WB, so both stages match x1 for both operands. Both selects show `01`, so EX/MEM won and the `add` used 9 (`x2 = 18`). This is the cycle that proves the priority rule.

### Pulse 2 (about 56-66 ns): `fwd_b_sel = 10`
This is the `ebreak` in EX. `ebreak` is `0x00100073`, so its bits [24:20] equal 1, which the hazard unit reads as `rs2 = x1`. At that moment:
- EX/MEM holds the `add` with `rd = x2` (no match).
- MEM/WB holds `I1` with `rd = x1` (match).

So the unit selects `10`. It didn't use EX/MEM because the pipeline had moved on: the x1 value had advanced to MEM/WB, and EX/MEM holds a different register. The priority logic behaved correctly. `fwd_a_sel` shows nothing because `ebreak` has `rs1 = x0`.

---

## 15. Does it work correctly?

**Q: Does it work correctly?**

Yes, with three independent pieces of evidence:
1. **The golden-model diff passed.** If MEM/WB (x1 = 5) had won, `x2` would be 10, not 18.
2. **The waveform shows the right decision in the right cycle.** When the `add` is in EX, both selects are `01`.
3. **The second pulse is harmless.** It is a false match on `ebreak` immediate bits, and `ebreak` doesn't read operands.

For extra proof, temporarily swap the priority order in `hazard_unit.sv` (check MEM/WB first), confirm `phase1_priority.s` fails with `x2 = 10`, screenshot it, and restore the correct order.

---

## 16. Remaining work for Phase 1

- [ ] Do the break-it checks and capture the failing diffs.
- [ ] Capture waveform screenshots, one test at a time (`dump.vcd` is overwritten on each run):
  - `load_use`: `stall_if`, `stall_id` and `bubble_ex` high for one cycle, PC and IF/ID held.
  - `both_operands`: `fwd_a_sel` and `fwd_b_sel` both `01` in the same cycle, and a cycle with different values.
  - `priority`: both selects `01` while both stages match x1.
- [ ] Optionally add `uses_rs1` / `uses_rs2` to avoid the false matches, and mention it in the report.
- [ ] Fix the comments in `phase1_both_operands.s` so select encodings and expected values are labeled separately.
- [ ] Write the Phase 1 report section for each test: purpose, program, expected result, PASS output, waveform.
- [ ] Write the **AI Usage section**: prompts, outputs (including the two bugs found in the first `hazard_unit.sv`), and how you verified them against the golden model and waveforms.
- [ ] Prepare the demo walkthrough: a failing case, the fix, a passing case, and the waveform.
- [ ] Run `make clean`, then commit and push the tests and `hazard_unit.sv` to the group repo.
