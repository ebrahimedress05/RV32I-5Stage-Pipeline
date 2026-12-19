#!/usr/bin/env python3
"""
run_test.py — Cross-platform test runner (WSL/Linux, Windows MSYS2, macOS).

Assembles .s programs automatically if needed, runs the compiled Verilator
simulation binary, runs sw/golden_model.py, and diffs the retirement traces.

Usage:
    python3 sw/run_test.py tb/programs/sample_hazards.s [--max-cycles 1000]
"""

import argparse
import difflib
import os
import re
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import golden_model as gm  # reused only to derive the expected trap state


# RISC-V mcause codes, derived from the golden model's trap message.
def cause_code(msg):
    msg = msg.lower()
    if "instruction address misaligned" in msg: return 0
    if "load address misaligned" in msg:        return 4
    if "store address misaligned" in msg:       return 6
    if msg.startswith("ecall"):                  return 11
    return 2                                     # every illegal-* trap


def run_golden(hex_path, trap_vector, max_instrs, out_path="golden_log.txt"):
    """Run the golden model once, write golden_log.txt, and return (lines, traps).
    The golden model has no CSRs, so the collected (mepc, mcause) list serves as
    the independent expected value for the RTL's mepc_q / mcause_q."""
    tv = int(trap_vector, 0) if trap_vector is not None else None
    core = gm.RV32ICore(gm.load_hex(hex_path), trap_vector=tv)
    traps = []
    for _ in range(max_instrs):
        try:
            core.step()
        except gm.Halt as h:
            print(f"golden_model: halted ({h})")
            break
        except gm.Trap as t:
            traps.append((t.pc, cause_code(t.cause)))
            if core.trap_vector is not None:
                core.pc = core.trap_vector
            else:
                print(f"golden_model: trap ({t})", file=sys.stderr)
                break
    golden_lines = [line + "\n" for line in core.log_lines]
    with open(out_path, "w", encoding="utf-8") as f:
        f.writelines(golden_lines)
    print(f"golden_model: {len(golden_lines)} retirements written to {out_path}")
    return golden_lines, traps


def main():
    parser = argparse.ArgumentParser(description="Run RV32I RTL vs Golden Model")
    parser.add_argument("program", help="Path to .s or .hex test program")
    parser.add_argument("--sim", default="obj_dir/Vtb_core", help="Path to Verilator binary")
    parser.add_argument("--max-cycles", type=int, default=1000)
    parser.add_argument("--trap-vector", default="0x100",
                        help="Trap handler PC; must match TRAP_VECTOR in rtl/core_top.sv (default 0x100)")
    args = parser.parse_args()

    prog_path = args.program
    if prog_path.endswith(".s"):
        hex_path = prog_path[:-2] + ".hex"
        print(f"== Assembling {prog_path} -> {hex_path} ==")
        subprocess.run([sys.executable, "sw/asm.py", prog_path, "-o", hex_path], check=True)
    else:
        hex_path = prog_path

    sim_bin = args.sim
    if os.name == "nt" and not sim_bin.endswith(".exe") and os.path.exists(sim_bin + ".exe"):
        sim_bin += ".exe"

    if not os.path.exists(sim_bin):
        print(f"ERROR: Simulation binary '{sim_bin}' not found. Run 'make build' first.", file=sys.stderr)
        sys.exit(1)

    print(f"== Running RTL simulation on {hex_path} ==")
    sim = subprocess.run(
        [sim_bin, f"+PROGRAM={hex_path}", f"+MAX_CYCLES={args.max_cycles}"],
        stdout=subprocess.PIPE, text=True,
    )
    sys.stdout.write(sim.stdout)   # keep the simulator output visible
    sim.check_returncode()

    print(f"== Running golden model on {hex_path} ==")
    golden_lines, gold_traps = run_golden(hex_path, args.trap_vector, args.max_cycles)
    with open("retire_log.txt", "r", encoding="utf-8") as f:
        rtl_lines = f.readlines()

    diff = list(difflib.unified_diff(
        golden_lines, rtl_lines,
        fromfile="golden_log.txt", tofile="retire_log.txt"
    ))

    # Trap state (mepc/mcause) is not part of the retirement trace, so compare it
    # separately against the traps the golden model takes.
    rtl_traps = [(int(a, 16), int(b)) for a, b in
                 re.findall(r"^(?:tb_core: )?TRAP:? mepc=0x([0-9a-fA-F]+) mcause=(\d+)",
                            sim.stdout, re.M)]
    traps_ok = (rtl_traps == gold_traps)

    if not diff and traps_ok:
        extra = f", {len(rtl_traps)} trap(s) checked" if gold_traps else ""
        print(f"PASS: {hex_path} matches golden_model.py ({len(rtl_lines)} retirements{extra}).")
        sys.exit(0)

    if diff:
        print(f"FAIL: {hex_path} — RTL retirement trace does not match golden_model.py!")
        sys.stdout.writelines(diff)
    if not traps_ok:
        fmt = lambda L: ", ".join(f"(mepc=0x{a:08x}, mcause={b})" for a, b in L) or "none"
        print(f"FAIL: {hex_path} — trap state (mepc/mcause) does not match the golden model!")
        print(f"  expected (golden): {fmt(gold_traps)}")
        print(f"  actual   (RTL)   : {fmt(rtl_traps)}")
    sys.exit(1)


if __name__ == "__main__":
    main()