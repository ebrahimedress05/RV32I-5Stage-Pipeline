# AI Usage Log (Verbatim): Phase 1 Pipeline Hazards

**Tool:** Claude (Anthropic), chat interface
**Task:** Phase 1, forwarding and 1-cycle load-use stall (`rtl/hazard_unit.sv`)

Each entry shows the prompt exactly as sent, followed by the AI's reply (abridged where marked).

---

## Entry 1: Phase 1, pipeline hazards (`hazard_unit.sv`: forwarding and load-use stall)

**Tool:** Claude (Anthropic), chat interface
**Task:** Phase 1 (full forwarding and 1-cycle load-use stall)

Prompts are shown exactly as sent. Replies are abridged (marked as such); code blocks are given as the AI produced them. Prompts that only pasted terminal logs or screenshots are described in brackets.

### Prompt 1.1

````text
now i am assigned phase 1
could you explain the phase ?
````

### Reply 1.1 (abridged)

````markdown
Explained the RAW hazard (a value needed in EX is only written back in WB) and the two mechanisms of the phase:

1. Forwarding: route the result from EX/MEM (distance 1) and MEM/WB (distance 2) into the EX operands. The starter already has the muxes in `ex_stage.sv`; the work is the select logic in `hazard_unit.sv`. Rules: EX/MEM has priority over MEM/WB, and no forwarding when `rd == x0`.
2. Load-use stall: a load's data exists only at the end of MEM, so the dependent instruction must wait one cycle. Detect `idex_mem_read && idex_rd != 0 && idex_rd matches id_rs1/id_rs2`, then freeze the PC and IF/ID and insert a bubble into ID/EX.

Listed the files (`hazard_unit.sv`, `core_top.sv`) and the testing requirement (at least 5 directed tests, `sample_hazards.s` must go from FAIL to PASS). The AI said it had not opened the stub files and that port names and select encodings had to be checked in the repo.
````

### Prompt 1.2

````text
could you explain this part better ?
````

(Attached: the "Forwarding (bypassing)" paragraph from Reply 1.1.)

### Reply 1.2 (abridged)

````markdown
Walked through a 4-instruction timeline showing that a dependent instruction one behind finds the value in EX/MEM, two behind in MEM/WB, and three behind in the register file (WB-to-ID bypass). Gave the per-operand pseudocode:

```
if (EX/MEM.RegWrite && EX/MEM.rd != 0 && EX/MEM.rd == ID/EX.rs1)  forward_a = FROM_EXMEM
else if (MEM/WB.RegWrite && MEM/WB.rd != 0 && MEM/WB.rd == ID/EX.rs1)  forward_a = FROM_MEMWB
else  forward_a = NO_FORWARD
```

Explained why each condition exists (`RegWrite`, `rd != 0`, `rd == rs`) and why EX/MEM must be checked first (two older writes to the same register: the newer one wins).
````

### Prompt 1.3

````text
also could you explain this part as i didn't get it
````

(Attached: the "x0 protection" paragraph.)

### Reply 1.3 (abridged)

````markdown
x0 always reads 0 and writes to it are discarded, but forwarding compares register numbers only and bypasses the register file. Example: `addi x0, x1, 5` followed by `add x2, x0, x3` would forward 15 as x0 without the `rd != 0` check. Gave a test: `addi x1,x0,10; addi x0,x1,5; add x2,x0,x1` must give x2 = 10 (the bug gives 25).
````

### Prompt 1.4

````text
also this part i want to understand it better
````

(Attached: the "Load-use stall" paragraph.)

### Reply 1.4 (abridged)

````markdown
Showed with a cycle table why forwarding cannot help (the load data exists at the end of MEM, the consumer needs it at the start of EX in the same cycle) and what the one-cycle stall does: freeze PC, freeze IF/ID, zero the ID/EX control signals (`RegWrite`, `MemRead`, `MemWrite`). Gave the detection condition, the cases with no stall (unrelated instruction, or a `nop` between the load and the use) and the case that does stall (a store whose data register is the loaded one).
````

### Prompt 1.5

````text
now i have modifyied the hazard_unit.sv code and i want you to read it and check if there is an optimized version of it 

```systemverilog
// ============================================================
// hazard_unit.sv — PHASE 1 STUB
// ------------------------------------------------------------
// As shipped, this module outputs no forwarding and no stalls,
// so back-to-back RAW hazards and load-use hazards compute
// wrong results.
//
// Phase 1 TODO:
//   1. FORWARDING (fwd_a_sel, fwd_b_sel):
//      Compare idex_rs1_addr / idex_rs2_addr against:
//        - exmem_rd_addr (when exmem_reg_write && exmem_rd_addr != 0) -> 2'b01
//        - memwb_rd_addr (when memwb_reg_write && memwb_rd_addr != 0) -> 2'b10
//      EX/MEM (2'b01) MUST take priority over MEM/WB (2'b10).
//
//   2. LOAD-USE STALL (stall_if, stall_id, bubble_ex):
//      When idex_mem_read && (idex_rd_addr != 0) &&
//           (idex_rd_addr == id_rs1_addr || idex_rd_addr == id_rs2_addr):
//      Assert stall_if = 1, stall_id = 1, bubble_ex = 1 for 1 cycle.
// ============================================================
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

  /* verilator lint_off UNUSEDSIGNAL */
  // ---------------- STUB: replace below in Phase 1 ----------------
  // FORWARDING 
  always_comb begin
    fwd_a_sel = 2'b00;
    fwd_b_sel = 2'b00;
    if (exmem_reg_write && exmem_rd_addr != 0) begin
      if (idex_rs1_addr == exmem_rd_addr) begin
        fwd_a_sel = 2'b01;
      end
      else if (idex_rs2_addr == exmem_rd_addr) begin
        fwd_b_sel = 2'b01;
      end
      else begin
        fwd_a_sel = 2'b00;
        fwd_b_sel = 2'b00;
      end
    end
    else if (memwb_reg_write && memwb_rd_addr != 0) begin
      if (idex_rs1_addr == memwb_rd_addr) begin
        fwd_a_sel = 2'b10;
      end
      else if (idex_rs2_addr == memwb_rd_addr) begin
        fwd_b_sel = 2'b10;
      end
      else begin
        fwd_a_sel = 2'b00;
        fwd_b_sel = 2'b00;
      end
    end
    else begin
      fwd_a_sel = 2'b00;
      fwd_b_sel = 2'b00;
    end
  end
  // LOAD-USE STALL
  always_comb begin
    stall_if  = 1'b0;
    stall_id  = 1'b0;
    bubble_ex = 1'b0;
    if (idex_mem_read && (idex_rd_addr != 0) && (idex_rd_addr == id_rs1_addr || idex_rd_addr == id_rs2_addr)) begin
      stall_if = 1;
      stall_id = 1;
      bubble_ex = 1;
    end
    else begin
      stall_if  = 1'b0;
      stall_id  = 1'b0;
      bubble_ex = 1'b0;
    end
  end
  // ---------------- end stub ----------------
  /* verilator lint_on UNUSEDSIGNAL */

endmodule : hazard_unit
```
````

### Reply 1.5 (abridged)

````markdown
The AI found two functional bugs in the student's forwarding block and said the load-use stall block was correct.

Bug 1: `rs1` and `rs2` were checked with `else if`, so when `rs1` matched, `rs2` was never checked (`add x3, x1, x1` after `addi x1, x0, 5` left `fwd_b_sel` at 00).

Bug 2: the MEM/WB check sat in the `else` of "EX/MEM is writing a register". MEM/WB was therefore only checked when EX/MEM wrote nothing, instead of when EX/MEM did not match this operand (`addi x1`, `addi x2`, `add x3, x1, x4` never forwarded x1 from MEM/WB).

Corrected version, each operand decided independently with EX/MEM priority:

```systemverilog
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
```

The AI also proposed three tests that expose the old bugs: both operands from EX/MEM (A), rs1 from EX/MEM and rs2 from MEM/WB (B), and EX/MEM writing an unrelated register while MEM/WB matches (C).
````

### Prompt 1.6

````text
now what is remaining to do ?
````

[Second prompt in the same step, sent after the student ran `sample_hazards.s` and pasted the terminal log, which ended in `PASS ... (7 retirements)`:]

````text
i have run it and it passes 
should i check integration also ?
````

### Reply 1.6 (abridged)

````markdown
First reply: a checklist (apply the fix, check `core_top.sv` wiring, write the directed tests, capture evidence, write the report and AI Usage section, push).

Second reply: yes, do a light integration check. The PASS shows the forwarding selects reach `ex_stage` with a working encoding, but `sample_hazards.s` has only 8 instructions and may not exercise the stall path, both operands independently, priority, x0, or the exact one-cycle length of the stall (the diff only compares the final retirement trace). Suggested checking that `stall_if` gates the PC, `stall_id` gates IF/ID and `bubble_ex` zeroes the ID/EX controls, running a load-use test, and looking at the stall signals in the waveform. The AI had not seen `core_top.sv`.
````

### Prompt 1.7

````text
this part is the remaining now 
tell me what is in your mind about this part
````

(Attached: the "write at least 5 directed tests" checklist.)

### Reply 1.7 (abridged)

````markdown
Principles: one feature per test, each test must fail without the feature, distinct easy-to-check values, files named `phase1_*.s`. Seven programs were proposed (all end with `ebreak`):

1. `phase1_fwd_exmem.s` (distance 1):
```
addi x1, x0, 5
addi x2, x1, 3
addi x3, x2, 2
addi x4, x3, 1
ebreak
```
2. `phase1_fwd_memwb.s` (distance 2):
```
addi x4, x0, 100
nop
nop
nop
addi x1, x0, 5
addi x2, x0, 6
add  x3, x1, x4     # 105
add  x5, x2, x1     # 11
ebreak
```
3. `phase1_priority.s` (EX/MEM beats MEM/WB):
```
addi x1, x0, 5
addi x1, x0, 9
add  x2, x1, x1     # 18; wrong priority gives 10
ebreak
```
4. `phase1_x0.s`:
```
addi x1, x0, 10
addi x0, x1, 5
add  x2, x0, x1     # 10 (bug gives 25)
addi x0, x1, 7
nop
add  x3, x0, x1     # 10
ebreak
```
5. `phase1_load_use.s`:
```
addi x2, x0, 64
addi x5, x0, 7
sw   x5, 0(x2)
lw   x1, 0(x2)
add  x3, x1, x1     # stall once -> 14
lw   x4, 0(x2)
sw   x4, 4(x2)      # store data is the loaded value, must also stall
lw   x6, 4(x2)      # 7
ebreak
```
6. `phase1_both_operands.s` (Tests A, B, C from Reply 1.5):
```
addi x1, x0, 5
add  x3, x1, x1     # A: both from EX/MEM; expect 10
addi x2, x0, 7
addi x4, x0, 5
add  x6, x4, x2     # B: rs1 EX/MEM, rs2 MEM/WB; expect 12
addi x7, x0, 1
addi x8, x0, 2
add  x9, x7, x10    # C: rs1 MEM/WB, x10 untouched; expect 1
ebreak
```
7. `phase1_store_data.s`:
```
addi x2, x0, 64
addi x5, x0, 7
addi x6, x5, 1
sw   x6, 0(x2)      # store data forwarded from EX/MEM
lw   x7, 0(x2)      # 8
ebreak
```

The AI said to check that `asm.py` supports `nop`/`ebreak`/`sw`/`lw`, that address 64 is valid for `dmem`, and to run the tests on a deliberately broken version to prove they can fail.
````

### Prompt 1.8

````text
[Seven `make test PROGRAM=tb/programs/phase1_*.s` logs pasted: x0, store_data, priority, load_use, fwd_memwb, fwd_exmem, both_operands. All ended in "PASS: ... matches golden_model.py".]
````

### Reply 1.8 (abridged)

````markdown
All seven PASS. From the pasted cycle and retirement numbers the AI derived: every test finishes in (instructions + 3) cycles except `phase1_load_use`, which takes 5 extra. Forwarding therefore adds no cycles, and the two extra cycles in `load_use` match its two load-use pairs (one stall per hazard).

| Test | Instructions | Cycles | Cycles minus instructions | Retirements |
|---|---|---|---|---|
| fwd_exmem | 5 | 8 | 3 | 4 |
| priority | 4 | 7 | 3 | 3 |
| x0 | 7 | 10 | 3 | 3 |
| store_data | 6 | 9 | 3 | 5 |
| fwd_memwb | 9 | 12 | 3 | 5 |
| both_operands | 9 | 12 | 3 | 8 |
| load_use | 9 | 14 | 5 | 8 |

