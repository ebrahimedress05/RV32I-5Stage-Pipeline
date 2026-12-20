#!/usr/bin/env python3
"""
make_zip.py — Assemble submission ZIP (Group<Name>_rv32i.zip) cleanly.

Uses Python stdlib zipfile (no `zip` CLI required).
Assembles all tb/programs/*.s -> *.hex first so every .s and .hex is included,
then packages rtl/, tb/, sw/, Makefile, README.md, docs/*.md, WFs/, Results/
while excluding .git, obj_dir*, coverage/, logs/, *.vcd, temp logs, and PDFs/ZIPs.

Usage:
    python3 sw/make_zip.py --group TBD
    python3 sw/make_zip.py --group Alpha
"""

import argparse
import glob
import os
import re
import subprocess
import sys
import zipfile

INCLUDE_DIRS = ["rtl", "tb", "sw", "docs", "WFs", "Results"]
INCLUDE_FILES = ["Makefile", "README.md", ".gitignore"]
EXCLUDE_EXTS = (".vcd", ".zip", ".pdf", ".html", ".pyc", ".o", ".a")
EXCLUDE_NAMES = {"retire_log.txt", "golden_log.txt", "coverage.dat"}


def assemble_all_hex():
    programs = sorted(glob.glob(os.path.join("tb", "programs", "*.s")))
    for s in programs:
        out_hex = os.path.splitext(s)[0] + ".hex"
        res = subprocess.run([sys.executable, "sw/asm.py", s, "-o", out_hex],
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        if res.returncode != 0:
            print(f"ERROR assembling {s}:\n{res.stdout}", file=sys.stderr)
            sys.exit(1)
    print(f"Assembled {len(programs)} .s -> .hex files in tb/programs/")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--group", default="TBD", help="Group name (e.g. Alpha -> GroupAlpha_rv32i.zip)")
    ap.add_argument("--out", default=None, help="Optional explicit output zip path")
    args = ap.parse_args()

    group = args.group.strip() or "TBD"
    zip_name = args.out or (
        "Group_TBD_rv32i.zip" if group == "TBD"
        else f"Group{re.sub(r'[^A-Za-z0-9_-]', '', group)}_rv32i.zip"
    )

    assemble_all_hex()

    count = 0
    with zipfile.ZipFile(zip_name, "w", compression=zipfile.ZIP_DEFLATED) as zf:
        for f in INCLUDE_FILES:
            if os.path.isfile(f):
                zf.write(f, f)
                count += 1
        for d in INCLUDE_DIRS:
            if not os.path.isdir(d):
                continue
            for root, dirs, files in os.walk(d):
                dirs[:] = sorted(x for x in dirs if x != "__pycache__" and not x.startswith("obj_dir"))
                for fn in sorted(files):
                    if fn in EXCLUDE_NAMES or fn.endswith(EXCLUDE_EXTS):
                        continue
                    full = os.path.join(root, fn)
                    zf.write(full, full)
                    count += 1

    size_mb = os.path.getsize(zip_name) / (1024 * 1024)
    print(f"WROTE ZIP: {zip_name} ({count} files, {size_mb:.2f} MB)")


if __name__ == "__main__":
    main()
