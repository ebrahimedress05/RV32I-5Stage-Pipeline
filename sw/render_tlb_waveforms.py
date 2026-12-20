#!/usr/bin/env python3
"""
render_tlb_waveforms.py — Render report-quality TLB timing diagrams from a VCD.

Uses vcdvcd + matplotlib to produce 300 DPI white-background digital timing
diagrams matching the signal order in WFs/Phase_3/tlb_hit_miss.gtkw:
  1. tlb_full.png            — entire simulation
  2. tlb_miss_refill_hit.png — zoomed around miss -> PTW -> refill -> hit
                               (with configurable margin, default 20 ns)

Usage:
  python3 sw/render_tlb_waveforms.py dump.vcd --out-dir docs/waveforms --margin-ns 20
"""

import argparse
import os
import sys

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import Polygon
from vcdvcd import VCDVCD

# (display_label, vcd_hierarchical_path, format)
# format: "bit", "hex", or "dec"
SIGNALS = [
    ("clk",                  "TOP.tb_core.clk",                                   "bit"),
    ("req_valid",            "TOP.tb_core.dut.mem_stage_inst.req_valid",          "bit"),
    ("alu_result[31:0]",     "TOP.tb_core.dut.mem_stage_inst.alu_result",         "hex"),
    ("paddr[31:0]",          "TOP.tb_core.dut.mem_stage_inst.paddr",              "hex"),
    ("tlb_hit",              "TOP.tb_core.dut.mem_stage_inst.tlb_hit",            "bit"),
    ("mem_stall",            "TOP.tb_core.dut.mem_stall",                         "bit"),
    ("ptw_active_q",         "TOP.tb_core.dut.mem_stage_inst.ptw_active_q",       "bit"),
    ("ptw_cnt_q[31:0]",      "TOP.tb_core.dut.mem_stage_inst.ptw_cnt_q",          "dec"),
    ("tlb_refill_en",        "TOP.tb_core.dut.mem_stage_inst.tlb_refill_en",      "bit"),
    ("tlb_refill_vpn",       "TOP.tb_core.dut.mem_stage_inst.tlb_refill_vpn",     "hex"),
    ("tlb_hit_count",        "TOP.tb_core.dut.mem_stage_inst.tlb_hit_count",      "dec"),
    ("tlb_miss_count",       "TOP.tb_core.dut.mem_stage_inst.tlb_miss_count",     "dec"),
    ("tlb_stall_cycles",     "TOP.tb_core.dut.mem_stage_inst.tlb_stall_cycles",   "dec"),
]

TIMESCALE_TO_NS = {
    "1s": 1e9, "1ms": 1e6, "1us": 1e3, "1ns": 1.0, "1ps": 1e-3, "1fs": 1e-6,
}


def get_scale_ns(vcd: VCDVCD) -> float:
    ts = vcd.timescale
    key = f"{ts['magnitude']}{ts['unit']}"
    return TIMESCALE_TO_NS.get(key, 1e-3)


def parse_val(raw: str) -> int:
    s = raw.strip().lower()
    if not s or any(c in s for c in ("x", "z")):
        return -1
    return int(s, 2)


