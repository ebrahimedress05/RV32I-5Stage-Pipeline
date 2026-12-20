#!/usr/bin/env python3
"""
build_report.py — Render docs/report_template.md into a styled PDF report.

Uses pure Python stdlib markdown -> HTML + Windows Microsoft Edge headless
(--print-to-pdf) so no pandoc / LaTeX installation is required.

Usage:
    python3 sw/build_report.py --group TBD
    python3 sw/build_report.py --group Alpha --demo-url "https://..."
"""

import argparse
import html
import os
import re
import subprocess
import sys

# Curated report figures embedded under each section heading
EMBED_FIGURES = {
    "### 0.2 Verification Results & Waveforms": [
        ("WFs/Phase_0/phase0_basic_zoom.png", "Figure 0.1: Phase 0 baseline pipeline fill (0–95 ns, IF → ID → EX → MEM → WB for PC=0x0)."),
        ("WFs/Phase_0/phase0_basic_full.png", "Figure 0.2: Phase 0 baseline full simulation (0–375 ns, 36 cycles, PASS)."),
    ],
    "### 1.2 Verification Testbenches & Test Cases": [
        ("WFs/Phase_1/Phase_1_fwd_exmem.png", "Figure 1.1: EX/MEM forwarding waveform."),
        ("WFs/Phase_1/Phase_1_load_use.png", "Figure 1.2: 1-cycle load-use stall and forwarding waveform."),
    ],
    "### 2.2 Verification Testbenches, Test Cases & CPI Comparison": [
        ("WFs/Phase_2/branch_flush.png", "Figure 2.1: Taken branch redirect & 2-cycle flush (static not-taken)."),
        ("WFs/Phase_2/bp_dynamic_hits.png", "Figure 2.2: Dynamic 2-bit BHT + BTB 0-cycle predicted-taken hits."),
        ("WFs/Phase_2/bp_dynamic_exit_recovery.png", "Figure 2.3: Loop-exit misprediction recovery."),
        ("WFs/Phase_2/Phase_2_exc_ecall.png", "Figure 2.4: Precise ECALL trap (mepc=0x08, mcause=11)."),
        ("WFs/Phase_2/Phase_2_exc_cache_miss.png", "Figure 2.5: Trap deferred until cache-miss stall completes."),
        ("WFs/Phase_2/Phase_2_exc_branch_misaligned.png", "Figure 2.6: Repeated misaligned branch target trap (cause=0)."),
    ],
    "### 3.2 Verification Testbenches, Test Cases, Hit Rates & CPI Impact": [
        ("Results/phase3_locality_benchmark_table.png", "Figure 3.1: Cache locality benchmark summary table."),
        ("WFs/Phase_3/phase3_wf1_clean_miss_refill.png", "Figure 3.2: Cache clean miss and refill."),
        ("WFs/Phase_3/phase3_wf3_conflict_thrashing_overview.png", "Figure 3.3: Direct-mapped conflict thrashing overview."),
        ("WFs/Phase_3/tlb_b2b_hits_zoom.png", "Figure 3.4: Data TLB store miss → PTW → refill → back-to-back hits (zoomed)."),
        ("WFs/Phase_3/tlb_evict_full.png", "Figure 3.5: 4-entry / 256 B TLB LRU eviction across 5 pages (0% hit rate)."),
        ("WFs/Phase_3/tlb_lru_pattern_full.png", "Figure 3.6: True LRU vs FIFO eviction pattern (touch page 1 → evict page 2)."),
        ("WFs/Phase_3/tlb_ptw_lat8_zoom.png", "Figure 3.7: PTW latency variant (PTW_LAT=8, 9 total stall cycles)."),
        ("WFs/Phase_3/tlb_disabled_full.png", "Figure 3.8: TLB disabled bypass mode (TLB_ENABLE=0)."),
        ("WFs/Phase_3/tlb_mispred_stall_zoom.png", "Figure 3.9: Branch mispredict redirect held during TLB PTW stall."),
        ("WFs/Phase_3/Phase_3_exc_tlb_stall.png", "Figure 3.10: Exception coinciding with TLB miss stall."),
    ],
}

EDGE_CANDIDATES = [
    "/mnt/c/Program Files (x86)/Microsoft/Edge/Application/msedge.exe",
    "/mnt/c/Program Files/Microsoft/Edge/Application/msedge.exe",
    "/mnt/c/Program Files/Google/Chrome/Application/chrome.exe",
    r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe",
    r"C:\Program Files\Microsoft\Edge\Application\msedge.exe",
    r"C:\Program Files\Google\Chrome\Application\chrome.exe",
]


