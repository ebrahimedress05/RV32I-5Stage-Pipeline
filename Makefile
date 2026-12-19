# ============================================================
# Makefile — RV32I Pipelined Core (Verilator 5+)
# ============================================================
VERILATOR  = verilator
PYTHON     ?= python3
TOP_MODULE   ?= tb_core
BP_DYNAMIC   ?= 1
BP_ENTRIES   ?= 64
TRAP_VECTOR  ?= 0x100
CACHE_ASSOC   ?= 1
TLB_ENABLE    ?= 1
TLB_ENTRIES   ?= 8
TLB_PAGE_BITS ?= 12
PTW_LAT       ?= 4
ASSERTIONS    ?= 1

TRAP_VECTOR_SV := $(patsubst 0x%,32'h%,$(patsubst 0X%,32'h%,$(TRAP_VECTOR)))

ifeq ($(TOP_MODULE),tb_core)
  TB_SRCS    = tb/tb_core.sv
  TOP_GFLAGS = -GCACHE_ASSOC=$(CACHE_ASSOC) -GBP_DYNAMIC=$(BP_DYNAMIC) -GBP_ENTRIES=$(BP_ENTRIES) "-GTRAP_VECTOR=$(TRAP_VECTOR_SV)" -GTLB_ENABLE=$(TLB_ENABLE) -GTLB_ENTRIES=$(TLB_ENTRIES) -GTLB_PAGE_BITS=$(TLB_PAGE_BITS) -GPTW_LAT=$(PTW_LAT) -GENABLE_ASSERTIONS=$(ASSERTIONS)
  ifeq ($(CACHE_ASSOC)_$(BP_DYNAMIC)_$(BP_ENTRIES)_$(TRAP_VECTOR)_$(TLB_ENABLE)_$(TLB_ENTRIES)_$(TLB_PAGE_BITS)_$(PTW_LAT)_$(ASSERTIONS),1_1_64_0x100_1_8_12_4_1)
    BUILD_DIR = obj_dir
  else
    BUILD_DIR = obj_dir_ca$(CACHE_ASSOC)_bp$(BP_DYNAMIC)_e$(BP_ENTRIES)_tv$(TRAP_VECTOR)_tlb$(TLB_ENABLE)_te$(TLB_ENTRIES)_tp$(TLB_PAGE_BITS)_pl$(PTW_LAT)
  endif
else
  TB_SRCS    = tb/$(TOP_MODULE).sv
  TOP_GFLAGS =
  BUILD_DIR  = obj_dir_$(TOP_MODULE)
endif
SIM_BIN    = $(BUILD_DIR)/V$(TOP_MODULE)

PROGRAM    ?= tb/programs/sample_hazards.s
MAX_CYCLES ?= 1000

# List rv32i_pkg.sv first so all modules see shared types
RTL_SRCS = rtl/rv32i_pkg.sv \
           rtl/regfile.sv \
           rtl/alu.sv \
           rtl/imem.sv \
           rtl/dmem.sv \
           rtl/if_stage.sv \
           rtl/id_stage.sv \
           rtl/ex_stage.sv \
           rtl/mem_stage.sv \
           rtl/wb_stage.sv \
           rtl/hazard_unit.sv \
           rtl/branch_predictor.sv \
           rtl/cache.sv \
           rtl/tlb.sv \
           rtl/pipeline_checker.sv \
           rtl/core_top.sv

# Verilator 5 flags
VFLAGS = --binary --timing --trace --assert -Wall \
         --timescale 1ns/1ps \
         -Wno-DECLFILENAME -Wno-UNUSEDSIGNAL -Wno-UNUSEDPARAM \
         --top-module $(TOP_MODULE) \
         $(TOP_GFLAGS) \
         --Mdir $(BUILD_DIR)

.PHONY: all build test test-assoc2 assemble clean

all: test

build: $(SIM_BIN)

$(SIM_BIN): $(RTL_SRCS) $(TB_SRCS)
	$(VERILATOR) $(VFLAGS) $(RTL_SRCS) $(TB_SRCS)

test: build
	$(PYTHON) sw/run_test.py $(PROGRAM) --sim $(SIM_BIN) --max-cycles $(MAX_CYCLES) --trap-vector $(TRAP_VECTOR)

test-assoc2:
	$(MAKE) build CACHE_ASSOC=2
	@for s in tb/programs/*.s; do \
	  $(PYTHON) sw/run_test.py "$$s" --sim obj_dir_ca2_bp$(BP_DYNAMIC)_e$(BP_ENTRIES)_tv$(TRAP_VECTOR)_tlb$(TLB_ENABLE)_te$(TLB_ENTRIES)_tp$(TLB_PAGE_BITS)_pl$(PTW_LAT)/V$(TOP_MODULE) --max-cycles 2000 --trap-vector $(TRAP_VECTOR) || exit 1; \
	done

assemble:
	$(PYTHON) sw/asm.py $(PROGRAM)

clean:
	rm -rf obj_dir obj_dir_* *.vcd retire_log.txt golden_log.txt