def fmt_val(raw: str, fmt: str, width: int) -> str:
    v = parse_val(raw)
    if v < 0:
        return "X"
    if fmt == "dec":
        return str(v)
    hex_digits = max(1, (width + 3) // 4)
    return f"0x{v:0{hex_digits}x}"


def build_segments(tv, t_start, t_end, scale):
    """Return list of (start_ns, end_ns, raw_value) clipped to [t_start, t_end]."""
    if not tv:
        return [(t_start, t_end, "0")]
    cur_val = "0"
    idx = 0
    pts = [(t * scale, val) for t, val in tv]
    while idx < len(pts) and pts[idx][0] <= t_start:
        cur_val = pts[idx][1]
        idx += 1
    segs = []
    cur_t = t_start
    while idx < len(pts) and pts[idx][0] < t_end:
        nt, nv = pts[idx]
        if nt > cur_t:
            segs.append((cur_t, nt, cur_val))
        cur_val = nv
        cur_t = nt
        idx += 1
    if t_end > cur_t:
        segs.append((cur_t, t_end, cur_val))
    return segs


def resolve_signal(vcd: VCDVCD, base_path: str):
    """Find exact key or bus key with [msb:lsb] suffix in vcdvcd."""
    if base_path in vcd.references_to_ids:
        return base_path, vcd[base_path]
    prefix = base_path + "["
    for k in vcd.references_to_ids:
        if k.startswith(prefix):
            return k, vcd[k]
    return None, None


def find_tlb_events(vcd: VCDVCD, scale: float):
    """Locate first req_valid rise -> miss -> PTW -> refill -> hit window."""
    def tv_ns(path):
        _, sig = resolve_signal(vcd, path)
        return [(t * scale, parse_val(v)) for t, v in sig.tv]

    req = tv_ns("TOP.tb_core.dut.mem_stage_inst.req_valid")
    hit = tv_ns("TOP.tb_core.dut.mem_stage_inst.tlb_hit")
    ptw = tv_ns("TOP.tb_core.dut.mem_stage_inst.ptw_active_q")
    ref = tv_ns("TOP.tb_core.dut.mem_stage_inst.tlb_refill_en")

    t_req_rise = next((t for t, v in req if v == 1), None)
    t_ptw_rise = next((t for t, v in ptw if v == 1 and (t_req_rise is None or t >= t_req_rise)), None)
    t_ref_rise = next((t for t, v in ref if v == 1 and (t_req_rise is None or t >= t_req_rise)), None)
    t_ref_fall = next((t for t, v in ref if v == 0 and t_ref_rise is not None and t > t_ref_rise), None)
    t_hit_rise = next((t for t, v in hit if v == 1 and t_ref_rise is not None and t >= t_ref_rise), None)

    return {
        "req_rise": t_req_rise,
        "ptw_rise": t_ptw_rise,
        "ref_rise": t_ref_rise,
        "ref_fall": t_ref_fall,
        "hit_rise": t_hit_rise,
    }


def draw_waveform(
    vcd: VCDVCD,
    sig_objs,
    scale: float,
    t_start: float,
    t_end: float,
    out_path: str,
    title: str,
    subtitle: str,
    annotations=None,
    is_zoom: bool = False,
):
    n = len(sig_objs)
    row_h = 0.85
    fig_h = max(6.8, n * 0.56 + 1.8)
    fig_w = 13.5

    fig, ax = plt.subplots(figsize=(fig_w, fig_h), dpi=300)
    fig.patch.set_facecolor("white")
    ax.set_facecolor("white")

    span = t_end - t_start
    bevel = min(span * 0.008, 1.2)

    # Shaded phase annotations behind signals
    top_y = (n - 0.1) * row_h
    if annotations:
        if is_zoom:
            for a_start, a_end, label, color, edge in annotations:
                xs = max(t_start, a_start)
                xe = min(t_end, a_end)
                if xe <= xs:
                    continue
                ax.axvspan(xs, xe, color=color, alpha=0.38, zorder=0, linewidth=0)
                ax.axvline(xs, color=edge, linestyle="--", linewidth=0.8, alpha=0.7, zorder=1)
                ax.axvline(xe, color=edge, linestyle="--", linewidth=0.8, alpha=0.7, zorder=1)
                ax.text(
                    (xs + xe) / 2.0,
                    top_y + 0.30,
                    label,
                    ha="center",
                    va="bottom",
                    fontsize=8.8,
                    fontweight="bold",
                    color=edge,
                    bbox=dict(boxstyle="round,pad=0.18", facecolor="white", edgecolor=edge, alpha=0.92, lw=0.75),
                    zorder=5,
                )
        else:
            # In full-simulation view, shade each region lightly and show one combined banner to prevent label overlap
            for a_start, a_end, _label, color, _edge in annotations:
                xs = max(t_start, a_start)
                xe = min(t_end, a_end)
                if xe > xs:
                    ax.axvspan(xs, xe, color=color, alpha=0.35, zorder=0, linewidth=0)
            xs = max(t_start, annotations[0][0])
            xe = min(t_end, annotations[-1][1])
            ax.axvline(xs, color="#B91C1C", linestyle="--", linewidth=0.75, alpha=0.65, zorder=1)
            ax.axvline(xe, color="#15803D", linestyle="--", linewidth=0.75, alpha=0.65, zorder=1)
            ax.text(
                (xs + xe) / 2.0,
                top_y + 0.30,
                f"Miss → PTW → Refill → Hit ({xs:.0f}–{xe:.0f} ns)",
                ha="center",
                va="bottom",
                fontsize=8.2,
                fontweight="bold",
                color="#1E293B",
                bbox=dict(boxstyle="round,pad=0.20", facecolor="white", edgecolor="#64748B", alpha=0.92, lw=0.75),
                zorder=5,
            )

    # Light background grid
    ax.grid(axis="x", color="#E2E8F0", linewidth=0.6, linestyle="-", zorder=0)

    yticks = []
    ylabels = []

    color_clk = "#334155"
    color_bit_hi = "#0F766E"
    color_bit_fill = "#CCFBF1"
    color_bus_edge = "#1E40AF"
    color_bus_fill = "#EFF6FF"
    color_cnt_edge = "#6D28D9"
    color_cnt_fill = "#F5F3FF"
    color_refill = "#C2410C"
    color_refill_fill = "#FFEDD5"
    color_stall = "#B91C1C"
    color_stall_fill = "#FEE2E2"

    for i, (label, path, fmt, sig_obj, width) in enumerate(sig_objs):
        y_base = (n - 1 - i) * row_h
        y_lo = y_base + 0.14
        y_hi = y_base + 0.68
        y_mid = 0.5 * (y_lo + y_hi)

        disp_label = label
        if "tlb_refill_vpn" in path:
            disp_label = f"tlb_refill_vpn[{width - 1}:0]"
        yticks.append(y_mid)
        ylabels.append(disp_label)

        # Subtle horizontal separator
        ax.axhline(y_base + 0.02, color="#F1F5F9", linewidth=0.6, zorder=0)

        segs = build_segments(sig_obj.tv, t_start, t_end, scale)

        if fmt == "bit":
            if label == "clk":
                line_c, fill_c = color_clk, "#E2E8F0"
            elif label == "mem_stall":
                line_c, fill_c = color_stall, color_stall_fill
            elif label == "tlb_refill_en":
                line_c, fill_c = color_refill, color_refill_fill
            else:
                line_c, fill_c = color_bit_hi, color_bit_fill

            xs, ys = [], []
            for s0, s1, raw in segs:
                val = parse_val(raw)
                yv = y_hi if val == 1 else y_lo
                if not xs:
                    xs.extend([s0, s1])
                    ys.extend([yv, yv])
                else:
                    xs.extend([s0, s0, s1])
                    ys.extend([ys[-1], yv, yv])
                if val == 1 and label != "clk":
                    ax.fill_between([s0, s1], y_lo, y_hi, color=fill_c, alpha=0.85, zorder=2, linewidth=0)
            ax.plot(xs, ys, color=line_c, linewidth=1.35 if is_zoom else 1.0, zorder=3, solid_capstyle="butt")
        else:
            edge_c = color_bus_edge if fmt == "hex" else color_cnt_edge
            fill_c = color_bus_fill if fmt == "hex" else color_cnt_fill
            for s0, s1, raw in segs:
                w = s1 - s0
                b = min(bevel, w * 0.25)
                if w <= span * 0.004:
                    ax.plot([s0, s0], [y_lo, y_hi], color=edge_c, linewidth=1.0, zorder=3)
                    continue
                poly = Polygon(
                    [
                        (s0, y_mid),
                        (s0 + b, y_hi),
                        (s1 - b, y_hi),
                        (s1, y_mid),
                        (s1 - b, y_lo),
                        (s0 + b, y_lo),
                    ],
                    closed=True,
                    facecolor=fill_c,
                    edgecolor=edge_c,
                    linewidth=1.05,
                    zorder=3,
                )
                ax.add_patch(poly)
                txt = fmt_val(raw, fmt, width)
                # Only label segment if it has enough horizontal room
                min_frac = 0.018 if len(txt) <= 2 else (0.045 if len(txt) <= 7 else 0.085)
                if (w / span) >= min_frac:
                    fs = 7.4 if (len(txt) >= 8 and not is_zoom) else (8.0 if len(txt) >= 8 else 8.3)
                    ax.text(
                        0.5 * (s0 + s1),
                        y_mid,
                        txt,
                        ha="center",
                        va="center",
                        fontsize=fs,
                        fontfamily="DejaVu Sans Mono",
                        color="#0F172A",
                        zorder=4,
                    )

    ax.set_yticks(yticks)
    ax.set_yticklabels(ylabels, fontsize=9.5, fontfamily="DejaVu Sans Mono", color="#0F172A")
    ax.set_xlim(t_start, t_end)
    ax.set_ylim(-0.15, top_y + 0.78)
    ax.set_xlabel("Simulation Time (ns)", fontsize=10.5, fontweight="bold", color="#0F172A", labelpad=8)

    # Clean tick spacing
    if is_zoom:
        step = 10 if span <= 150 else (20 if span <= 300 else 50)
    else:
        step = 50 if span <= 800 else (100 if span <= 1600 else 200)
    first_tick = int((t_start // step) * step)
    if first_tick < t_start:
        first_tick += step
    ticks = list(range(first_tick, int(t_end) + 1, step))
    if ticks:
        ax.set_xticks(ticks)
    ax.tick_params(axis="x", labelsize=9.0, colors="#1E293B")
    ax.tick_params(axis="y", length=0, pad=8)

    for spine in ("top", "right"):
        ax.spines[spine].set_visible(False)
    ax.spines["left"].set_color("#94A3B8")
    ax.spines["bottom"].set_color("#94A3B8")

    fig.suptitle(title, fontsize=13.0, fontweight="bold", color="#0F172A", x=0.5, y=0.975)
    ax.set_title(subtitle, fontsize=9.2, color="#475569", pad=12)

    plt.tight_layout(rect=[0, 0, 1, 0.945])
    os.makedirs(os.path.dirname(out_path) or ".", exist_ok=True)
    fig.savefig(out_path, dpi=300, facecolor="white")
    plt.close(fig)
    print(f"WROTE: {out_path}")


# Optional extra signal presets (all verified against RTL & Verilator VCD)
EXTRA_PRESETS = {
    "none": [],
    "rw": [
        ("lookup_we", "TOP.tb_core.dut.mem_stage_inst.tlb_inst.lookup_we", "bit"),
    ],
    "mispred": [
        ("lookup_we",          "TOP.tb_core.dut.mem_stage_inst.tlb_inst.lookup_we", "bit"),
        ("if_pc[31:0]",        "TOP.tb_core.dut.if_pc",                             "hex"),
        ("idex_pc_q[31:0]",    "TOP.tb_core.dut.idex_pc_q",                         "hex"),
        ("ex_branch_mispred",  "TOP.tb_core.dut.ex_branch_mispred",                 "bit"),
        ("redirect_ex",        "TOP.tb_core.dut.redirect_ex",                       "bit"),
        ("redirect_pc_ex",     "TOP.tb_core.dut.redirect_pc_ex",                    "hex"),
    ],
    "evict": [
        ("lookup_we", "TOP.tb_core.dut.mem_stage_inst.tlb_inst.lookup_we", "bit"),
    ],
}


def write_gtkw(out_path: str, vcd_name: str, sig_objs, title_comment: str, regen_cmd: str):
    """Write a GTKWave .gtkw save file using exact verified VCD paths."""
    lines = [
        "[*]",
        f"[*] GTKWave save file — {title_comment}",
        f"[*] Generate VCD: {regen_cmd}",
        f"[*] Open: gtkwave {vcd_name} {out_path}",
        "[*]",
        f'[dumpfile] "{vcd_name}"',
        "[timestart] 0",
        "[size] 1440 860",
        "[pos] -1 -1",
        "*-18.000000 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1",
    ]
    cur_attr = None
    for _label, full_key, fmt, _sig, _width in sig_objs:
        # @28 = binary/bit, @22 = hex, @24 = decimal (GTKWave save format flags)
        attr = "@28" if fmt == "bit" else ("@22" if fmt == "hex" else "@24")
        if attr != cur_attr:
            lines.append(attr)
            cur_attr = attr
        lines.append(full_key)
    lines.extend(["[pattern_trace] 1", "[pattern_trace] 0", ""])
    os.makedirs(os.path.dirname(out_path) or ".", exist_ok=True)
    with open(out_path, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))
    print(f"WROTE: {out_path}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("vcd", help="Path to VCD file (e.g., dump.vcd)")
    ap.add_argument("--out-dir", default="docs/waveforms", help="Output directory for PNGs")
    ap.add_argument("--margin-ns", type=float, default=20.0, help="Margin around zoomed TLB window (ns)")
    ap.add_argument("--prefix", default="tlb", help="Output filename prefix")
    ap.add_argument("--preset", choices=sorted(EXTRA_PRESETS.keys()), default="none", help="Extra signals preset")
    ap.add_argument("--zoom-suffix", default="miss_refill_hit", help="Suffix for zoomed PNG (e.g. zoom)")
    ap.add_argument("--zoom-start", type=float, default=None, help="Override zoom start time (ns)")
    ap.add_argument("--zoom-end", type=float, default=None, help="Override zoom end time (ns)")
    ap.add_argument("--title-tag", default="Data TLB Waveform", help="Plot title prefix")
    ap.add_argument("--no-annotations", action="store_true", help="Omit miss/PTW/refill/hit phase shading")
    ap.add_argument("--write-gtkw", default=None, help="Optional path to emit matching .gtkw file")
    ap.add_argument("--regen-cmd", default="", help="Command comment placed in generated .gtkw file")
    args = ap.parse_args()

    vcd = VCDVCD(args.vcd, store_tvs=True)
    scale = get_scale_ns(vcd)
    t_max = vcd.endtime * scale

    print(f"Loaded {args.vcd} (timescale={vcd.timescale['magnitude']}{vcd.timescale['unit']}, end={t_max:.1f} ns)")
    print("Hierarchical signals used:")

    sig_list = list(SIGNALS) + EXTRA_PRESETS[args.preset]
    sig_objs = []
    missing = []
    for label, path, fmt in sig_list:
        full_key, sig = resolve_signal(vcd, path)
        if sig is not None:
            width = int(sig.size)
            sig_objs.append((label, full_key, fmt, sig, width))
            print(f"  [OK]   {full_key} (width={width}, fmt={fmt})")
        else:
            missing.append(path)
            print(f"  [MISS] {path}")

    if missing:
        print("ERROR: missing signals in VCD:", missing, file=sys.stderr)
        sys.exit(1)

    ev = find_tlb_events(vcd, scale)
    print(f"Detected TLB events (ns): {ev}")

    annotations = []
    if not args.no_annotations and all(ev[k] is not None for k in ("req_rise", "ptw_rise", "ref_rise", "hit_rise")):
        ref_end = ev["ref_fall"] if ev["ref_fall"] is not None else ev["hit_rise"]
        hit_end = min(t_max, ev["hit_rise"] + args.margin_ns)
        annotations = [
            (ev["req_rise"], ev["ptw_rise"], "TLB miss", "#FCA5A5", "#B91C1C"),
            (ev["ptw_rise"], ev["ref_rise"], "PTW",      "#FDE68A", "#B45309"),
            (ev["ref_rise"], ref_end,        "Refill",   "#FED7AA", "#C2410C"),
            (ev["hit_rise"], hit_end,        "Hit",      "#BBF7D0", "#15803D"),
        ]
        z_start = max(0.0, ev["req_rise"] - args.margin_ns)
        z_end = min(t_max, ev["hit_rise"] + args.margin_ns)
    else:
        z_start, z_end = 0.0, t_max

    if args.zoom_start is not None:
        z_start = max(0.0, args.zoom_start)
    if args.zoom_end is not None:
        z_end = min(t_max, args.zoom_end)

    _, miss_sig = resolve_signal(vcd, "TOP.tb_core.dut.mem_stage_inst.tlb_miss_count")
    _, hit_sig = resolve_signal(vcd, "TOP.tb_core.dut.mem_stage_inst.tlb_hit_count")
    _, stall_sig = resolve_signal(vcd, "TOP.tb_core.dut.mem_stage_inst.tlb_stall_cycles")
    _, vpn_sig = resolve_signal(vcd, "TOP.tb_core.dut.mem_stage_inst.tlb_refill_vpn")
    miss_cnt = parse_val(miss_sig.tv[-1][1])
    hit_cnt = parse_val(hit_sig.tv[-1][1])
    stall_cnt = parse_val(stall_sig.tv[-1][1])
    vpn_w = int(vpn_sig.size)

    print(f"Zoom window: {z_start:.0f} ns – {z_end:.0f} ns")
    print(f"Final TLB stats in VCD: hits={hit_cnt}, misses={miss_cnt}, stall_cycles={stall_cnt}, vpn_width={vpn_w} (PAGE_BITS={32 - vpn_w})")

    draw_waveform(
        vcd, sig_objs, scale, 0.0, t_max,
        os.path.join(args.out_dir, f"{args.prefix}_full.png"),
        title=f"{args.title_tag} — Full Simulation",
        subtitle=f"Source: {os.path.basename(args.vcd)} | 0–{t_max:.0f} ns | Hits={hit_cnt}, Misses={miss_cnt}, TLB Stall Cycles={stall_cnt}, PAGE_BITS={32 - vpn_w}",
        annotations=annotations,
        is_zoom=False,
    )

    draw_waveform(
        vcd, sig_objs, scale, z_start, z_end,
        os.path.join(args.out_dir, f"{args.prefix}_{args.zoom_suffix}.png"),
        title=f"{args.title_tag} — Zoomed ({z_start:.0f}–{z_end:.0f} ns)",
        subtitle=f"Source: {os.path.basename(args.vcd)} | Window: {z_start:.0f}–{z_end:.0f} ns | Hex: addresses/VPN, Dec: counters",
        annotations=annotations,
        is_zoom=True,
    )

    if args.write_gtkw:
        write_gtkw(args.write_gtkw, "dump.vcd", sig_objs, args.title_tag, args.regen_cmd)


if __name__ == "__main__":
    main()