def inline_md(text: str) -> str:
    s = html.escape(text)
    # Code spans first (protect contents from bold/italic)
    code_tokens = []
    def save_code(m):
        code_tokens.append(f"<code>{m.group(1)}</code>")
        return f"\x00CODE{len(code_tokens)-1}\x00"
    s = re.sub(r"`([^`]+)`", save_code, s)
    # Highlight visible [FILL: ...] placeholders
    s = re.sub(
        r"(\[FILL:[^\]]+\])",
        r'<span class="fill-pill">\1</span>',
        s,
    )
    # Bold & italic
    s = re.sub(r"\*\*([^*]+)\*\*", r"<strong>\1</strong>", s)
    s = re.sub(r"\*([^*]+)\*", r"<em>\1</em>", s)
    # Bare URLs
    s = re.sub(r"(https?://[^\s<]+)", r'<a href="\1">\1</a>', s)
    # Restore code spans, styling [FILL: ...] inside code spans too
    for idx, tok in enumerate(code_tokens):
        if "[FILL:" in tok:
            tok = re.sub(r"(\[FILL:[^\]]+\])", r'<span class="fill-pill">\1</span>', tok)
            tok = tok.replace("<code>", "").replace("</code>", "")
        s = s.replace(f"\x00CODE{idx}\x00", tok)
    return s


def render_figures_html(heading: str, repo_root: str) -> str:
    figs = EMBED_FIGURES.get(heading)
    if not figs:
        return ""
    out = ['<div class="figures-block">']
    for rel_path, caption in figs:
        abs_path = os.path.abspath(os.path.join(repo_root, rel_path))
        if not os.path.exists(abs_path):
            print(f"WARNING: missing figure {rel_path}", file=sys.stderr)
            continue
        uri = to_file_uri(abs_path)
        out.append(
            f'<figure><img src="{uri}" alt="{html.escape(caption)}" />'
            f'<figcaption>{html.escape(caption)}</figcaption></figure>'
        )
    out.append("</div>")
    return "\n".join(out)


def to_file_uri(abs_path: str) -> str:
    # Convert WSL /mnt/c/... -> file:///C:/... so Windows Edge can load local PNGs
    if abs_path.startswith("/mnt/") and len(abs_path) > 7 and abs_path[6] == "/":
        drive = abs_path[5].upper()
        rest = abs_path[7:]
        return f"file:///{drive}:/{rest}"
    return "file:///" + abs_path.replace("\\", "/").lstrip("/")


def to_windows_path(path: str) -> str:
    abs_path = os.path.abspath(path)
    if abs_path.startswith("/mnt/") and len(abs_path) > 7 and abs_path[6] == "/":
        drive = abs_path[5].upper()
        rest = abs_path[7:].replace("/", "\\")
        return f"{drive}:\\{rest}"
    return abs_path


