# Phase 3 Waveforms (Cache & TLB)

## Committed Cache Waveforms
- `phase3_wf1_clean_miss_refill.png`
- `phase3_wf2_spatial_1cycle_hits.png`
- `phase3_wf3_conflict_thrashing_overview.png`
- `phase3_wf4_dirty_writeback_zoom.png`
- `phase3_wf5_dirty_refill_complete_zoom.png`

## TLB Waveforms (needs manual capture in GTKWave)
Generated `.vcd` files are gitignored (`*.vcd`). No headless waveform-to-PNG renderer (`matplotlib` / `xvfb-run`) is installed in the automation environment, so save files and exact commands are provided below for quick manual capture:

### 1. Cold TLB miss, PTW refill, and subsequent hits (`tlb_hit_miss.png`)
```bash
make test PROGRAM=tb/programs/phase3_tlb_hit_miss.s
gtkwave dump.vcd WFs/Phase_3/tlb_hit_miss.gtkw
```
Expected stats: `Hits=7, Misses=1, HitRate=87.5%, StallCycles=5`.  
Capture `phase3_tlb_hit_miss.png` showing `tlb_hit=0` → `ptw_active_q=1` (`ptw_cnt_q: 0..3`) → `tlb_refill_en=1` → `tlb_hit=1` on the following 7 accesses.

### 2. Forced LRU eviction across 5 pages (`tlb_evict.png`)
```bash
make test PROGRAM=tb/programs/phase3_tlb_evict.s TLB_ENTRIES=4 TLB_PAGE_BITS=8
gtkwave dump.vcd WFs/Phase_3/tlb_evict.gtkw
```
Expected stats: `Hits=0, Misses=10, HitRate=0.0%, StallCycles=50` (page 1 evicted when page 5 refills, then re-misses on pass 2).  
Capture `phase3_tlb_evict.png` showing `tlb_miss_count` incrementing from `1` to `10` across both passes.

### 3. TLB unit testbench (optional, non-identity remap & permission fault)
```bash
make build TOP_MODULE=tb_tlb
./obj_dir_tb_tlb/Vtb_tlb
```
Expected: `ALL TLB TESTS PASSED!`