The AI inferred (from the x0 test showing 3 retirements for 7 instructions) that the golden model does not log writes to x0, `nop` or `ebreak`. It listed "break-it" checks to run for the report (remove `rd != 0`, swap the priority, use the old `hazard_unit.sv`, disable the stall) and stated that a PASS only proves something if the test fails on a broken design.
````

### Prompt 1.9

````text
phase1_both_operands
the file code say it's 
addi x1, x0, 5
add  x3, x1, x1     # Test A: both from EX/MEM -> 10

addi x2, x0, 7
addi x4, x0, 5
add  x6, x4, x2     # Test B: rs1 from EX/MEM, rs2 from MEM/WB -> 12

addi x7, x0, 1
addi x8, x0, 2
add  x9, x7, x10    # Test C: EX/MEM unrelated, MEM/WB matches -> 1 + x10
ebreak
but it's 01 not 10 and the wf shows like what i said
````

[Follow-up:]

````text
i mean your comment 
 # Test A: both from EX/MEM -> 10
````

### Reply 1.9 (abridged)

````markdown
The `-> 10` in the AI's comment was the expected result value (x3 = 5 + 5), not the select encoding `2'b10`; it was an ambiguous comment written by the AI. Both selects `01` for Test A are correct. Gave the expected selects per `add` (A: 01/01, B: 01/10, C: 10/00) and rewrote the comments so encodings and expected values are labelled separately:

```
add  x3, x1, x1     # Test A: rs1 and rs2 both forwarded from EX/MEM (sel=01,01); expect x3 = 10 (decimal)
add  x6, x4, x2     # Test B: rs1 from EX/MEM (01), rs2 from MEM/WB (10); expect x6 = 12
add  x9, x7, x10    # Test C: rs1 from MEM/WB (10), rs2 none (00); expect x9 = 1
```
````

### Prompt 1.10

````text
[Screenshot of the `phase1_fwd_exmem` waveform: clk, cycle count, retire pc, fwd a sel, fwd b sel]
why here both operands has been set forward for one clock cycle?
````

### Reply 1.10 (abridged)

````markdown
`fwd_a_sel = 01` for three cycles is correct (a chain of three dependent `addi`, each taking rs1 from EX/MEM). The one-cycle `fwd_b_sel = 01` is a false match: `addi` has no rs2, but its immediate bits [24:20] are read by the hazard unit as an rs2 field. In `addi x3, x2, 2` the immediate 2 looks like register x2, which is the `rd` of the instruction ahead. It does not change the result because `addi` takes its second ALU input from the immediate. The same false match could cause an unnecessary load-use stall; the AI suggested optional `uses_rs1` / `uses_rs2` decode flags to gate the comparisons and said it had not seen `id_stage.sv`. The AI assumed purple = `fwd_a_sel` and cyan = `fwd_b_sel` because the labels were cut off.
````

### Prompt 1.11

````text
[Screenshot of the `phase1_priority` waveform with fwd a sel and fwd b sel visible]
why here also fwd_b has worked twice while fwd_a should take this instead and also explain why he didn't used the one from execute in the second one ?
````

[Follow-up:]

````text
does it work correctly ?
````

### Reply 1.11 (abridged)

````markdown
Pulse 1: with the `add` in EX, `addi x1,0,9` is in EX/MEM and `addi x1,0,5` is in MEM/WB, so both stages match x1 for both operands; both selects show `01`, so EX/MEM won and x2 = 18. This is the priority proof.

Pulse 2 (`fwd_b_sel = 10`): the `ebreak` (0x00100073) is in EX; its bits [24:20] equal 1, read as rs2 = x1. By then the `add` (rd = x2) is in EX/MEM and the x1 value has moved to MEM/WB, so the unit falls through to MEM/WB. A false match on instruction bits, harmless because `ebreak` does not read operands.

"Does it work correctly?": yes, supported by the golden-model PASS (if MEM/WB had won, x2 would be 10, not 18), the waveform (both selects `01` when both stages match) and the harmlessness of the second pulse. The AI suggested a mutation check: swap the priority order and confirm `phase1_priority.s` fails with x2 = 10.
````

### Summary of what was built

- `rtl/hazard_unit.sv`: forwarding selects `fwd_a_sel` / `fwd_b_sel` (`01` = EX/MEM, `10` = MEM/WB) decided independently per operand with EX/MEM priority and `rd != 0` protection; one `load_use` condition drives `stall_if`, `stall_id` and `bubble_ex`.
- Tests in `tb/programs/`: `phase1_fwd_exmem`, `phase1_fwd_memwb`, `phase1_priority`, `phase1_x0`, `phase1_load_use`, `phase1_both_operands`, `phase1_store_data`.

### How it was verified

- `sample_hazards.s` and all seven `phase1_*.s` programs PASS against `golden_model.py` (the student ran them and pasted the logs).
- Cycle counts show no extra cycles for forwarding and exactly one extra cycle per load-use pair in `phase1_load_use` (14 cycles for 9 instructions, two load-use pairs).
- Waveforms of `phase1_fwd_exmem` and `phase1_priority` were checked against the expected select values (the AI read the screenshots the student sent).

### Corrections and honest notes

- The student's first version of `hazard_unit.sv` had the two bugs described in Reply 1.5. They were found by the AI reading the code. The log does not show whether the old version failed any test, because the tests were written after the fix.
- The AI's comment `# Test A: both from EX/MEM -> 10` was ambiguous (result value vs. select encoding) and was rewritten (Reply 1.9).
- The AI never saw `core_top.sv`. The wiring of the stall signals (PC freeze, IF/ID freeze, ID/EX bubble) is supported only by the passing tests and the cycle counts, not by reading the file.
- The one-cycle length of the stall is inferred from the cycle counts; a waveform of `stall_if` / `stall_id` / `bubble_ex` for `phase1_load_use` is not part of this entry.
- The statement that the golden model does not log x0 writes, `nop` or `ebreak` is the AI's inference from the retirement counts, not read from `golden_model.py`.
- The AI recommended mutation checks (remove `rd != 0`, swap the priority, old `hazard_unit.sv`, disable the stall). They were not run as part of this entry. [Student: update this line if you run them.]
- The false matches on instruction bits that are not register fields (`addi` immediate, `ebreak`) were observed in the waveforms. The suggested `uses_rs1` / `uses_rs2` gating was not implemented in Phase 1.

---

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



## Entry 4: Review follow-up (shadow slots, edge cases, JAL/JALR, id_stage cleanup)

### Prompt

````text
I just received a pull request review for Phase 2 (conditional branches and flushing) of our RV32I 5-stage pipeline project. The reviewer approved the PR with no RTL bugs found (verified via Verilator), but requested four specific updates to improve test coverage and clean up one file. 

Please provide the updated code for the required assembly tests and the RTL file based on the feedback below.

### Task 1: Fix Branch Shadows in Existing Tests
In `tb/programs/phase2_branch_types.s`, `phase2_branch_fwd.s`, and `phase2_branch_stall.s`, the forward taken branches currently only have one instruction before the target. This means the target itself sits in the second shadow slot, which masks independent verification of the IF/ID and ID/EX flushes. 
*   **Action**: Update these files to add a second "poison" instruction (e.g., `addi x28, x0, 99`) in the shadow of all forward taken branches.

### Task 2: New Edge-Case Branch Test
*   **Action**: Create a new assembly test (e.g., `tb/programs/phase2_branch_edge.s`) to cover the following edge cases:
    *   Signed vs. unsigned boundary comparisons (`0x80000000` vs `0x7FFFFFFF`) using `blt`, `bge`, `bltu`, and `bgeu`.
    *   A branch where the target is `PC+4` (the very next instruction).
    *   A not-taken branch immediately followed by a taken branch.

### Task 3: New JAL/JALR Coverage
Because this PR modified the shared `jump_taken`/`jump_target` logic in `ex_stage.sv`, we need to explicitly test jumps.
*   **Action**: Create a new assembly test (e.g., `tb/programs/phase2_jal_jalr.s`) covering:
    *   Standard `jal` and `jalr` executions.
    *   `jalr` with an odd-bit target address to verify LSB masking (setting LSB to 0).
    *   A `jal` and a `jalr` placed inside the shadow of a taken branch (verifying they get flushed and don't execute).
    *   A branch instruction that consumes a forwarded link value (`WB_PC4`) from a prior jump.

### Task 4: RTL Cleanup in ID Stage
*   **Action**: Update `rtl/id_stage.sv`. Remove the leftover `imm_b_phase2_unused` signal declaration and its associated `lint_off` pragma (around lines 53-56) since `imm_b` is now being actively used.

Please generate the complete file contents for the modified and new tests, as well as the snippet for the `id_stage.sv` cleanup.
````

### AI Output (exact reply)

````markdown
I haven't simulated any of this (I can't run Verilator here), so the retirement counts below are hand-derived. Run the commands at the end and compare them with the PASS lines.

## Task 1: second poison in forward taken branches

With one poison instruction, the branch target sits at B+8, which is the instruction in the IF slot when the branch resolves. After the change the target is at B+12, and the two shadow slots are independent:

- **Slot 1** (in ID when the branch is in EX) is killed only by the ID/EX clear.
- **Slot 2** (in IF) is killed only by the IF/ID clear.

Slot 2 always writes `x28`, which stays 0 on the correct path. I changed only the forward taken branches. The not-taken tests, the bonus backward loop and the stall setup are unchanged, so the retirement counts stay 27 / 23 / 20.

### `tb/programs/phase2_branch_types.s`

```asm
# ============================================================
# phase2_branch_types.s - all 6 branch types, taken and not taken
# Run: make test PROGRAM=tb/programs/phase2_branch_types.s
#
# Operands (set up first, 3 nops so no forwarding is involved):
#   x1 = 5, x2 = 5 (equal to x1), x3 = 6
#   x4 = -1 (0xFFFFFFFF: -1 signed, max unsigned), x5 = 1
#
# TAKEN tests (two poison instructions in the shadow):
#   slot 1 (in ID when the branch is in EX) writes 99 into the result
#          register; the target increments it -> result = 1
#   slot 2 (in IF when the branch is in EX) writes 99 into x28
#   Slot 1 is killed by the ID/EX flush, slot 2 by the IF/ID flush,
#   so each flush is checked independently. x28 must stay 0.
# NOT-TAKEN tests: the fall-through instruction writes 1
#                  (if the branch is wrongly taken it is skipped)
# Expected at the end: x6..x21 = 1, x22 = 3, x24 = 1, x28 = 0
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
    addi x6, x0, 99           # SHADOW slot 1 (ID)
    addi x28, x0, 99          # SHADOW slot 2 (IF)
t01:
    addi x6, x6, 1            # x6 = 1

    beq  x1, x3, t02          # 5 != 6 -> NOT taken
    addi x7, x0, 1            # x7 = 1
t02:

    # ---- BNE ----
    bne  x1, x3, t03          # 5 != 6 -> TAKEN
    addi x8, x0, 99
    addi x28, x0, 99
t03:
    addi x8, x8, 1            # x8 = 1

    bne  x1, x2, t04          # 5 == 5 -> NOT taken
    addi x9, x0, 1            # x9 = 1
t04:

    # ---- BLT (signed) ----
    blt  x4, x5, t05          # -1 < 1 signed -> TAKEN
    addi x10, x0, 99
    addi x28, x0, 99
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
    addi x28, x0, 99
t08:
    addi x13, x13, 1          # x13 = 1

    bge  x4, x5, t09          # -1 >= 1 signed is false -> NOT taken
    addi x14, x0, 1           # x14 = 1
t09:

    bge  x1, x2, t10          # 5 >= 5 (equal) -> TAKEN
    addi x15, x0, 99
    addi x28, x0, 99
t10:
    addi x15, x15, 1          # x15 = 1

    # ---- BLTU (unsigned): same operands as BLT, opposite outcomes ----
    bltu x5, x4, t11          # 1 < 0xFFFFFFFF unsigned -> TAKEN (BLT was NOT)
    addi x16, x0, 99
    addi x28, x0, 99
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
    addi x28, x0, 99
t14:
    addi x19, x19, 1          # x19 = 1

    bgeu x5, x4, t15          # 1 >= 0xFFFFFFFF is false -> NOT taken (BGE was taken)
    addi x20, x0, 1           # x20 = 1
t15:

    bgeu x1, x2, t16          # 5 >= 5 (equal) -> TAKEN
    addi x21, x0, 99
    addi x28, x0, 99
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

### `tb/programs/phase2_branch_fwd.s`

```asm
# ============================================================
# phase2_branch_fwd.s - forwarding into the branch comparator
# Run: make test PROGRAM=tb/programs/phase2_branch_fwd.s
#
# Every test is built so that reading the STALE register value
# (no forwarding) gives the opposite branch decision.
# Every forward TAKEN branch has two poison instructions in its
# shadow: slot 1 (ID) writes the result register, slot 2 (IF)
# writes x28. x28 must stay 0.
# x2 = 7 is the reference value. Expected at the end:
#   x10 x12 x13 x14 x15 x16 x19 x21 x23 = 1, x11 = 1, x18 = 1, x28 = 0
# ============================================================
    li   x2, 7
    nop
    nop
    nop

    # ---- A1: rs1 from EX/MEM (producer directly before the branch) ----
    addi x1, x0, 7            # producer (old x1 = 0)
    beq  x1, x2, a1_t         # 7 == 7 -> TAKEN (stale 0 would not take it)
    addi x10, x0, 99          # SHADOW slot 1
    addi x28, x0, 99          # SHADOW slot 2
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
    addi x28, x0, 99
