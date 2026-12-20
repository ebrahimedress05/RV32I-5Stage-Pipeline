# Phase 3 Waveforms (Cache & TLB)

## Committed Cache Waveforms
- `phase3_wf1_clean_miss_refill.png`
- `phase3_wf2_spatial_1cycle_hits.png`
- `phase3_wf3_conflict_thrashing_overview.png`
- `phase3_wf4_dirty_writeback_zoom.png`
- `phase3_wf5_dirty_refill_complete_zoom.png`

## Committed TLB Waveforms (300 DPI, generated via `sw/render_tlb_waveforms.py`)
All generated `.vcd` files are gitignored (`*.vcd`). Each scenario below has a full-simulation PNG, a zoomed PNG, and a matching GTKWave `.gtkw` save file.

| Scenario | Test / Config | Files |
| :--- | :--- | :--- |
| Back-to-back hits (store miss → 7 hits) | `tb/programs/phase3_tlb_hit_miss.s` (default `8`-entry / `4 KB`, `PTW_LAT=4`) | `tlb_b2b_hits_full.png`, `tlb_b2b_hits_zoom.png`, `tlb_b2b_hits.gtkw` *(also `tlb_hit_miss.gtkw`)* |
| Forced LRU eviction (5 pages, pass 1 stores / pass 2 loads) | `tb/programs/phase3_tlb_evict.s` (`TLB_ENTRIES=4 TLB_PAGE_BITS=8`) | `tlb_evict_full.png`, `tlb_evict_zoom.png`, `tlb_evict.gtkw` |
| True LRU vs FIFO (touch page 1 → evict page 2) | `tb/programs/phase3_tlb_lru_pattern.s` (`TLB_ENTRIES=4 TLB_PAGE_BITS=8`) | `tlb_lru_pattern_full.png`, `tlb_lru_pattern_zoom.png`, `tlb_lru_pattern.gtkw` |
| PTW latency variant (`PTW_LAT=8`) | `tb/programs/phase3_tlb_hit_miss.s` (`PTW_LAT=8`) | `tlb_ptw_lat8_full.png`, `tlb_ptw_lat8_zoom.png`, `tlb_ptw_lat8.gtkw` |
| TLB disabled bypass (`TLB_ENABLE=0`) | `tb/programs/phase3_tlb_hit_miss.s` (`TLB_ENABLE=0`) | `tlb_disabled_full.png`, `tlb_disabled_zoom.png`, `tlb_disabled.gtkw` |
| Branch mispredict redirect held during PTW stall | `tb/programs/phase3_tlb_mispred_stall.s` (default) | `tlb_mispred_stall_full.png`, `tlb_mispred_stall_zoom.png`, `tlb_mispred_stall.gtkw` |
| Exceptions coinciding with TLB miss stall | `tb/programs/phase3_tlb_stall_exc.s` (default) | `Phase_3_exc_tlb_stall.png` |

### Regenerating a VCD and inspecting in GTKWave
```bash
# Default 8-entry / 4 KB TLB (back-to-back hits)
make test PROGRAM=tb/programs/phase3_tlb_hit_miss.s
gtkwave dump.vcd WFs/Phase_3/tlb_b2b_hits.gtkw

# Forced eviction (4-entry / 256 B)
make test PROGRAM=tb/programs/phase3_tlb_evict.s TLB_ENTRIES=4 TLB_PAGE_BITS=8
gtkwave dump.vcd WFs/Phase_3/tlb_evict.gtkw

# True LRU vs FIFO pattern (4-entry / 256 B)
make test PROGRAM=tb/programs/phase3_tlb_lru_pattern.s TLB_ENTRIES=4 TLB_PAGE_BITS=8
gtkwave dump.vcd WFs/Phase_3/tlb_lru_pattern.gtkw

# Standalone TLB unit testbench (non-identity remap & R/W permission faults)
make build TOP_MODULE=tb_tlb
./obj_dir_tb_tlb/Vtb_tlb
```
