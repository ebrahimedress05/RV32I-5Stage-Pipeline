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
GROUP         ?= TBD
DEMO_URL      ?=

TRAP_VECTOR_SV := $(patsubst 0x%,32'h%,$(patsubst 0X%,32'h%,$(TRAP_VECTOR)))

ifeq ($(TOP_MODULE),tb_core)
  TB_SRCS    = tb/tb_core.sv
  TOP_GFLAGS = -GCACHE_ASSOC=$(CACHE_ASSOC) -GBP_DYNAMIC=$(BP_DYNAMIC) -GBP_ENTRIES=$(BP_ENTRIES) "-GTRAP_VECTOR=$(TRAP_VECTOR_SV)" -GTLB_ENABLE=$(TLB_ENABLE) -GTLB_ENTRIES=$(TLB_ENTRIES) -GTLB_PAGE_BITS=$(TLB_PAGE_BITS) -GPTW_LAT=$(PTW_LAT) -GENABLE_ASSERTIONS=$(ASSERTIONS)
  ifeq ($(CACHE_ASSOC)_$(BP_DYNAMIC)_$(BP_ENTRIES)_$(TRAP_VECTOR)_$(TLB_ENABLE)_$(TLB_ENTRIES)_$(TLB_PAGE_BITS)_$(PTW_LAT)_$(ASSERTIONS),1_1_64_0x100_1_8_12_4_1)
    BUILD_DIR = obj_dir
  else
    BUILD_DIR = obj_dir_ca$(CACHE_ASSOC)_bp$(BP_DYNAMIC)_e$(BP_ENTRIES)_tv$(TRAP_VECTOR)_tlb$(TLB_ENABLE)_te$(TLB_ENTRIES)_tp$(TLB_PAGE_BITS)_pl$(PTW_LAT)_a$(ASSERTIONS)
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
           rtl/func_coverage.sv \
           rtl/core_top.sv

# Verilator 5 flags
VFLAGS = --binary --timing --trace --assert -Wall \
         --timescale 1ns/1ps \
         -Wno-DECLFILENAME -Wno-UNUSEDSIGNAL -Wno-UNUSEDPARAM \
         --top-module $(TOP_MODULE) \
         $(TOP_GFLAGS) \
         --Mdir $(BUILD_DIR)

.PHONY: all build test test-assoc2 coverage coverage-report report zip assemble clean

all: test

build: $(SIM_BIN)

$(SIM_BIN): $(RTL_SRCS) $(TB_SRCS)
	$(VERILATOR) $(VFLAGS) $(RTL_SRCS) $(TB_SRCS)

test: build
	$(PYTHON) sw/run_test.py $(PROGRAM) --sim $(SIM_BIN) --max-cycles $(MAX_CYCLES) --trap-vector $(TRAP_VECTOR)

