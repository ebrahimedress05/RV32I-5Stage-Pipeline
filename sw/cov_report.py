#!/usr/bin/env python3
"""
cov_report.py — Run coverage regression and summarize 44 functional bins.

Used by Makefile targets:
    make coverage
    make coverage-report
"""

import argparse
import glob
import os
import re
import shutil
import subprocess
import sys

# MSB (bit 43) down to LSB (bit 0) matching rtl/func_coverage.sv bin_vec
BIN_NAMES = [
    # Instruction classes (11)
    "inst.r_type", "inst.i_alu", "inst.load", "inst.store", "inst.branch",
    "inst.jal", "inst.jalr", "inst.lui", "inst.auipc", "inst.ecall", "inst.ebreak",
    # Hazards (5)
    "haz.fwd_exmem", "haz.fwd_memwb", "haz.load_use_stall", "haz.back_to_back_dep", "haz.write_x0",
    # Branch predictor (11)
    "bp.taken_hit", "bp.taken_miss", "bp.not_taken_hit", "bp.not_taken_miss",
    "bp.btb_hit", "bp.btb_miss", "bp.btb_alias",
    "bp.bht_00", "bp.bht_01", "bp.bht_10", "bp.bht_11",
    # Exceptions (7)
    "exc.cause_0_fetch_misaligned", "exc.cause_2_illegal", "exc.cause_4_load_misaligned",
    "exc.cause_6_store_misaligned", "exc.cause_11_ecall",
    "exc.during_mem_stall", "exc.misaligned_branch_repeat",
    # Cache (6)
    "cache.load_hit", "cache.load_miss", "cache.store_hit", "cache.store_miss",
    "cache.eviction", "cache.lru_evict_2way",
    # TLB (4)
    "tlb.hit", "tlb.miss_refill", "tlb.evict", "tlb.miss_with_exc",
]

assert len(BIN_NAMES) == 44, len(BIN_NAMES)

CONFIG_SUFFIXES = [
    ("bp1_e64", "bp1_e64"),
    ("bp0_e64", "bp0_e64"),
    ("bp1_e4",  "bp1_e4"),
    ("ca2",     "ca2"),
    ("tlb4",    "tlb4"),
    ("tlb0",    "tlb0"),
]


def run_all(cov_dir="obj_dir_cov", out_dir="coverage"):
    dat_dir = os.path.join(out_dir, "dats")
    out_bins = os.path.join(out_dir, "bins.txt")
    os.makedirs(dat_dir, exist_ok=True)
    os.makedirs("logs", exist_ok=True)
    programs = sorted(glob.glob("tb/programs/*.s"))
    merged = 0
    total_runs = 0
    failed = 0

    for cfg_name, suffix in CONFIG_SUFFIXES:
        sim_bin = f"{cov_dir}_{suffix}/Vtb_core"
        if not os.path.exists(sim_bin):
            print(f"ERROR: missing coverage binary {sim_bin}", file=sys.stderr)
            sys.exit(1)
        for prog in programs:
            base = os.path.splitext(os.path.basename(prog))[0]
            res = subprocess.run(
                [sys.executable, "sw/run_test.py", prog, "--sim", sim_bin,
                 "--max-cycles", "2000", "--trap-vector", "0x100"],
                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
            )
            total_runs += 1
            if res.returncode != 0:
                failed += 1
                print(f"FAIL [{cfg_name}] {prog}")
                print(res.stdout[-500:])
            m = re.search(r"\[BONUS FUNC COV\] bins=([0-9a-fA-F]+) hit=(\d+)/44", res.stdout)
            if m:
                merged |= int(m.group(1), 16)
            cov_src = "logs/coverage.dat"
            if os.path.exists(cov_src):
                shutil.move(cov_src, os.path.join(dat_dir, f"{cfg_name}_{base}.dat"))

    with open(out_bins, "w", encoding="utf-8") as f:
        f.write(f"merged=0x{merged:011x}\n")
        f.write(f"runs={total_runs}\n")
        f.write(f"failed={failed}\n")

    print(f"Coverage runs complete: {total_runs - failed}/{total_runs} PASS, merged bins={bin(merged).count('1')}/44")
    if failed:
        sys.exit(1)


def summarize(bins_file="coverage/bins.txt", out_dir="coverage"):
    merged = 0
    with open(bins_file, "r", encoding="utf-8") as f:
        for line in f:
            if line.startswith("merged="):
                merged = int(line.split("=", 1)[1].strip(), 16)
    n = len(BIN_NAMES)
    hit = 0
    misses = []
    print("\n=== FUNCTIONAL COVERAGE SUMMARY (44 BINS) ===")
    for idx, name in enumerate(BIN_NAMES):
        bit = (n - 1) - idx
        is_hit = bool((merged >> bit) & 1)
        if is_hit:
            hit += 1
        else:
            misses.append(name)
        print(f"  [{'HIT ' if is_hit else 'MISS'}] {name}")
    pct = 100.0 * hit / n
    print(f"\nFUNCTIONAL COVERAGE: {hit}/{n} ({pct:.1f}%)")
    if misses:
        print("UNCOVERED BINS:", ", ".join(misses))

    # Parse merged.dat for exact Verilator coverage breakdown (line, toggle, branch, user)
    dat_path = os.path.join(out_dir, "merged.dat")
    if os.path.exists(dat_path):
        import collections
        by_type = collections.defaultdict(lambda: [0, 0])
        by_file = collections.defaultdict(lambda: [0, 0])
        with open(dat_path, "r", encoding="utf-8") as f:
            for line in f:
                if not line.startswith("C "):
                    continue
                meta, cnt_s = line.rsplit(" ", 1)
                cnt = int(cnt_s)
                mt = re.search(r"\x01page\x02([^/\x01]+)", meta)
                mf = re.search(r"\x01f\x02([^\x01]+)", meta)
                t = mt.group(1) if mt else "unknown"
                fn = mf.group(1) if mf else "unknown"
                by_type[t][1] += 1
                by_file[fn][1] += 1
                if cnt > 0:
                    by_type[t][0] += 1
                    by_file[fn][0] += 1
        print("\n=== VERILATOR COVERAGE BY TYPE (merged.dat) ===")
        tot_h = sum(v[0] for v in by_type.values())
        tot_a = sum(v[1] for v in by_type.values())
        for k, (h, tot) in sorted(by_type.items()):
            print(f"  {k:12s}: {h:4d}/{tot:4d} ({100.0 * h / tot:5.1f}%)")
        if tot_a:
            print(f"  {'TOTAL':12s}: {tot_h:4d}/{tot_a:4d} ({100.0 * tot_h / tot_a:5.1f}%)")
        print("\n=== VERILATOR COVERAGE BY RTL FILE (merged.dat) ===")
        for k, (h, tot) in sorted(by_file.items()):
            if k.startswith("rtl/"):
                print(f"  {k:28s}: {h:4d}/{tot:4d} ({100.0 * h / tot:5.1f}%)")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--run-all", action="store_true")
    parser.add_argument("--summarize", default=None)
    parser.add_argument("--cov-dir", default="obj_dir_cov")
    parser.add_argument("--out-dir", default="coverage")
    args = parser.parse_args()
    if args.run_all:
        run_all(cov_dir=args.cov_dir, out_dir=args.out_dir)
    if args.summarize:
        summarize(args.summarize, out_dir=args.out_dir)


if __name__ == "__main__":
    main()
