# Standalone VPU Verilator unit tests. Run via `make vpu-unit-test` (scripts/ocelot_env.sh provides verilator).
VPU_DIR := ../../generators/boom/src/main/resources/vsrc/vpu
BUILD   := build
TOP     := vpu_unit_top
VERILATOR ?= verilator

VPU_SRCS := $(VPU_DIR)/autogen_defines.h $(VPU_DIR)/briscv_defines.h $(VPU_DIR)/autogen_riscv_imabfv.v \
            $(VPU_DIR)/tt_vec_iadd.sv $(VPU_DIR)/tt_vec_imul.sv $(VPU_DIR)/tt_vec_idp.sv $(VPU_DIR)/tt_vec_mul_dp.sv

.PHONY: test clean
test: $(BUILD)/V$(TOP)
	$(BUILD)/V$(TOP) $(UT_ARGS)

$(BUILD)/V$(TOP): $(TOP).sv tb_vpu_unit.cpp rvv_fx_ref.h $(VPU_SRCS) $(wildcard $(VPU_DIR)/*.h)
	$(VERILATOR) --cc --exe --build -j 4 -O1 --top-module $(TOP) -Mdir $(BUILD) \
	  -Wno-fatal -Wno-lint -Wno-style -Wno-WIDTH -Wno-CASEINCOMPLETE -Wno-IMPLICIT \
	  -I$(VPU_DIR) $(VPU_SRCS) $(TOP).sv tb_vpu_unit.cpp -CFLAGS "-O1 -std=c++17 -I$(CURDIR)"
	test -x $@

clean:
	rm -rf $(BUILD)