a3_t:
    addi x12, x12, 1          # x12 = 1

    # ---- B1: rs1 from MEM/WB (branch two instructions after producer) ----
    addi x7, x0, 7
    nop
    beq  x7, x2, b1_t         # 7 == 7 -> TAKEN
    addi x13, x0, 99
    addi x28, x0, 99
b1_t:
    addi x13, x13, 1          # x13 = 1

    # ---- B2: rs2 from MEM/WB ----
    addi x8, x0, 20
    nop
    blt  x2, x8, b2_t         # 7 < 20 -> TAKEN (stale 0: 7 < 0 is false)
    addi x14, x0, 99
    addi x28, x0, 99
b2_t:
    addi x14, x14, 1          # x14 = 1

    # ---- C: register-file WB->ID bypass (branch three after producer) ----
    addi x9, x0, 7
    nop
    nop
    beq  x9, x2, c1_t         # 7 == 7 -> TAKEN
    addi x15, x0, 99
    addi x28, x0, 99
c1_t:
    addi x15, x15, 1          # x15 = 1

    # ---- D: comparisons against x0 ----
    beq  x0, x0, d1_t         # always TAKEN
    addi x16, x0, 99
    addi x28, x0, 99
d1_t:
    addi x16, x16, 1          # x16 = 1

    addi x17, x0, 5           # producer
    beq  x17, x0, d2_t        # 5 vs 0 -> NOT taken (stale 0 would take it)
    addi x18, x0, 1           # x18 = 1
d2_t:

    addi x0, x0, 5            # write to x0 must be discarded, never forwarded
    beq  x0, x25, d3_t        # x0 reads 0, x25 was never written (0) -> TAKEN
    addi x19, x0, 99
    addi x28, x0, 99
d3_t:
    addi x19, x19, 1          # x19 = 1

    addi x20, x0, 1           # producer
    bne  x20, x0, d4_t        # 1 != 0 -> TAKEN
    addi x21, x0, 99
    addi x28, x0, 99
d4_t:
    addi x21, x21, 1          # x21 = 1

    # ---- E: EX/MEM must beat MEM/WB when both write the same register ----
    addi x22, x0, 1           # older write -> MEM/WB
    addi x22, x0, 7           # newer write -> EX/MEM (x22 = 7)
    beq  x22, x2, e1_t        # must see 7 -> TAKEN (wrong priority sees 1)
    addi x23, x0, 99
    addi x28, x0, 99
e1_t:
    addi x23, x23, 1          # x23 = 1

    ebreak
```

### `tb/programs/phase2_branch_stall.s`

```asm
# ============================================================
# phase2_branch_stall.s - load-use stall and cache-miss stall
#                         interacting with branch redirects
# Run: make test PROGRAM=tb/programs/phase2_branch_stall.s
#
# mem[64] = 7, mem[68] = 9 (same 16B cache block, set 4).
# Blocks at 128 (set 8) and 192 (set 12) are cold -> cache misses.
# Every forward TAKEN branch has two poison instructions in its
# shadow: slot 1 (ID) writes the result register, slot 2 (IF)
# writes x28. x28 must stay 0.
# Expected at the end: x10 x12 x14 x17 x20 = 1, x11 = 1, x13 = 0, x28 = 0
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
    addi x10, x0, 99          # SHADOW slot 1
    addi x28, x0, 99          # SHADOW slot 2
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
    addi x28, x0, 99
s3_t:
    addi x12, x12, 1          # x12 = 1

    # ---- S4: load-use hazard right after a redirect ----
    beq  x0, x0, s4_t         # TAKEN
    addi x13, x0, 99          # wrong path (x13 must stay 0)
    addi x28, x0, 99          # wrong path
s4_t:
    lw   x7, 0(x2)            # first real instruction after the flush
    beq  x7, x5, s4_u         # load-use right after redirect: 7 == 7 -> TAKEN
    addi x14, x0, 99
    addi x28, x0, 99
s4_u:
    addi x14, x14, 1          # x14 = 1

    # ---- S5: independent taken branch behind a load that MISSES ----
    # The redirect must be held until the miss stall ends.
    addi x15, x0, 128         # cold cache block
    lw   x16, 0(x15)          # miss: pipeline stalls ~20 cycles, x16 = 0
    beq  x5, x5, s5_t         # TAKEN, independent of the load
    addi x17, x0, 99
    addi x28, x0, 99
s5_t:
    addi x17, x17, 1          # x17 = 1

    # ---- S6: dependent branch behind a load that MISSES ----
    addi x18, x0, 192         # another cold block
    addi x19, x0, 55          # stale value that must NOT be used
    lw   x19, 0(x18)          # miss, x19 = 0
    beq  x19, x0, s6_t        # 0 == 0 -> TAKEN (stale 55 would not take it)
    addi x20, x0, 99
    addi x28, x0, 99
s6_t:
    addi x20, x20, 1          # x20 = 1

    ebreak
```

## Task 2: new `tb/programs/phase2_branch_edge.s`

```asm
# ============================================================
# phase2_branch_edge.s - boundary compares and branch-sequence edge cases
# Run: make test PROGRAM=tb/programs/phase2_branch_edge.s
#
# x1 = 0x80000000  (signed INT_MIN,  unsigned 2^31)
# x2 = 0x7FFFFFFF  (signed INT_MAX,  unsigned 2^31 - 1)
# x3 = 5           (generic operand, always equal to itself)
# Poison convention: slot 1 writes the result register (99), slot 2
# writes x28 (99). Expected at the end: x10..x17 = 1, x20 = 1,
# x21 = 1, x23 = 1, x24 = 1, x25 = 1, x28 = 0
# ============================================================
    li   x1, 0x80000000
    li   x2, 0x7FFFFFFF
    li   x3, 5
    nop
    nop
    nop

    # ---- BLT (signed): INT_MIN is the smallest value ----
    blt  x1, x2, e01          # INT_MIN < INT_MAX signed -> TAKEN
    addi x10, x0, 99          # SHADOW slot 1
    addi x28, x0, 99          # SHADOW slot 2
e01:
    addi x10, x10, 1          # x10 = 1

    blt  x2, x1, e02          # INT_MAX < INT_MIN signed is false -> NOT taken
    addi x11, x0, 1           # x11 = 1
e02:

    # ---- BGE (signed) ----
    bge  x2, x1, e03          # INT_MAX >= INT_MIN signed -> TAKEN
    addi x12, x0, 99
    addi x28, x0, 99
e03:
    addi x12, x12, 1          # x12 = 1

    bge  x1, x2, e04          # INT_MIN >= INT_MAX signed is false -> NOT taken
    addi x13, x0, 1           # x13 = 1
e04:

    # ---- BLTU (unsigned): same operands as BLT, opposite outcomes ----
    bltu x2, x1, e05          # 0x7FFFFFFF < 0x80000000 unsigned -> TAKEN (BLT was NOT)
    addi x14, x0, 99
    addi x28, x0, 99
e05:
    addi x14, x14, 1          # x14 = 1

    bltu x1, x2, e06          # 0x80000000 < 0x7FFFFFFF unsigned is false -> NOT taken (BLT was taken)
    addi x15, x0, 1           # x15 = 1
e06:

    # ---- BGEU (unsigned): same operands as BGE, opposite outcomes ----
    bgeu x1, x2, e07          # 0x80000000 >= 0x7FFFFFFF unsigned -> TAKEN (BGE was NOT)
    addi x16, x0, 99
    addi x28, x0, 99
e07:
    addi x16, x16, 1          # x16 = 1

    bgeu x2, x1, e08          # 0x7FFFFFFF >= 0x80000000 unsigned is false -> NOT taken (BGE was taken)
    addi x17, x0, 1           # x17 = 1
e08:

    # ---- Target == PC+4: taken branch whose target is the very next instruction ----
    # The copy of the target already sitting in ID and the next one in IF are
    # both squashed and refetched, so each instruction below must run exactly ONCE.
    beq  x3, x3, p4_a         # TAKEN, target == PC+4
p4_a:
    addi x20, x20, 1          # x20 = 1 (x20 = 2 would mean it ran twice)
    addi x21, x21, 1          # x21 = 1 (x21 = 2 would mean it ran twice)

    # ---- Not-taken branch immediately followed by a taken branch ----
    bne  x3, x3, n1_end       # NOT taken (5 == 5)
    beq  x3, x3, n1_t         # TAKEN, directly behind the not-taken branch
    addi x23, x0, 99          # SHADOW slot 1
    addi x28, x0, 99          # SHADOW slot 2
n1_t:
    addi x23, x23, 1          # x23 = 1
n1_end:

    # same pattern, different branch types on the boundary operands
    blt  x2, x1, n2_end       # signed: INT_MAX < INT_MIN is false -> NOT taken
    bltu x2, x1, n2_t         # unsigned: 0x7FFFFFFF < 0x80000000 -> TAKEN
    addi x24, x0, 99
    addi x28, x0, 99
n2_t:
    addi x24, x24, 1          # x24 = 1
n2_end:

    # ---- Taken branch that lands directly on a not-taken branch ----
    beq  x3, x3, n3_a         # TAKEN
    addi x25, x0, 99
    addi x28, x0, 99
n3_a:
    bne  x3, x3, n3_end       # NOT taken, first instruction at the redirect target
    addi x25, x25, 1          # x25 = 1 (the not-taken branch must not flush it)
n3_end:

    ebreak
```

Expected retirements: **18** (5 setup writes, 8 boundary results, 2 for the PC+4 case, 3 for the sequence tests). `li x1, 0x80000000` and `li x2, 0x7FFFFFFF` each expand to `lui` plus `addi`, so each logs two writes.

## Task 3: new `tb/programs/phase2_jal_jalr.s`

The assembler has no `la`, so I get code addresses from link values. `jal x1, f` leaves the return address in `x1`, and `jal xN, <next instruction>` leaves the address of the next instruction.

```asm
# ============================================================
# phase2_jal_jalr.s - JAL / JALR coverage through the shared
#                     jump_taken / jump_target logic
# Run: make test PROGRAM=tb/programs/phase2_jal_jalr.s
#
# A  : standard jal (call) and jalr (ret)
# B  : jalr with an ODD target: (rs1 + imm) & ~1 must clear the LSB
#      B1 imm = 1, B2 odd rs1 forwarded from EX/MEM, B3 odd rs1 from MEM/WB
# C  : a jal and a jalr in the shadow of a taken branch (both slots,
#      both orders): they must not execute, write a link or redirect
# D  : a branch that consumes a link value (PC+4) written by a jump
#
# Wrong-path writes go to x20/x21/x23/x24 (link registers of shadow
# jumps) and x28, so none of them may appear in the trace.
# Expected at the end: x10 x11 x12 x13 x14 x16 x22 x25 x26 x27 = 1
# ============================================================
    addi x3, x0, 5            # always-equal operand for the shadow tests
    nop
    nop
    nop

    # ---- A: standard jal (call) and jalr (ret) ----
    jal  x1, fn_a             # x1 = address of the 'addi x10' below
    addi x10, x10, 1          # return point: runs ONCE, after the return -> x10 = 1
    j    end_a                # skip the function body
fn_a:
    addi x11, x0, 1           # function body -> x11 = 1
    ret                       # jalr x0, x1, 0 -> back to the 'addi x10' above
    addi x28, x0, 99          # SHADOW of ret (must not execute)
    addi x28, x0, 98          # SHADOW of ret
end_a:

    # ---- B1: jalr with imm = 1 -> odd target, LSB must be masked ----
    jal  x1, fn_b1
    addi x12, x12, 1          # return point -> x12 = 1
    j    end_b1
fn_b1:
    addi x13, x0, 1           # x13 = 1
    jalr x0, x1, 1            # (x1 + 1) & ~1 must equal x1
    addi x28, x0, 99          # SHADOW
    addi x28, x0, 98          # SHADOW