def md_to_html(md_text: str, repo_root: str) -> str:
    # Strip HTML comments so internal notes never appear in PDF
    md_text = re.sub(r"<!--.*?-->", "", md_text, flags=re.S)
    lines = md_text.splitlines()
    out = []
    i = 0
    in_cover = True
    pending_heading = None

    def flush_figs():
        nonlocal pending_heading
        if pending_heading:
            fh = render_figures_html(pending_heading, repo_root)
            if fh:
                out.append(fh)
            pending_heading = None

    out.append('<section class="cover-page">')
    while i < len(lines):
        line = lines[i]
        stripped = line.strip()

        # Code block
        if stripped.startswith("```"):
            buf = []
            i += 1
            while i < len(lines) and not lines[i].strip().startswith("```"):
                buf.append(html.escape(lines[i]))
                i += 1
            i += 1
            out.append(f'<pre><code>{chr(10).join(buf)}</code></pre>')
            continue

        # Blank line
        if not stripped:
            i += 1
            continue

        # Horizontal rule
        if stripped == "---":
            if in_cover and any("Cover Page" in x for x in out):
                out.append("</section>")
                in_cover = False
                out.append('<section class="body-content">')
            else:
                flush_figs()
                out.append("<hr />")
            i += 1
            continue

        # Headings
        hm = re.match(r"^(#{1,4})\s+(.*)$", stripped)
        if hm:
            flush_figs()
            lvl = len(hm.group(1))
            htxt = hm.group(2)
            cls = ""
            if lvl == 2 and not in_cover:
                cls = ' class="phase-title"'
            out.append(f"<h{lvl}{cls}>{inline_md(htxt)}</h{lvl}>")
            if stripped in EMBED_FIGURES:
                pending_heading = stripped
            i += 1
            continue

        # Table
        if stripped.startswith("|") and i + 1 < len(lines) and lines[i + 1].strip().startswith("|"):
            tlines = []
            while i < len(lines) and lines[i].strip().startswith("|"):
                tlines.append(lines[i].strip())
                i += 1
            rows = [[c.strip() for c in r.strip("|").split("|")] for r in tlines]
            header = rows[0]
            aligns = []
            for cell in rows[1]:
                if cell.startswith(":") and cell.endswith(":"):
                    aligns.append("center")
                elif cell.endswith(":"):
                    aligns.append("right")
                else:
                    aligns.append("left")
            out.append("<table><thead><tr>")
            for idx, c in enumerate(header):
                al = aligns[idx] if idx < len(aligns) else "left"
                out.append(f'<th style="text-align:{al}">{inline_md(c)}</th>')
            out.append("</tr></thead><tbody>")
            for r in rows[2:]:
                out.append("<tr>")
                for idx, c in enumerate(r):
                    al = aligns[idx] if idx < len(aligns) else "left"
                    out.append(f'<td style="text-align:{al}">{inline_md(c)}</td>')
                out.append("</tr>")
            out.append("</tbody></table>")
            continue

        # Blockquote
        if stripped.startswith(">"):
            q = []
            while i < len(lines) and lines[i].strip().startswith(">"):
                q.append(lines[i].strip().lstrip(">").strip())
                i += 1
            out.append(f"<blockquote>{inline_md(' '.join(q))}</blockquote>")
            continue

        # List (ul / ol) supporting 1 level of nesting
        lm = re.match(r"^(\s*)([*-]|\d+\.)\s+(.*)$", line)
        if lm:
            is_ol = lm.group(2).endswith(".")
            tag = "ol" if is_ol else "ul"
            out.append(f"<{tag}>")
            base_indent = len(lm.group(1))
            while i < len(lines):
                cur = lines[i]
                cm = re.match(r"^(\s*)([*-]|\d+\.)\s+(.*)$", cur)
                if not cm:
                    break
                ind = len(cm.group(1))
                if ind > base_indent:
                    out.append("<ul>")
                    while i < len(lines):
                        nm = re.match(r"^(\s*)([*-]|\d+\.)\s+(.*)$", lines[i])
                        if not nm or len(nm.group(1)) <= base_indent:
                            break
                        out.append(f"<li>{inline_md(nm.group(3))}</li>")
                        i += 1
                    out.append("</ul>")
                elif ind == base_indent:
                    out.append(f"<li>{inline_md(cm.group(3))}</li>")
                    i += 1
                else:
                    break
            out.append(f"</{tag}>")
            continue

        # Paragraph
        para = [stripped]
        i += 1
        while i < len(lines):
            nxt = lines[i].strip()
            if not nxt or nxt.startswith(("#", "|", "```", ">", "---")) or re.match(r"^([*-]|\d+\.)\s+", nxt):
                break
            para.append(nxt)
            i += 1
        out.append(f"<p>{inline_md(' '.join(para))}</p>")

    flush_figs()
    out.append("</section>")
    return "\n".join(out)