test-assoc2:
	$(MAKE) build CACHE_ASSOC=2
	@for s in tb/programs/*.s; do \
	  $(PYTHON) sw/run_test.py "$$s" --sim obj_dir_ca2_bp$(BP_DYNAMIC)_e$(BP_ENTRIES)_tv$(TRAP_VECTOR)_tlb$(TLB_ENABLE)_te$(TLB_ENTRIES)_tp$(TLB_PAGE_BITS)_pl$(PTW_LAT)_a$(ASSERTIONS)/V$(TOP_MODULE) --max-cycles 2000 --trap-vector $(TRAP_VECTOR) || exit 1; \
	done

COV_DIR      ?= obj_dir_cov
COVERAGE_OUT ?= coverage

coverage:
	rm -rf $(COV_DIR)* $(COVERAGE_OUT) logs
	mkdir -p $(COVERAGE_OUT)/dats logs
	$(VERILATOR) --binary --timing --assert --coverage -Wall \
	  --timescale 1ns/1ps -Wno-DECLFILENAME -Wno-UNUSEDSIGNAL -Wno-UNUSEDPARAM \
	  --top-module tb_core -GCACHE_ASSOC=1 -GBP_DYNAMIC=1 -GBP_ENTRIES=64 \
	  -GTLB_ENABLE=1 -GTLB_ENTRIES=8 -GTLB_PAGE_BITS=12 -GPTW_LAT=4 \
	  -GENABLE_ASSERTIONS=$(ASSERTIONS) --Mdir $(COV_DIR)_bp1_e64 $(RTL_SRCS) tb/tb_core.sv
	$(VERILATOR) --binary --timing --assert --coverage -Wall \
	  --timescale 1ns/1ps -Wno-DECLFILENAME -Wno-UNUSEDSIGNAL -Wno-UNUSEDPARAM \
	  --top-module tb_core -GCACHE_ASSOC=1 -GBP_DYNAMIC=0 -GBP_ENTRIES=64 \
	  -GTLB_ENABLE=1 -GTLB_ENTRIES=8 -GTLB_PAGE_BITS=12 -GPTW_LAT=4 \
	  -GENABLE_ASSERTIONS=$(ASSERTIONS) --Mdir $(COV_DIR)_bp0_e64 $(RTL_SRCS) tb/tb_core.sv
	$(VERILATOR) --binary --timing --assert --coverage -Wall \
	  --timescale 1ns/1ps -Wno-DECLFILENAME -Wno-UNUSEDSIGNAL -Wno-UNUSEDPARAM \
	  --top-module tb_core -GCACHE_ASSOC=1 -GBP_DYNAMIC=1 -GBP_ENTRIES=4 \
	  -GTLB_ENABLE=1 -GTLB_ENTRIES=8 -GTLB_PAGE_BITS=12 -GPTW_LAT=4 \
	  -GENABLE_ASSERTIONS=$(ASSERTIONS) --Mdir $(COV_DIR)_bp1_e4 $(RTL_SRCS) tb/tb_core.sv
	$(VERILATOR) --binary --timing --assert --coverage -Wall \
	  --timescale 1ns/1ps -Wno-DECLFILENAME -Wno-UNUSEDSIGNAL -Wno-UNUSEDPARAM \
	  --top-module tb_core -GCACHE_ASSOC=2 -GBP_DYNAMIC=1 -GBP_ENTRIES=64 \
	  -GTLB_ENABLE=1 -GTLB_ENTRIES=8 -GTLB_PAGE_BITS=12 -GPTW_LAT=4 \
	  -GENABLE_ASSERTIONS=$(ASSERTIONS) --Mdir $(COV_DIR)_ca2 $(RTL_SRCS) tb/tb_core.sv
	$(VERILATOR) --binary --timing --assert --coverage -Wall \
	  --timescale 1ns/1ps -Wno-DECLFILENAME -Wno-UNUSEDSIGNAL -Wno-UNUSEDPARAM \
	  --top-module tb_core -GCACHE_ASSOC=1 -GBP_DYNAMIC=1 -GBP_ENTRIES=64 \
	  -GTLB_ENABLE=1 -GTLB_ENTRIES=4 -GTLB_PAGE_BITS=8 -GPTW_LAT=4 \
	  -GENABLE_ASSERTIONS=$(ASSERTIONS) --Mdir $(COV_DIR)_tlb4 $(RTL_SRCS) tb/tb_core.sv
	$(VERILATOR) --binary --timing --assert --coverage -Wall \
	  --timescale 1ns/1ps -Wno-DECLFILENAME -Wno-UNUSEDSIGNAL -Wno-UNUSEDPARAM \
	  --top-module tb_core -GCACHE_ASSOC=1 -GBP_DYNAMIC=1 -GBP_ENTRIES=64 \
	  -GTLB_ENABLE=0 -GTLB_ENTRIES=8 -GTLB_PAGE_BITS=12 -GPTW_LAT=4 \
	  -GENABLE_ASSERTIONS=$(ASSERTIONS) --Mdir $(COV_DIR)_tlb0 $(RTL_SRCS) tb/tb_core.sv
	@$(PYTHON) sw/cov_report.py --run-all --cov-dir $(COV_DIR) --out-dir $(COVERAGE_OUT)

coverage-report:
	verilator_coverage --write $(COVERAGE_OUT)/merged.dat --write-info $(COVERAGE_OUT)/merged.info --annotate $(COVERAGE_OUT)/annotated $(COVERAGE_OUT)/dats/*.dat
	@$(PYTHON) sw/cov_report.py --summarize $(COVERAGE_OUT)/bins.txt --out-dir $(COVERAGE_OUT)

assemble:
	$(PYTHON) sw/asm.py $(PROGRAM)

report:
	$(PYTHON) sw/build_report.py --group "$(GROUP)" --demo-url "$(DEMO_URL)"

zip: clean
	$(PYTHON) sw/make_zip.py --group "$(GROUP)"

clean:
	rm -rf obj_dir obj_dir_* coverage logs *.vcd retire_log.txt golden_log.txt