end_b1:

    # ---- B2: odd rs1 forwarded from EX/MEM into the jalr ----
    jal  x1, fn_b2
    addi x14, x14, 1          # return point -> x14 = 1
    j    end_b2
fn_b2:
    addi x15, x1, 1           # x15 = x1 + 1 (odd)
    jalr x0, x15, 0           # target = x15 & ~1 = x1
    addi x28, x0, 99          # SHADOW
    addi x28, x0, 98          # SHADOW
end_b2:

    # ---- B3: odd rs1 forwarded from MEM/WB into the jalr ----
    jal  x1, fn_b3
    addi x16, x16, 1          # return point -> x16 = 1
    j    end_b3
fn_b3:
    addi x17, x1, 1           # odd copy of the return address
    nop                       # one instruction between producer and jalr
    jalr x0, x17, 0           # target = x17 & ~1 = x1
    addi x28, x0, 99          # SHADOW
    addi x28, x0, 98          # SHADOW
end_b3:

    # ---- C1: shadow = [jal in ID slot, jalr in IF slot] ----
    beq  x3, x3, c1_t         # TAKEN
    jal  x20, bad             # SHADOW slot 1: must not write x20 or redirect
    jalr x21, x0, 0           # SHADOW slot 2: must not write x21 or jump to PC 0
c1_t:
    addi x22, x0, 1           # x22 = 1

    # ---- C2: shadow = [jalr in ID slot, jal in IF slot] ----
    beq  x3, x3, c2_t         # TAKEN
    jalr x23, x0, 0           # SHADOW slot 1
    jal  x24, bad             # SHADOW slot 2
c2_t:
    addi x25, x0, 1           # x25 = 1

    # ---- D1: a branch consumes the link value written by a jal ----
    jal  x6, d_a              # x6 = address of d_a (target is the next instruction)
d_a:
    addi x6, x6, 8            # x6 = addr(d_a) + 8 = the link the jal below produces
    jal  x5, d_t              # x5 = (PC of this jal) + 4 = addr(d_a) + 8
    addi x28, x0, 99          # SHADOW
    addi x28, x0, 98          # SHADOW
d_t:
    beq  x5, x6, d_ok         # first instruction at the target reads the link -> TAKEN
    addi x26, x0, 99          # SHADOW slot 1
    addi x28, x0, 97          # SHADOW slot 2
d_ok:
    addi x26, x26, 1          # x26 = 1

    # ---- D2: a branch consumes the link value written by a jalr ----
    jal  x1, fn_d             # x1 = address of the 'beq' below
    beq  x7, x8, d2_ok        # first instruction after the return reads x7 -> TAKEN
    addi x27, x0, 99          # SHADOW slot 1
    addi x28, x0, 97          # SHADOW slot 2
d2_ok:
    addi x27, x27, 1          # x27 = 1
    j    end_d2               # skip the function body
fn_d:
    jal  x8, fn_d2            # x8 = address of fn_d2 (target is the next instruction)
fn_d2:
    addi x8, x8, 8            # x8 = addr(fn_d2) + 8 = the link the jalr below produces
    jalr x7, x1, 0            # return to the caller, x7 = (PC of this jalr) + 4
    addi x28, x0, 99          # SHADOW
    addi x28, x0, 98          # SHADOW
end_d2:

    ebreak
bad:
    addi x28, x0, 77          # only reachable if a shadow jump leaked
    ebreak
```

Expected retirements: **24**. If the jump logic is correct, the trace contains no write to `x20`, `x21`, `x23`, `x24` or `x28`.

Two notes on this test:

- **The link-forwarding item.** I can't reach the EX/MEM or MEM/WB forwarding paths for a link value from program order. After a jump resolves, two flush bubbles sit between it and the instruction at its target, so by the time a consumer is in EX the jump has already retired. The reachable path is the regfile WB-to-ID bypass carrying PC+4, and D1 and D2 exercise it for `jal` and `jalr`, with a branch as the consumer.
- **Odd targets.** `imem` ignores the low two address bits, so a missing LSB mask would not misfetch. It would show up as a PC off by 1 in the trace's PC column, which the golden diff catches.

## Task 4: `rtl/id_stage.sv` cleanup

Delete these lines (the pragma pair and the signal go together):

```systemverilog
  /* verilator lint_off UNUSEDSIGNAL */
  logic [31:0] imm_b_phase2_unused;
  assign imm_b_phase2_unused = imm_b; // Used when Phase 2 branch decode is enabled
  /* verilator lint_on UNUSEDSIGNAL */