CSS = """
@page { size: A4; margin: 14mm 14mm 14mm 14mm; }
body { font-family: "Segoe UI", Arial, sans-serif; font-size: 9.2pt; line-height: 1.42; color: #0f172a; margin: 0; }
.cover-page { page-break-after: always; padding-top: 28mm; }
.cover-page h1 { font-size: 24pt; color: #0f172a; border-bottom: 3px solid #1d4ed8; padding-bottom: 10px; margin-bottom: 18px; }
.cover-page h2 { font-size: 13pt; color: #1d4ed8; text-transform: uppercase; letter-spacing: 0.06em; margin-top: 0; }
.cover-page h3 { font-size: 11.5pt; color: #1e293b; margin-top: 22px; border-bottom: 1px solid #cbd5e1; padding-bottom: 4px; }
h2.phase-title { font-size: 14pt; color: #1e3a8a; border-bottom: 2px solid #1d4ed8; padding-bottom: 4px; margin-top: 18px; page-break-after: avoid; }
h3 { font-size: 10.8pt; color: #0f172a; margin-top: 13px; margin-bottom: 5px; page-break-after: avoid; }
p, li { margin: 3px 0; }
ul, ol { margin: 4px 0 6px 18px; padding: 0; }
hr { border: none; border-top: 1px solid #e2e8f0; margin: 14px 0; }
table { border-collapse: collapse; width: 100%; margin: 8px 0 12px 0; font-size: 7.7pt; page-break-inside: auto; }
thead { display: table-header-group; }
tr { page-break-inside: avoid; }
th, td { border: 1px solid #cbd5e1; padding: 4px 5px; vertical-align: top; }
th { background: #f1f5f9; color: #0f172a; font-weight: 600; }
tbody tr:nth-child(even) { background: #f8fafc; }
code { font-family: Consolas, "DejaVu Sans Mono", monospace; font-size: 8pt; background: #f1f5f9; padding: 1px 3px; border-radius: 3px; }
pre { background: #0f172a; color: #e2e8f0; padding: 8px 10px; border-radius: 4px; overflow-x: auto; font-size: 7.4pt; line-height: 1.35; page-break-inside: avoid; }
pre code { background: transparent; color: inherit; padding: 0; }
blockquote { border-left: 3px solid #2563eb; background: #eff6ff; padding: 6px 10px; margin: 8px 0; color: #1e3a8a; }
.fill-pill { background: #fef3c7; color: #92400e; border: 1px solid #f59e0b; padding: 1px 5px; border-radius: 3px; font-weight: 600; }
.figures-block { margin: 10px 0 12px 0; }
figure { margin: 8px 0 12px 0; text-align: center; page-break-inside: avoid; }
figure img { max-width: 100%; max-height: 102mm; border: 1px solid #cbd5e1; border-radius: 3px; }
figcaption { font-size: 7.8pt; color: #475569; margin-top: 3px; font-style: italic; }
"""


def find_browser():
    for cand in EDGE_CANDIDATES:
        if os.path.exists(cand):
            return cand
    return None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--input", default="docs/report_template.md")
    ap.add_argument("--group", default="TBD", help="Group name (TBD keeps [FILL: group name] placeholder)")
    ap.add_argument("--demo-url", default="", help="Demo video URL (empty keeps [FILL: demo video link])")
    ap.add_argument("--out", default=None, help="Output PDF path")
    args = ap.parse_args()

    repo_root = os.getcwd()
    group = args.group.strip() or "TBD"
    prefix = f"Group_{group}" if group == "TBD" else f"Group{re.sub(r'[^A-Za-z0-9_-]', '', group)}"
    out_pdf = args.out or os.path.join("docs", f"{prefix}_rv32i_report.pdf")
    out_html = os.path.splitext(out_pdf)[0] + ".html"

    with open(args.input, "r", encoding="utf-8") as f:
        md = f.read()

    if group != "TBD":
        md = md.replace("[FILL: group name]", group)
    if args.demo_url.strip():
        md = md.replace("[FILL: demo video link]", args.demo_url.strip())

    body = md_to_html(md, repo_root)
    doc = (
        f'<!DOCTYPE html><html lang="en"><head><meta charset="utf-8" />'
        f'<title>RV32I Pipelined Processor — Final Report ({html.escape(prefix)})</title>'
        f"<style>{CSS}</style></head><body>{body}</body></html>"
    )

    os.makedirs(os.path.dirname(out_html) or ".", exist_ok=True)
    with open(out_html, "w", encoding="utf-8") as f:
        f.write(doc)
    print(f"WROTE HTML: {out_html}")

    browser = find_browser()
    if not browser:
        print("ERROR: No headless browser (Edge/Chrome) found for PDF rendering.", file=sys.stderr)
        sys.exit(1)

    html_arg = to_file_uri(os.path.abspath(out_html))
    pdf_arg = to_windows_path(out_pdf) if browser.startswith("/mnt/") else os.path.abspath(out_pdf)
    cmd = [
        browser,
        "--headless",
        "--disable-gpu",
        "--no-pdf-header-footer",
        f"--print-to-pdf={pdf_arg}",
        html_arg,
    ]
    res = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    if res.returncode != 0 or not os.path.exists(out_pdf):
        print("PDF ERROR:", res.stderr[-1000:], file=sys.stderr)
        sys.exit(1)
    size_mb = os.path.getsize(out_pdf) / (1024 * 1024)
    print(f"WROTE PDF: {out_pdf} ({size_mb:.2f} MB)")


if __name__ == "__main__":
    main()