```

The immediates block then reads:

```systemverilog
  logic [31:0] imm_i, imm_s, imm_b, imm_u, imm_j;
  assign imm_i = {{20{instr[31]}}, instr[31:20]};
  assign imm_s = {{20{instr[31]}}, instr[31:25], instr[11:7]};
  assign imm_b = {{19{instr[31]}}, instr[31], instr[7], instr[30:25], instr[11:8], 1'b0};
  assign imm_u = {instr[31:12], 12'd0};
  assign imm_j = {{11{instr[31]}}, instr[31], instr[19:12], instr[20], instr[30:21], 1'b0};

  always_comb begin
```

`imm_b` is now used by the branch case (`imm = imm_b`), so no warning appears. If the stale "Phase 2: Add 7'b1100011..." comment is still in the `default` case, delete it as well.

## Run and compare

```bash
for t in types fwd stall flush edge; do
  make test PROGRAM=tb/programs/phase2_branch_$t.s 2>&1 | grep -E "^(PASS|FAIL)"
done
make test PROGRAM=tb/programs/phase2_jal_jalr.s 2>&1 | grep -E "^(PASS|FAIL)"
```

Expected retirements: types 27, fwd 23, stall 20, flush 14, edge 18, jal_jalr 24. If one of the two new tests fails, paste the diff and I'll trace it. `phase2_jal_jalr.s` is the more likely to surface a finding, since nothing tested jumps before this.

Two follow-ups:

- **Re-run the full 17-program regression** before pushing.
- **The same reviewer concern applies to F3 in `phase2_branch_flush.s`:** both of its branches have a single poison. To match, add `addi x28, x0, 97` after the first poison and `addi x28, x0, 96` after the second.

When you push, add the two new `.s` files with their `.hex` files and the updated `docs/ai_log.md` and report rows.
````

> **Correction note (added by the student, not part of the AI reply):** The Task 4 snippet above ended with `always_comb begin`, which I misread as code to paste over my file. The AI clarified in a follow-up that only the four lines (the `lint_off` pragma, the `imm_b_phase2_unused` declaration and assignment, and the `lint_on` pragma) are deleted, and the rest of `id_stage.sv` stays unchanged. The regression count in the last follow-up (17 programs) is out of date: after adding the two new tests the regression has 19 programs.

### Verification

- All six programs PASS against `golden_model.py` with the retirement counts I derived by hand: types 27, fwd 23, stall 20, flush 14, edge 18, jal_jalr 24.
- `make clean && make build` with `-Wall` printed no warnings or errors after the `id_stage.sv` change.
- For `phase2_jal_jalr.s` the simulator reported 89 cycles and 42 retired instructions, which matches the CPI model from Phase 2: 42 + 3 + 2 x 22 = 89 cycles.
- **Not verified:** I did not run mutation checks (breaking the IF/ID or ID/EX clear on purpose) to confirm that the new poison slots catch a leak. The reasoning about link-value forwarding is the AI's analysis of the pipeline structure and was not confirmed in a waveform.

---

## Entry 5: PR #5 Verification and Code Review

**Tool:** Antigravity (Google DeepMind)

### Prompt 5

````text
@Git

You are a senior digital design verification engineer reviewing a pull request. Work in Agent mode: run the commands yourself in the terminal, read the files, and base every claim on evidence from the code, logs, or simulation output. Do NOT modify any file in the repo. This is a review only.

## Context
- Repo: RV32I-5Stage-Pipeline (EECG341 course project). 5-stage in-order pipeline (IF, ID, EX, MEM, WB), SystemVerilog, Verilator 5, tests run with `make test PROGRAM=<file.s>`.
- PR #5: "Phase 2: Branch execution + misprediction flush (static not-taken)".
- Base branch: <main>. The current branch is the PR branch.
- Intent: execute BEQ/BNE/BLT/BGE/BLTU/BGEU in EX, keep static not-taken prediction (rtl/branch_predictor.sv stays a stub), and on a taken branch redirect the PC and flush the 2 wrong-path instructions in IF/ID and ID/EX.
- Known facts about the base design (verify them, do not assume):
  * Branch opcode 7'b1100011 currently falls into `default: illegal` in rtl/id_stage.sv. imm_b is already computed there.
  * ctrl_t (rtl/rv32i_pkg.sv) already has is_branch and branch_funct3.
  * rtl/ex_stage.sv produces jump_taken = ctrl.is_jump and jump_target. The target is (rs1_fwd + imm) & ~1 when ctrl.opa_sel == OP_A_RS1, otherwise pc + imm.
  * rtl/core_top.sv flushes IF/ID and ID/EX using jump_taken_ex, and the PC redirect in if_stage uses pc_sel_jump = jump_taken_ex && !mem_stall.
  * This PR does NOT modify core_top.sv. So the branch decision must be folded into jump_taken inside ex_stage.
  * sw/golden_model.py compares only the retirement trace (R lines for register writes, M lines for stores), not the PC trace.

## Step 0: Understand the change
1. Run `git diff --stat <main>...HEAD` and `git log --oneline <main>..HEAD`.
2. List every changed/added file and summarize each change in 1-2 lines.
3. Confirm core_top.sv is really unchanged. Flag any change unrelated to the PR description (for example edits to branch_predictor.sv, hazard_unit.sv, cache, tlb, or existing tests).

## Stage 1: RTL review
Check rtl/id_stage.sv, rtl/ex_stage.sv, and any other changed .sv file:
a. Synthesizability: unintended latches, blocking vs non-blocking misuse, incomplete case/if without default, multiple drivers, combinational loops.
b. id_stage: opcode 7'b1100011 is decoded with is_branch=1, branch_funct3=funct3, imm=imm_b, reg_write=0, mem_read=0, mem_write=0, is_jump=0, wb_sel not causing a write. funct3 = 010 and 011 must set illegal. The `default: illegal` path must still work for other unknown opcodes. Verify the imm_b bit ordering and sign extension against the RV32I spec.
c. Target selection (likely bug): the existing jump_target logic picks rs1+imm when opa_sel == OP_A_RS1. A branch must use pc + imm. Verify id_stage sets opa_sel = OP_A_PC for branches (or that ex_stage otherwise guarantees pc + imm), and that JALR still gets (rs1_fwd + imm) & ~1 and JAL still gets pc + imm. The PC used must be idex_pc_q, the branch's own PC.
d. Comparator in ex_stage must use rs1_fwd / rs2_fwd (post-forwarding), NOT the raw rs1_data / rs2_data. Check all 6 conditions: BEQ, BNE, BLT and BGE (signed), BLTU and BGEU (unsigned). Check the default case is not-taken for unsupported funct3.
e. core_top.sv is NOT modified by this PR. Verify this is still correct: the flush of IF/ID and ID/EX and the PC redirect rely only on jump_taken_ex / jump_target_ex coming from ex_stage. Confirm ex_stage folds the branch decision into jump_taken (gated by ctrl.is_branch) and drives jump_target = pc + imm for branches. Check the existing mem_stall behavior (IF/ID freeze has priority over the flush, pc_sel_jump is masked by !mem_stall) is still correct for a taken branch during a cache miss: the redirect must not be lost, applied twice, or let a wrong-path instruction through.
f. Bubbles: a bubble or flushed instruction has ctrl = '0, so is_branch = 0 and it can never redirect the PC. Confirm the new logic depends on ctrl.is_branch, and does not use anything that survives a flush.
g. Load-use interaction: a branch in ID that depends on a load in EX stalls via hazard_unit. Check a taken branch in EX while stall_id/bubble_ex is asserted for the next instruction: no instruction lost or duplicated.
h. Wrong-path instructions must never reach MEM/WB with valid=1 and reg_write=1 or mem_write=1. Check the valid bits through ID/EX, EX/MEM, MEM/WB.
i. A taken or not-taken branch must write no register and no memory, so it must not appear in retire_log.txt. Confirm this matches golden_model.py.
j. Not-taken branches must not flush or stall anything.
k. Branch right after a branch, branch whose target is the next instruction, branch followed by JAL/JALR, and JAL/JALR still working as before.
l. rtl/branch_predictor.sv remains a static not-taken stub unless the PR description says otherwise.
Cite file names and line numbers.

## Stage 2: Test program and golden model review
The author wrote the tests in assembly and compared them with sw/golden_model.py.
- List every new/changed .s file in tb/programs/. For each branch instruction give: line, type, operands, expected taken/not-taken, forward/backward, and what the 2 instructions after it do (they should be instructions that would visibly corrupt a register or memory if not flushed).
- Coverage vs this checklist: all 6 branch types taken and not-taken; signed vs unsigned edge cases (0x80000000 vs 0x7FFFFFFF, negative vs positive, equal operands); operands forwarded from EX/MEM and from MEM/WB; branch right after a load (load-use); back-to-back branches; branch to the next instruction; branch combined with JAL/JALR; branch in the loop end; branch near a lw/sw so that a cache miss (mem_stall) overlaps the branch. List what is missing and print the assembly I should add (do not add it to the repo).
- Explain which bugs sw/golden_model.py comparison CANNOT detect (it compares only R and M retirement lines, not PC, not cycle timing). For example, a late flush or wrong PC that has no architectural effect.
- Check whether the golden model independently computes expected results (a real ISA model) and whether any test expected values were copied from the DUT.
- Verify the committed .hex files match the .s files: run `python3 sw/asm.py <file>.s -o /tmp/check.hex` and diff against the committed .hex. Also check branch offsets and labels assembled correctly.
- Flag tests that always pass, tests that never reach ebreak, and tests that hide mismatches.

## Stage 3: Re-run and results verification
Files the author committed (screenshots / logs / results): <مسارات الـ screenshots والـ results اللي هو رافعها>
1. Run from a clean state: `make clean` then `make test PROGRAM=<each new .s>`. Report PASS/FAIL and confirm "EBREAK retired" appears in the output (not just "reached MAX_CYCLES").
2. Regression: run `make test PROGRAM=tb/programs/<name>.s` for phase0_basic, phase1_both_operands, phase1_fwd_exmem, phase1_fwd_memwb, phase1_load_use, phase1_priority, phase1_store_data, phase1_x0, sample_hazards, sample_branch, and the phase3_* programs. Report PASS/FAIL for each. Any regression is a blocker.
3. Using dump.vcd (write a small Python VCD parser script if needed, do not install anything big), print per cycle for each branch in the tests: if_pc, ifid_instr_q, idex_pc_q, idex_ctrl_q (is_branch), jump_taken_ex, jump_target_ex, fwd_a_sel, fwd_b_sel, stall_if, stall_id, bubble_ex, mem_stall, memwb_valid_q, memwb_rd_addr_q. For each taken branch verify: the cycle it is in EX, the PC in the next cycle equals the target, IF/ID and ID/EX become bubbles, and no wrong-path instruction appears in retire_log.txt. For each not-taken branch verify nothing is flushed.
4. Compare retire_log.txt with golden_log.txt line by line and report the first mismatch (line number, expected vs actual).
5. Compare your fresh results with the screenshots/results the author committed and report any difference (cycle counts, values, signals shown).
6. List the exact signals and time ranges I should check manually in the waveform to confirm the taken-branch case.

## Output format
1. Verdict: Approve / Request changes / Block, with a one-line reason.
2. Issues table: file | line | severity (critical/major/minor) | description | suggested fix.
3. Missing tests I should add (with assembly).
4. Regression results table (program | PASS/FAIL).
5. Checklist of what I should re-run before approving.
6. Questions I should ask the author.

Be specific and cite file names and line numbers. If something is unclear or you cannot verify it, say so instead of guessing.
````

### Reply 5

````markdown
### 1. Verdict
**Request changes** — RTL changes in [id_stage.sv](../rtl/id_stage.sv) and [ex_stage.sv](../rtl/ex_stage.sv) are functionally clean and pass all 17 simulations with zero regressions, but the PR has **zero `jal`/`jalr` coverage** (despite modifying the shared `jump_taken`/`jump_target` mux in `ex_stage.sv`) and misses several required branch test cases (`0x80000000` vs `0x7FFFFFFF`, branch to `PC+4`, back-to-back not-taken→taken branches, and 2-instruction shadow padding on most forward branches).

---

### Step 0: Change Summary & Scope Check
`git log --oneline main..HEAD`:
- `49589cc docs: add AI prompt/reply log for phase 2`
- `da16989 Phase 2: conditional branch execution + flush, with tests and logs`

`git diff --stat main...HEAD` (18 files changed):
- [id_stage.sv](../rtl/id_stage.sv) (+16/-2): Decodes `7'b1100011` (`is_branch=1`, `branch_funct3=funct3`, `opa_sel=OP_A_PC`, `opb_sel=OP_B_RS2`, `alu_op=ALU_ADD`, `imm=imm_b`; `funct3` `3'b010`/`3'b011` set `ctrl.illegal=1`). Removes Phase 2 TODO comment in `default`.
- [ex_stage.sv](../rtl/ex_stage.sv) (+35/-6): Adds branch comparator on `rs1_fwd`/`rs2_fwd`, computes `branch_taken` and `branch_target = pc + imm`, folds `branch_taken` into `jump_taken`, and selects `branch_target` when `ctrl.is_branch`.
- [phase2_branch_types.s](../tb/programs/phase2_branch_types.s) & [phase2_branch_types.hex](../tb/programs/phase2_branch_types.hex): Tests all 6 branch types (taken/not-taken, `-1` vs `1`, equal operands, backward `blt` loop).
- [phase2_branch_fwd.s](../tb/programs/phase2_branch_fwd.s) & [phase2_branch_fwd.hex](../tb/programs/phase2_branch_fwd.hex): Tests EX/MEM, MEM/WB, WB-to-ID bypass, `x0`, and EX/MEM-over-MEM/WB priority forwarding into branches.
- [phase2_branch_flush.s](../tb/programs/phase2_branch_flush.s) & [phase2_branch_flush.hex](../tb/programs/phase2_branch_flush.hex): Tests 2-cycle shadow flush (`sw`/`lw`/`ebreak`, wrong-path branch, chained taken branch, not-taken non-flush, backward loop store shadow).
- [phase2_branch_stall.s](../tb/programs/phase2_branch_stall.s) & [phase2_branch_stall.hex](../tb/programs/phase2_branch_stall.hex): Tests load-use stalls and D-cache miss `mem_stall` interacting with branches.
- [sample_branch.hex](../tb/programs/sample_branch.hex): Newly committed `.hex` for existing `sample_branch.s`.
- [Results/phase2_branch_flushDOTs_PASS.png](../Results/phase2_branch_flushDOTs_PASS.png), [Results/phase2_branch_fwdDOTs_PASS.png](../Results/phase2_branch_fwdDOTs_PASS.png), [Results/phase2_branch_stallDOTs_PASS.png](../Results/phase2_branch_stallDOTs_PASS.png), [Results/phase2_branch_typesDOTs_PASS.png](../Results/phase2_branch_typesDOTs_PASS.png), [Results/sample_branchDOTs_PASS.png](../Results/sample_branchDOTs_PASS.png), [WFs/Phase_2/branch_flush.png](../WFs/Phase_2/branch_flush.png): Author's simulation logs and GTKWave waveform.
- [docs/ai_log.md](../docs/ai_log.md): Verbatim AI prompt/reply log for Phase 2 (expanded in commit `49589cc`).

Confirmed unchanged (`git diff main...HEAD` empty): [core_top.sv](../rtl/core_top.sv), [branch_predictor.sv](../rtl/branch_predictor.sv), [hazard_unit.sv](../rtl/hazard_unit.sv), [cache.sv](../rtl/cache.sv), [tlb.sv](../rtl/tlb.sv), [sample_branch.s](../tb/programs/sample_branch.s), and all existing Phase 0/1/3 tests.

---

### Stage 1: RTL Verification Findings
- **Synthesizability**: `make build` (`verilator --binary --timing --trace --assert -Wall ...`) compiles cleanly with 0 warnings/errors. All combinational blocks have defaults (`ctrl = '0; imm = 32'd0;` in [id_stage.sv#L59-L60](../rtl/id_stage.sv#L59-L60); `default: branch_cond = 1'b0;` in [ex_stage.sv#L70](../rtl/ex_stage.sv#L70); full `if/else` in [ex_stage.sv#L81-L87](../rtl/ex_stage.sv#L81-L87)). No latches, multiple drivers, or combinational loops.
- **Decode & `imm_b`**: [id_stage.sv#L49](../rtl/id_stage.sv#L49) matches RV32I B-immediate (`{{19{instr[31]}}, instr[31], instr[7], instr[30:25], instr[11:8], 1'b0}`). [id_stage.sv#L174-L186](../rtl/id_stage.sv#L174-L186) sets `is_branch=1`, `branch_funct3=funct3`, `opa_sel=OP_A_PC`, `imm=imm_b`, leaves `reg_write=0`/`mem_read=0`/`mem_write=0`/`is_jump=0`/`wb_sel=WB_ALU` from `'0`, flags `funct3==3'b010 || 3'b011` as `illegal=1`, and preserves `default: ctrl.illegal = 1'b1;` at [id_stage.sv#L199-L201](../rtl/id_stage.sv#L199-L201).
- **Target selection & comparator**: [ex_stage.sv#L62-L75](../rtl/ex_stage.sv#L62-L75) compares `rs1_fwd`/`rs2_fwd` for all 6 conditions (`$signed` for `BLT`/`BGE`, unsigned for `BLTU`/`BGEU`, `default: 1'b0`), gates `branch_taken = ctrl.is_branch && branch_cond`, and computes `branch_target = pc + imm` where `pc` is `idex_pc_q` ([core_top.sv#L138](../rtl/core_top.sv#L138)). [ex_stage.sv#L81-L87](../rtl/ex_stage.sv#L81-L87) routes `ctrl.is_branch -> branch_target`, preserving `JALR` (`(rs1_fwd + imm) & ~32'd1`) and `JAL` (`pc + imm`).
- **Pipeline / Stall / Bubble interactions ([core_top.sv](../rtl/core_top.sv))**:
  - **Flush & `mem_stall`**: When `mem_stall=1`, `ifid` ([L44-L49](../rtl/core_top.sv#L44-L49)) and `idex` ([L98-L105](../rtl/core_top.sv#L98-L105)) freeze (higher priority than `jump_taken_ex`), `pc_sel_jump` is masked by `!mem_stall` ([L29](../rtl/core_top.sv#L29)), and any retiring MEM/WB write is captured into `idex_rs1_q`/`idex_rs2_q` ([L100-L103](../rtl/core_top.sv#L100-L103)). Once `mem_stall` clears, `jump_taken_ex` redirects `if_pc` and flushes `ifid` + `idex` for one cycle without losing or duplicating the redirect.
  - **Bubbles & wrong-path**: Flushed `ifid` (`valid=0`, `NOP`) and `idex` (`valid=0`, `ctrl='0`) force `is_branch=0` and `is_jump=0`; wrong-path instructions in `ifid` (`branch+4`) and `if_pc` (`branch+8`) never enter EX/MEM/WB with `valid=1`.
  - **Load-use**: Load in EX + dependent branch in ID asserts `stall_if`/`stall_id`/`bubble_ex` ([hazard_unit.sv#L68-L73](../rtl/hazard_unit.sv#L68-L73)), stalling the branch 1 cycle in ID while inserting a bubble, then forwarding from MEM/WB when the branch reaches EX. A branch in EX has `mem_read=0`, so `load_use` cannot coincide with `jump_taken_ex`.
  - **Branch retirement**: Branches have `reg_write=0` and `mem_write=0`, so neither [tb_core.sv#L95-L102](../tb/tb_core.sv#L95-L102) nor [golden_model.py#L184-L197](../sw/golden_model.py#L184-L197) writes an `R`/`M` line.
  - **`branch_predictor.sv`**: Remains a static not-taken stub ([branch_predictor.sv#L34-L35](../rtl/branch_predictor.sv#L34-L35)).

---

### Stage 2: Test Inventory, Hex Verification & Golden Model Limitations

**Hex assembly check**: Running `python3 sw/asm.py <file>.s` against all 5 committed `.hex` files (`phase2_branch_flush`, `phase2_branch_fwd`, `phase2_branch_stall`, `phase2_branch_types`, `sample_branch`) produced **exact 0-diff matches**.

**Branch inventory across PR test files**:
- [phase2_branch_flush.s](../tb/programs/phase2_branch_flush.s):
  - L20 `beq x1,x1,f1_t` (5==5, T, fwd +16): shadow +4 `sw x3,0(x2)` (would store 77), +8 `lw x4,0(x2)` (would write `x4`).
  - L28 `bne x1,x0,f2_t` (5!=0, T, fwd +16): shadow +4 `beq x0,x0,f2_w` (wrong-path branch to `x11=88`), +8 `addi x11,x0,99` (would write `x11=99`).
  - L29 `beq x0,x0,f2_w` (wrong-path, flushed): shadow +4 `addi x11,x0,99`, +8 `addi x11,x0,88`.
  - L37 `beq x1,x1,f3_a` (5==5, T, fwd +8): shadow +4 `addi x12,x0,99`, **+8 is target `f3_a`** (`beq x1,x1,f3_b`).
  - L40 `beq x1,x1,f3_b` (5==5, T, fwd +8): shadow +4 `addi x12,x0,98`, **+8 is target `f3_b`** (`addi x12,x12,1`).
  - L46 `bne x1,x1,f4_t` (5!=5, NT, fwd +12): +4/+8 `addi x13,x0,1` and `addi x14,x0,2` (must execute).
  - L57 `bne x16,x17,f5_loop` (1!=2 T then 2!=2 NT, bwd -4): shadow +4 `sw x16,8(x2)` (would store 1 if leaked), +8 `ebreak` (would halt early).
- [phase2_branch_fwd.s](../tb/programs/phase2_branch_fwd.s):
  - L17 `beq x1,x2,a1_t` (EX/MEM `x1=7`, T, fwd +8), L24 `bne x2,x3,a2_t` (EX/MEM `x3=7`, NT, fwd +8), L31 `blt x5,x6,a3_t` (MEM/WB `x5=3`, EX/MEM `x6=4`, T, fwd +8), L39 `beq x7,x2,b1_t` (MEM/WB `x7=7`, T, fwd +8), L47 `blt x2,x8,b2_t` (MEM/WB `x8=20`, T, fwd +8), L56 `beq x9,x2,c1_t` (WB→ID bypass, T, fwd +8), L62 `beq x0,x0,d1_t` (T, fwd +8), L68 `beq x17,x0,d2_t` (EX/MEM `x17=5`, NT, fwd +8), L73 `beq x0,x25,d3_t` (0==0 after `addi x0,x0,5`, T, fwd +8), L79 `bne x20,x0,d4_t` (EX/MEM `x20=1`, T, fwd +8), L87 `beq x22,x2,e1_t` (EX/MEM=7 > MEM/WB=1, T, fwd +8). *Note: all 9 taken branches have target at `branch+8`, so +4 writes `99` to destination reg while +8 is the target itself.*
- [phase2_branch_stall.s](../tb/programs/phase2_branch_stall.s):
  - L21 `beq x1,x5,s1_t` (after `lw x1`, T, fwd +8), L28 `bne x5,x3,s2_t` (after `lw x3`, NT, fwd +8), L34 `bne x4,x0,s3_t` (after `lw x4`, T, fwd +8), L40 `beq x0,x0,s4_t` (T, fwd +8), L44 `beq x7,x5,s4_u` (after `lw x7` at redirect target, T, fwd +8), L53 `beq x5,x5,s5_t` (behind missing `lw x16`, T, fwd +8), L62 `beq x19,x0,s6_t` (behind missing `lw x19`, T, fwd +8). *Again, all 6 taken branches have target at `branch+8`.*
- [phase2_branch_types.s](../tb/programs/phase2_branch_types.s):
  - L25 `beq x1,x2,t01` (5==5, T, +8), L30 `beq x1,x3,t02` (5!=6, NT, +8), L35 `bne x1,x3,t03` (5!=6, T, +8), L40 `bne x1,x2,t04` (5==5, NT, +8), L45 `blt x4,x5,t05` (-1<1, T, +8), L50 `blt x5,x4,t06` (1<-1, NT, +8), L54 `blt x1,x2,t07` (5<5, NT, +8), L59 `bge x5,x4,t08` (1>=-1, T, +8), L64 `bge x4,x5,t09` (-1>=1, NT, +8), L68 `bge x1,x2,t10` (5>=5, T, +8), L74 `bltu x5,x4,t11` (1<0xFFFFFFFF, T, +8), L79 `bltu x4,x5,t12` (0xFFFFFFFF<1, NT, +8), L83 `bltu x1,x2,t13` (5<5, NT, +8), L88 `bgeu x4,x5,t14` (0xFFFFFFFF>=1, T, +8), L93 `bgeu x5,x4,t15` (1>=0xFFFFFFFF, NT, +8), L97 `bgeu x1,x2,t16` (5>=5, T, +8), L107 `blt x22,x23,back_loop` (0→3, T×2 then NT, bwd -4; shadow +4 `addi x24,x0,1`, +8 `ebreak`).
- [sample_branch.s](../tb/programs/sample_branch.s) (existing on `main`, `.hex` added in PR):
  - L12 `bne x1,x2,loop` (sum 1..5, T×4 then NT, bwd -8; shadow +4 `sw x3,4(x0)`, +8 `ebreak`).

**Golden model independence & blind spots**:
- [golden_model.py](../sw/golden_model.py) implements an independent behavioral RV32I ISA simulator (`RV32ICore.step()`), and test expected values are derived from distinctive sentinel values (`99`, `88`, `77`), not copied from DUT output.
- **Bugs `golden_model.py` CANNOT detect**: Because [tb_core.sv#L95-L102](../tb/tb_core.sv#L95-L102) only logs `R` (`reg_write && rd!=0`) and `M` (`mem_write`) lines, trace comparison misses: (1) unnecessary flushes/stalls on not-taken branches or extra stall cycles on taken branches; (2) wrong-path `nop`, `addi x0`, or `lw x0` instructions leaking past a flush; (3) a taken branch to `PC+4` executing a non-logging `PC+4` instruction twice; (4) wrong branch target PCs that land in `nop` padding before the intended target; and (5) `pc[1:0]` alignment bugs masked by `imem` word-indexing `addr[IDX_W+1:2]`.

---

### 2. Issues Table

| File | Line | Severity | Description | Suggested Fix |
| :--- | :--- | :--- | :--- | :--- |
| [tb/programs/*.s](../tb/programs/phase2_branch_flush.s) | — | **major** | **Zero `jal`/`jalr` tests in the entire repo**, despite modifying the shared `jump_taken`/`jump_target` mux in [ex_stage.sv#L81-L87](../rtl/ex_stage.sv#L81-L87). Neither standalone `jal`/`jalr` nor branch+`jal`/`jalr` shadow/forwarding is verified. | Add a test exercising `jal`, `jalr` (with `rs1` forwarding and odd-bit masking `& ~1`), `jal`/`jalr` in a taken branch's 2-instruction shadow, and forwarding `WB_PC4` into a branch. |
| [phase2_branch_types.s](../tb/programs/phase2_branch_types.s), [phase2_branch_fwd.s](../tb/programs/phase2_branch_fwd.s), [phase2_branch_stall.s](../tb/programs/phase2_branch_stall.s) | e.g. [L25-L28](../tb/programs/phase2_branch_types.s#L25-L28), [L17-L20](../tb/programs/phase2_branch_fwd.s#L17-L20) | **major** | Most forward taken branches place only **1 instruction** before the label (`target == branch + 8`). The 2nd shadow slot (`IF`) is the target instruction itself rather than a distinct poison instruction, weakening detection of partial-flush or `+4`-offset redirect bugs. | Add a second poison instruction (e.g., `addi x28, x0, 99` or `sw`) in the 2nd shadow slot on forward taken branch tests. |
| [phase2_branch_types.s](../tb/programs/phase2_branch_types.s) | [L44-L100](../tb/programs/phase2_branch_types.s#L44-L100) | **minor** | Missing signed/unsigned boundary test `0x80000000` (`INT32_MIN`) vs `0x7FFFFFFF` (`INT32_MAX`), which specifically catches signed-subtraction overflow comparators. | Add `blt`/`bge`/`bltu`/`bgeu` tests comparing `0x80000000` and `0x7FFFFFFF` (plus two negative numbers). |
| [phase2_branch_flush.s](../tb/programs/phase2_branch_flush.s) | [L36-L51](../tb/programs/phase2_branch_flush.s#L36-L51) | **minor** | Missing **branch targeting `PC + 4`** (next instruction), **not-taken branch immediately followed by taken branch** (adjacent PCs), and **large positive `imm_b[11]`/`imm_b[10:5]` offsets** (current forward offsets are only `+8..+16`). | Add a `beq` to `next:` (`PC+4`), a consecutive `beq (NT)` → `bne (T)` pair, and a forward jump exercising `imm_b[11]` or `imm_b[10:5]`. |
| [id_stage.sv](../rtl/id_stage.sv) | [L53-L56](../rtl/id_stage.sv#L53-L56) | **minor** | Redundant `imm_b_phase2_unused` signal and `lint_off UNUSEDSIGNAL` pragma left over from Phase 1 now that `imm_b` is used at [L183](../rtl/id_stage.sv#L183). | Remove lines 53–56 in [id_stage.sv](../rtl/id_stage.sv#L53-L56). |

*(Note: `sw` cache miss overlapping a branch and `memwb` retiring on cycle 0 of `mem_stall` into a stalled branch are also untested in [phase2_branch_stall.s](../tb/programs/phase2_branch_stall.s), though `lw` miss + taken branch in EX is verified in `S5`/`S6`.)*

---

### 3. Missing Tests to Add (Assembly)

Add this as a new test (e.g., `tb/programs/phase2_edge_cases.s`) or append to the existing Phase 2 tests:

```asm
# ============================================================
# Missing Phase 2 edge cases:
#   1. Signed overflow boundary: 0x80000000 vs 0x7FFFFFFF
#   2. Branch whose target is PC+4 (must execute target ONCE)
#   3. Back-to-back: NOT-taken branch immediately followed by TAKEN branch
#   4. JAL / JALR regression, WB_PC4 forwarding into branch,
#      and JAL/JALR inside a taken branch's 2-instruction shadow
#   5. 2-instruction poison shadow on forward taken branches
# ============================================================
    li   x1, 0x80000000        # INT32_MIN (largest unsigned > 0x7FFFFFFF)
    li   x2, 0x7FFFFFFF        # INT32_MAX
    nop
    nop
    nop

    # ---- 1. Signed vs Unsigned overflow boundary (0x80000000 vs 0x7FFFFFFF) ----
    blt  x1, x2, edge_blt_t    # signed: INT32_MIN < INT32_MAX -> TAKEN
    addi x10, x0, 99           # shadow +4
    addi x10, x0, 98           # shadow +8 (distinct from target)
edge_blt_t:
    addi x10, x10, 1           # x10 = 1

    bge  x1, x2, edge_bge_nt   # signed: INT32_MIN >= INT32_MAX -> NOT taken
    addi x11, x0, 1            # x11 = 1
edge_bge_nt:

    bltu x1, x2, edge_bltu_nt  # unsigned: 0x80000000 < 0x7FFFFFFF -> NOT taken
    addi x12, x0, 1            # x12 = 1
edge_bltu_nt:

    bgeu x1, x2, edge_bgeu_t   # unsigned: 0x80000000 >= 0x7FFFFFFF -> TAKEN
    addi x13, x0, 99           # shadow +4
    addi x13, x0, 98           # shadow +8
edge_bgeu_t:
    addi x13, x13, 1           # x13 = 1

    # ---- 2. Branch to next instruction (target == PC + 4) ----
    addi x14, x0, 0
    beq  x0, x0, next_pc4      # TAKEN to PC+4; must flush & execute next_pc4 ONCE
next_pc4:
    addi x14, x14, 1           # x14 = 1 (if not flushed, would run twice -> 2)

    # ---- 3. Consecutive NOT-taken branch -> TAKEN branch ----
    bne  x0, x0, nt_skip       # NOT taken (in EX while next bne is in ID)
    beq  x0, x0, nt_then_t     # TAKEN immediately after
    addi x15, x0, 99           # shadow +4
    addi x15, x0, 98           # shadow +8
nt_skip:
    addi x15, x0, 77
nt_then_t:
    addi x15, x15, 1           # x15 = 1

    # ---- 4. JAL / JALR + branch interaction ----
    # 4a. JAL in taken branch shadow must NOT link or jump
    beq  x0, x0, skip_jal_shadow
    jal  x16, bad_jal_target   # shadow +4 (must be flushed!)
    jalr x17, x1, 0            # shadow +8 (must be flushed!)
bad_jal_target:
    addi x16, x0, 99
skip_jal_shadow:
    # 4b. JAL works and forwards WB_PC4 to a branch immediately after
    jal  x18, after_jal        # x18 = PC+4
    addi x19, x0, 99           # JAL shadow +4
    addi x19, x0, 98           # JAL shadow +8
after_jal:
    bne  x18, x0, jal_fwd_ok   # x18 forwarded from EX/MEM (WB_PC4) != 0 -> TAKEN
    addi x19, x0, 77           # shadow +4
    addi x19, x0, 76           # shadow +8
jal_fwd_ok:
    addi x19, x19, 1           # x19 = 1

    # 4c. JALR with bit-0 clearing (LSB=1) and NOT-taken branch -> JALR
    auipc x20, 0               # x20 = PC of this auipc
    addi  x20, x20, 21         # target = +20 bytes, bit0=1 to test & ~1
    bne   x0, x0, bad_jalr     # NOT taken
    jalr  x21, x20, 0          # TAKEN to (x20 & ~1) = auipc_pc + 20
    addi  x22, x0, 99          # JALR shadow +4
    addi  x22, x0, 98          # JALR shadow +8
bad_jalr:
    addi  x22, x0, 77
    addi  x22, x22, 1          # landed here via JALR -> x22 = 1

    ebreak
```

---

### Stage 3 & 4. Regression & Fresh Simulation Results

All commands were run cleanly (`make clean && make build`, then `make test PROGRAM=...`). Every test printed `tb_core: EBREAK retired` and `PASS: ... matches golden_model.py`.

| Program | Status | Cycles | Retired (R/M log lines) | EBREAK PC | Author Screenshot Match |
| :--- | :--- | :---: | :---: | :---: | :--- |
| `phase2_branch_flush.s` | **PASS** | 59 | 25 (14) | `0x00000078` | Exact match (`59 cyc`, `Hits=0 Misses=1 Stall=21`) |
| `phase2_branch_fwd.s` | **PASS** | 64 | 43 (23) | `0x000000cc` | Exact match (`64 cyc`, `Hits=0 Misses=0 Stall=0`) |
| `phase2_branch_stall.s` | **PASS** | 114 | 31 (20) | `0x00000090` | Exact match (`114 cyc`, `Hits=5 Misses=3 Stall=63`) |
| `phase2_branch_types.s` | **PASS** | 73 | 50 (27) | `0x000000d4` | Exact match (`73 cyc`, `Hits=0 Misses=0 Stall=0`) |
| `sample_branch.s` | **PASS** | 52 | 20 (14) | `0x0000001c` | Exact match (`52 cyc`, `Hits=0 Misses=1 Stall=21`) |
| `phase0_basic.s` | **PASS** | 57 | 33 (20) | `0x00000080` | — |
| `phase1_both_operands.s` | **PASS** | 12 | 9 (8) | `0x00000020` | — |
| `phase1_fwd_exmem.s` | **PASS** | 8 | 5 (4) | `0x00000010` | — |
| `phase1_fwd_memwb.s` | **PASS** | 12 | 9 (5) | `0x00000020` | — |
| `phase1_load_use.s` | **PASS** | 35 | 9 (8) | `0x00000020` | — |
| `phase1_priority.s` | **PASS** | 7 | 4 (3) | `0x0000000c` | — |
| `phase1_store_data.s` | **PASS** | 30 | 6 (5) | `0x00000014` | — |
| `phase1_x0.s` | **PASS** | 10 | 7 (3) | `0x00000018` | — |
| `sample_hazards.s` | **PASS** | 33 | 8 (7) | `0x0000001c` | — |
| `phase3_conflict.s` | **PASS** | 523 | 42 (41) | `0x000000a4` | — |
| `phase3_spatial.s` | **PASS** | 120 | 33 (32) | `0x00000080` | — |
| `phase3_temporal.s` | **PASS** | 84 | 42 (41) | `0x000000a4` | — |

**`retire_log.txt` vs `golden_log.txt` line-by-line diff**: 0 mismatches across all 5 Phase 2 programs (`phase2_branch_flush`: 14/14, `phase2_branch_fwd`: 23/23, `phase2_branch_stall`: 20/20, `phase2_branch_types`: 27/27, `sample_branch`: 14/14).

**VCD cycle-by-cycle verification summary** (parsed across all 5 Phase 2 `dump.vcd` traces):
- Every taken branch (`is_branch=1 && jump_taken_ex=1 && !mem_stall`) redirected `if_pc` on the next clock edge to `jump_target_ex` and cleared `ifid_valid_q=0`, `ifid_instr_q=0x00000013`, `idex_valid_q=0`, `idex_ctrl_q=0` (`is_branch=0`).
- Every not-taken branch (`jump_taken_ex=0`) asserted zero flush and zero stall (`stall_if=0`, `stall_id=0`, `bubble_ex=0`).
- In `phase2_branch_stall`, `S5` (`beq x5,x5,s5_t` at `idex_pc_q=0x6c`) held `jump_taken_ex=1`, `jump_target_ex=0x74` across 21 `mem_stall=1` cycles (`585 ns–785 ns`, cycles 57–77); when `mem_stall` dropped at `795 ns` (cycle 78), cycle 79 (`805 ns`) redirected `if_pc=0x74` and flushed `ifid`/`idex` cleanly once. `S6` (`beq x19,x0,s6_t` at `0x84`) stalled 1 cycle via `load_use` (`stall_if=stall_id=bubble_ex=1`), waited in `ifid` during the `lw x19` cache miss, and received `fwd_a_sel=2'b10` (MEM/WB) at `1085 ns` (cycle 107).
- [WFs/Phase_2/branch_flush.png](../WFs/Phase_2/branch_flush.png) matches the fresh `sample_branch` VCD trace (`75–85 ns`: `idex_pc_q=0x14`, `ifid_pc_q=0x18`, `if_pc=0x1c`, `jump_taken_ex=1`, `jump_target_ex=0x0c`; `85–95 ns`: `if_pc=0x0c`, `ifid_valid_q=0`, `idex_valid_q=0`).

**Exact signals and time ranges for manual waveform inspection**:
- Signals to watch: `tb_core.dut.if_pc`, `tb_core.dut.ifid_valid_q`, `tb_core.dut.ifid_pc_q`, `tb_core.dut.ifid_instr_q`, `tb_core.dut.idex_valid_q`, `tb_core.dut.idex_pc_q`, `tb_core.dut.idex_ctrl_q`, `tb_core.dut.jump_taken_ex`, `tb_core.dut.jump_target_ex`, `tb_core.dut.fwd_a_sel`, `tb_core.dut.fwd_b_sel`, `tb_core.dut.stall_if`, `tb_core.dut.stall_id`, `tb_core.dut.bubble_ex`, `tb_core.dut.mem_stall`, `tb_core.dut.memwb_valid_q`, `tb_core.dut.memwb_rd_addr_q`.
- Time ranges (`10 ns` period, posedge at `5, 15, 25... ns`):
  - `sample_branch`: `65–105 ns` (1st taken backward branch + flush), `265–295 ns` (final loop fall-through not-taken branch).
  - `phase2_branch_flush`: `75–105 ns` (`F1` `sw`/`lw` shadow flush), `115–145 ns` (`F2` wrong-path branch flush), `295–355 ns` (`F5` backward loop taken then fall-through).
  - `phase2_branch_stall`: `405–455 ns` (`S3` load-use stall + MEM/WB forward + taken flush), `575–825 ns` (`S5` 21-cycle `mem_stall` holding taken branch in EX until `795 ns`).

---

### 5. Checklist Before Approving
- [ ] Add `jal`/`jalr` + branch interaction test and re-run `make test` on it.
- [ ] Add `0x80000000` vs `0x7FFFFFFF`, branch-to-`PC+4`, and consecutive not-taken→taken branch tests.
- [ ] Pad forward taken branch shadows to 2 poison instructions in `phase2_branch_types.s`, `phase2_branch_fwd.s`, and `phase2_branch_stall.s` (and re-run `sw/asm.py` to regenerate committed `.hex` files).
- [ ] Remove dead `imm_b_phase2_unused` wire in [id_stage.sv#L53-L56](../rtl/id_stage.sv#L53-L56).
- [ ] Re-run `make clean && make build` and all Phase 0/1/2/3 tests, verifying `EBREAK retired` and `PASS` on each.

---

### 6. Questions for the Author
1. Did you verify `jal` and `jalr` after editing the `jump_taken`/`jump_target` mux in `ex_stage.sv`? Why are there no `jal`/`jalr` tests in `tb/programs/`?
2. In `phase2_branch_types.s`, `phase2_branch_fwd.s`, and `phase2_branch_stall.s`, why did the forward taken branches only put 1 instruction (`branch+4`) before the target label instead of 2 (`branch+4` and `branch+8`) to test both flushed pipeline stages independently?
3. Are you planning to remove the Phase 1 `imm_b_phase2_unused` workaround in `id_stage.sv` in this PR?
````

---

# AI Usage Log: Phase 2 Dynamic Branch Predictor (2-Bit BHT + Tagged BTB)

See [`docs/ai_log_bp.md`](./ai_log_bp.md) for the complete Phase 2 dynamic branch predictor, CPI benchmarking, waveform verification, and stress-testing AI usage log.

---

## Entry 6: Phase 2 Part B, precise exceptions and handler redirect

**Tool:** Claude (Anthropic), chat interface
**Task:** Phase 2 Part B (Detect, Carry along, Take in order, Flush, Save state, Redirect)
**Branch:** `feat/exceptions`

> **Note on format:** the conversation was held in Egyptian Arabic and was very long. The prompts below are English rewrites of the student's actual requests (same intent, cleaned up), not character-for-character copies. Each reply is **abridged** to the code, results and corrections that mattered.

### Prompt 6.1

````text
I own Part B of Phase 2 (precise exceptions and handler redirect) in our RV32I 5-stage pipeline project (EECG341). Before I write any code, I need to understand the repository thoroughly. Please clone it and walk me through:

1. How an instruction moves through the pipeline and where retirement is observed.
2. How the existing jump redirect and flush work, since a trap will reuse that mechanism.
3. Which exception flags already exist in the decode stage and who consumes them.
4. What the golden model expects when a trap occurs (trace contents, trap vector, CSRs).
5. Which infrastructure pieces (Makefile, assembler, run_test.py) need changes to test traps.

Base every claim on the code and on simulation results, and tell me where you are unsure.
Repo: https://github.com/ebrahimedress05/RV32I-5Stage-Pipeline
````

### Reply 6.1 (abridged)

````markdown
Cloned the repo, read the RTL, golden model, testbench and assembler, and ran the existing tests. Key points for Part B:

- Retirement is observed at MEM/WB (`memwb_*_q`). A trapping instruction must never reach it.
- Jumps already resolve in EX and flush IF/ID and ID/EX through `jump_taken_ex`. A trap can reuse the same redirect, with two differences: the target is the trap vector, and the faulting instruction itself must become a bubble in EX/MEM.
- `illegal` and `is_ecall` are already decoded in `id_stage` and travel in `ctrl_t`, but nothing consumes them yet. Misaligned load/store can only be detected in EX (the address is the ALU result), before the store reaches the cache in MEM.
- The redirect must be gated by `!mem_stall` so an older load missing in the cache still retires first.
- The golden model has no CSRs: a trap is not logged, and the PC goes to `--trap-vector`.
- Infrastructure gaps: the assembler had no `.org`, and the trap vector was not passed by the Makefile.
````

### Prompt 6.2

````text
The project guide requires the design to record the faulting PC and the cause in the registers it uses (commonly mepc and mcause). You described these as optional earlier. Please implement them as internal registers (no CSR instructions), make sure they are written only once when the trap is actually taken (not repeatedly while a cache-miss stall holds the trap in EX), and tell me how to verify them, since the golden model does not compare them.
````

### Reply 6.2 (abridged)

````markdown
Correct, the guide lists "Save state" as a requirement. I had called mepc/mcause optional because the golden model does not compare them. They are added as internal registers, saved once when the trap is actually taken:

```systemverilog
always_ff @(posedge clk or negedge rst_n) begin
  if (!rst_n) begin
    mepc_q   <= 32'd0;
    mcause_q <= 32'd0;
  end else if (trap_ex && !mem_stall) begin
    mepc_q   <= idex_pc_q;
    mcause_q <= exc_cause_ex;
  end
end
```

`!mem_stall` stops the registers from being written repeatedly while a trap waits in EX for a cache miss. Because the golden model does not compare these registers, they are checked by simulation-only assertions (legal cause values, word-aligned `mepc_q`) and by a `TRAP: mepc=... mcause=...` line printed per trap. Expected values: ecall gives mepc=0x08 mcause=11, illegal gives mepc=0x04 mcause=2, and the misaligned mix gives four loads (cause 4) then two stores (cause 6).

Result on the student's machine: the printed values matched, and the regression stayed all PASS.
````

### Prompt 6.3

````text
Please audit my Part B work against the six requirements in the guide (Detect, Carry along, Take in order, Flush, Save state, Redirect) and the four listed pitfalls. List what is fully covered, what is only partially covered, and what is missing, then give me the remaining work in order, with each step verified by the regression and committed separately.
````

### Reply 6.3 (abridged)

````markdown
Audit result: five of six requirements were covered; "Carry along" was only partial because the exception cause was inferred in EX from flags instead of travelling with the instruction as a tag. The "two exceptions in flight" pitfall had no explicit test, and the supported exception types had not been confirmed.

Plan, in order: (1) carry the cause with the instruction, (2) confirm exception types, (3) misaligned fetch, (4) waveforms, (5) ai_log, (6) report and PR.

Step 1: the cause for illegal/ecall is decided in ID and stored in `idex_exc_cause_q`, which is cleared on reset and on flush:

```systemverilog
always_comb begin
  if      (id_ctrl.illegal)  id_exc_cause = 4'd2;
  else if (id_ctrl.is_ecall) id_exc_cause = 4'd11;
  else                       id_exc_cause = 4'd0;
end
// EX completes the tag: misaligned store = 6, misaligned load = 4
```

Result: the regression stayed all PASS and the TRAP lines were unchanged. One build stopped on a Verilator `EOFNEWLINE` warning because the pasted file lacked a final newline. The AI had first reported the 26 PASS as valid even though the build had failed (the old binary ran), then corrected this.
````

### Prompt 6.4

````text
My "two exceptions in flight" test passes even after I deliberately removed the ID/EX flush (the regression still reports PASS, although extra traps appear in the log). Explain why the test does not detect the broken flush, and propose a fix that makes the bug detectable.
````

### Reply 6.4 (abridged)

````markdown
The deliberate break worked on the RTL (extra traps at 0x0c and 0x1c appeared) but the test still printed PASS, so `two_in_flight` as written did not protect the flush.

Several repair attempts followed. Two of the AI's suggested resume offsets (+12, then a duplicated `jal`) were wrong and were corrected by running the test. Per-round trap counters (`x24`, `x25`) were added, but the broken RTL still passed: the extra trap redirects again to the handler, so the retirement trace is identical and the extra trap is invisible to the golden comparison.

Fix: an assertion in `core_top.sv` that a trap is never followed by another trap in the next cycle:

```systemverilog
always_ff @(posedge clk) begin
  if (trap_taken_q)
    assert (!trap_ex)
      else $error("back-to-back trap: a younger instruction survived the flush");
end
```

Result: the assertion stayed silent on the correct RTL (27 of 27 tests PASS) and fired at `core_top.sv:211` on the broken RTL. For the report: the tests protect the flush as far as the trace shows, and the assertion protects against the double trap that the trace cannot show.
````

### Prompt 6.5

````text
The golden model treats a jump or branch target that is not word-aligned as a trap at the next fetch, but our RTL does not. Explain the mismatch precisely, then implement the missing behaviour: the jump itself must still retire, the PC must go to the trap vector, and mepc/mcause must be recorded. Add a test and show that it fails without the fix.
````

### Reply 6.5 (abridged)

````markdown
The golden model raises a trap when `pc % 4 != 0` at fetch, while the RTL ignored the low two PC bits and fetched from the rounded-down address. The jump must still retire (it writes its link register), but the PC goes to the trap vector.

```systemverilog
logic fetch_misaligned_ex;
assign fetch_misaligned_ex = jump_taken_ex && (jump_target_ex[1:0] != 2'b00);
assign redirect_pc_ex = (trap_ex || fetch_misaligned_ex) ? TRAP_VECTOR : jump_target_ex;
```

`trap_ex` does not include this case, so the jump is not turned into a bubble. `mepc_q` records the misaligned target and `mcause_q` is 0 (instruction address misaligned); the legal-cause assertion was extended to accept 0, and the alignment assertion applies only when the cause is not 0.

Test `phase2_exc_fetch_misaligned`: `jalr x6, x5, 0` to 0x22, with seven poison instructions that must not run. Result: `TRAP: mepc=0x00000022 mcause=0`, PASS with 5 retirements, regression 27 of 27. Break check: restoring the old redirect made the test FAIL.
````

### Prompt 6.6

````text
Guide me step by step through capturing waveforms for the report: which signals to add in WaveTrace (free version, 8 signals), what I should see around the trap, and how to name and commit the screenshots. Cover the ecall, cache-miss, store-misaligned and fetch-misaligned cases.
````

### Reply 6.6 (abridged)

````markdown
Generated `dump.vcd` per test and opened it in WaveTrace. Signals for ecall: `clk`, `if_pc`, `idex_pc_q`, `trap_ex`, `redirect_pc_ex`, `mepc_q`, `mcause_q`, `memwb_valid_q`.

What the student's ecall screenshot showed, read by the AI: `trap_ex` high with `idex_pc_q = 0x08`, `redirect_pc_ex = 0x100`, then `if_pc` fetching 0x100, 0x104, 0x108; `idex_pc_q` becomes 0 (bubble) after the trap; `mepc_q = 0x08` and `mcause_q = 0x0B` one cycle later.

Three more waveforms were captured the same way: `cache_miss` (the trap waits in EX while `mem_stall` is high and is taken only afterwards), `store_misaligned` (`ex_misaligned` and `trap_ex` high, `exmem_valid_q` drops, `mepc_q = 0x14`, `mcause_q = 6`) and `fetch_misaligned`. The AI also caught that a first screenshot showed the old `cache_miss` dump instead of `store_misaligned`, because WaveTrace had not reloaded the file. The AI said it had not viewed the final `fetch_misaligned` image before the commit.
````

### Summary of what was built

- `rtl/core_top.sv`: `trap_ex` and `redirect_ex`/`redirect_pc_ex` merged with the jump redirect; `TRAP_VECTOR` parameter (0x100); the faulting instruction becomes a bubble in EX/MEM; `mepc_q`/`mcause_q` saved once when the trap is taken (`!mem_stall`); cause tag carried from ID (`idex_exc_cause_q`); misaligned jump target traps at fetch (`mcause = 0`).
- `rtl/ex_stage.sv`: `misaligned` output for loads/stores (half needs addr[0]=0, word needs addr[1:0]=0).
- `sw/asm.py`: `.org` directive. `sw/run_test.py`: default `--trap-vector 0x100`.
- Tests: ecall, illegal, store_misaligned, misaligned_mix, wrongpath, cache_miss, two_in_flight, load_use, fetch_misaligned. Full regression: 27 of 27 PASS.
- Assertions in `core_top.sv`: legal `mcause_q` values, `mepc_q` alignment, no back-to-back trap. A `TRAP:` log line is printed per trap.
- Waveforms in `WFs/Phase_2/`: ecall, cache_miss, store_misaligned, fetch_misaligned.

### How it was verified

- Full regression after every change (no Verilator warnings).
- Mutation checks: removing the ID/EX flush and the fetch redirect each made a test or assertion fail. Removing the EX/MEM kill made store_misaligned and misaligned_mix fail.
- `mepc_q`/`mcause_q` are not compared by the golden model, so they are checked by assertions and by the `TRAP:` lines (for example mepc=0x08 mcause=11 for ecall).

### Corrections and honest notes

- The `load_use` test looped at first. The cause was never proven; the fix (saving the return address in `x29` before the fault inside the handler) was verified by running it.
- `two_in_flight` alone does not detect a surviving younger instruction, because the extra trap is invisible in the retirement trace. The `back-to-back trap` assertion is what catches it.
- Resume offsets (+4, +8, +12) were wrong in several AI answers and were corrected by running the tests.
- The course `golden_model.py` raises `OverflowError` in `store()` for `sb`/`sh` when the register value does not fit the access size. The tests use small values instead. Reported as a finding.
- The supported exception types follow the course `golden_model.py`: illegal instruction, ecall, misaligned load/store, and misaligned jump target at fetch. There are no CSRs, `mepc`/`mcause` are internal registers only, and the trap vector is fixed at 0x100.

### Addendum to Entry 6: follow-ups after merging Part C

**Tool:** Claude (Anthropic), chat interface. Prompts were in Egyptian Arabic and are summarized in English.

| Prompt (summary) | What the AI produced | How we verified / corrected |
| :--- | :--- | :--- |
| Review the pushed `feat/exceptions` branch | Found that the added assertions only check that `mcause_q` is a legal value, not the correct one. Showed four wrong-cause / wrong-`mepc` mutations that no test caught. | Proposed that `sw/run_test.py` derive the expected `(mepc, mcause)` from the golden model's `Trap` objects and compare them with the RTL `TRAP:` lines (commit bf75289). After the change all four mutations are caught. |
| Compare my branch with Part C (`feat/bht-btb-cpi`) | Trial merge showed conflicts in `core_top.sv`, `ex_stage.sv`, `ai_log.md`. Pointed out that with the predictor `jump_taken_ex` only means "jump or mispredicted branch", so `fetch_misaligned_ex` would miss a correctly predicted taken branch to a misaligned target. | Wrote a test that runs the same branch 3 times (BTB miss, then 2 BTB hits). On a naive merge it produced 1 trap instead of 3. The team's merge (commit 6402e36) checks the branch's actual outcome, and `phase2_exc_branch_misaligned.s` covers it. |
| Is the exceptions part still correct on `main`? | Re-ran the regression on `main` (40/40 PASS) and 9 mutations of the trap logic; all caught. | Results listed in `docs/report_template.md`. |

**Not from the AI:** the `slli/srli/srai` funct7 check in `id_stage.sv` and the changes to `golden_model.py` (store masking and shift validation) were made by a teammate (commit a29bb7c). Against the original course golden model two tests fail: `phase1_store_subword_mask` and `phase2_exc_illegal_shift`.

---

## Entry 7 (Abridged Summary): Bonus Track — Pipeline Assertions & Functional Coverage

> **Note:** This entry is an **abridged summary** of the automated engineering session that implemented the optional Bonus track on branch `feat/bonus-assertions-coverage`. Verbatim user prompts and model replies are not reproduced here.

- **Tool:** Antigravity coding agent (CLI + Verilator 5.020)
- **What was built:**
  - `rtl/pipeline_checker.sv` (`` `ifndef SYNTHESIS ``, gated by `ENABLE_ASSERTIONS` via `Makefile` `ASSERTIONS=1|0`): consolidated the 4 prior assertions and `TRAP:` `$display` from `rtl/core_top.sv` and added invariants covering PC alignment, `x0`/WB regfile writes, trap/exception sequencing, `redirect_ex` flush, `mem_stall` hold/drain, branch-predictor gating, and `dmem_we` / `S_WRITEBACK` / TLB invariants (23 `assert` statements total).
  - `rtl/func_coverage.sv` (`` `ifndef SYNTHESIS ``): 44 functional coverage bins using immediate `cover()` statements (Verilator 5.020 rejects `covergroup`) plus a 44-bit sticky `bins_seen_q` vector printed by `tb/tb_core.sv`.
  - `tb/tb_core.sv`: added `final` coverage writer guarded by C++ `#if VM_COVERAGE` so both `--coverage` and non-coverage builds compile cleanly.
  - `Makefile` & `sw/cov_report.py`: added `coverage` and `coverage-report` targets (5 configs: `bp1_e64`, `bp0_e64`, `bp1_e4`, `ca2`, `tlb4`), fixed `merged.dat` type parsing (`\x01page\x02v_<type>/`), and isolated non-default `BUILD_DIR` by `_a$(ASSERTIONS)`.
  - Tests: added `tb/programs/phase1_cov_rv32i_ops.s` and `tb/programs/phase2_exc_illegal_funct3.s` (`38` → `40` `.s` tests).
- **Bugs caught and fixed during verification:**
  - `dmem_we` assertion initially rejected dirty `S_WRITEBACK` evictions triggered by a load miss (`phase3_conflict.s`, `phase2_exc_cache_miss.s`); fixed by checking `cache_state == 2'b01`.
  - `inst.ebreak` sticky bin missed at simulation end because `$finish` fired on the `MEM/WB` edge before non-blocking `bins_seen_q` updated; fixed by sampling `b_ebreak` at `EX/MEM`.
  - Runtime `if (VM_COVERAGE)` in `tb_core.sv`'s `final` block failed non-coverage builds (`incomplete type 'class VerilatedCovContext'`); fixed by switching to C++ `#if VM_COVERAGE`.
- **Verification:**
  - 3 distinct assertions proved via `/tmp` scratch mutations (EX flush, EX/MEM trap kill, `bp_update_en` `!mem_stall` gating).
  - Coverage closure: `43/44` → `44/44 (100.0%)` functional bins, `v_line` `87.2%` → `90.9%`, `v_branch` `91.4%` → `92.9%`, `v_toggle` `63.4%`, `200/200 PASS`.
  - Full regression: `40/40 PASS` across `BP_DYNAMIC=0/1 × BP_ENTRIES=64/4` (`TLB=1`), `BP_DYNAMIC=0/1` (`TLB=0`), `CACHE_ASSOC=2`, `ASSERTIONS=0`; `tb_cache` and `tb_tlb` PASS; `-DSYNTHESIS -Wall` lint 0 warnings.