SHELL := /bin/bash
ENV := ./scripts/ocelot_env.sh
CONFIG ?= SmallBobcatConfig

SMOKE_TESTS := \
	tests/rvv/bringup_tests/ms1_vmv_vi.elf \
	tests/rvv/bringup_tests/ms2_vse64.elf \
	tests/rvv/bringup_tests/ms4_vle64.elf \
	tests/rvv/bringup_tests/ms5p1_vse64_m.elf \
	tests/rvv/bringup_tests/ms5p2_vle64_m.elf

VXRM_TESTS       := $(sort $(wildcard tests/rvv/vxrm_tests/*.S))
EXC_TESTS        := $(sort $(wildcard tests/rvv/exc_tests/*.S))
CSR_DECODE_TESTS := $(sort $(wildcard tests/rvv/csr_decode_tests/*.S))
VEC_LSU_TESTS    := $(sort $(wildcard tests/rvv/lsu_tests/*.S))
INT_MASK_TESTS   := $(sort $(wildcard tests/rvv/int_mask_tests/*.S))
FPU_DIV_TESTS    := $(sort $(wildcard tests/rvv/fpu_div_tests/*.S))
VLEN_TESTS       := $(sort $(wildcard tests/rvv/vlen_tests/*.S))

.PHONY: sim-build soc-smoke-test vpu-unit-test vxrm-test vec-exc-test \
        csr-decode-test vec-lsu-test vec-int-mask-test vec-fpu-div-test vlen-test test

sim-build:
	$(ENV) make -C sims/verilator CONFIG=$(CONFIG) -j8
	rm -rf tools/cde/target

soc-smoke-test:
	$(ENV) env CONFIG=$(CONFIG) ./scripts/run_rvv_verilator.sh $(SMOKE_TESTS)

vpu-unit-test:
	@if [ ! -f tests/vpu_unit/Makefile ]; then \
		echo "No tests/vpu_unit/Makefile yet"; \
		echo "TESTS passed=0 failed=1"; \
		exit 1; \
	fi
	$(ENV) make -C tests/vpu_unit test

vxrm-test:
	@if [ -z "$(VXRM_TESTS)" ]; then \
		echo "No tests in tests/rvv/vxrm_tests/*.S"; \
		echo "TESTS passed=0 failed=1"; \
		exit 1; \
	fi
	$(ENV) env CONFIG=$(CONFIG) ./scripts/run_rvv_verilator.sh $(VXRM_TESTS)

vec-exc-test:
	@if [ -z "$(EXC_TESTS)" ]; then \
		echo "No tests in tests/rvv/exc_tests/*.S"; \
		echo "TESTS passed=0 failed=1"; \
		exit 1; \
	fi
	$(ENV) env CONFIG=$(CONFIG) ./scripts/run_rvv_verilator.sh $(EXC_TESTS)

csr-decode-test:
	@if [ -z "$(CSR_DECODE_TESTS)" ]; then \
		echo "No tests in tests/rvv/csr_decode_tests/*.S"; \
		echo "TESTS passed=0 failed=1"; \
		exit 1; \
	fi
	$(ENV) env CONFIG=$(CONFIG) ./scripts/run_rvv_verilator.sh $(CSR_DECODE_TESTS)

vec-lsu-test:
	@if [ -z "$(VEC_LSU_TESTS)" ]; then \
		echo "No tests in tests/rvv/lsu_tests/*.S"; \
		echo "TESTS passed=0 failed=1"; \
		exit 1; \
	fi
	$(ENV) env CONFIG=$(CONFIG) ./scripts/run_rvv_verilator.sh $(VEC_LSU_TESTS)

vec-int-mask-test:
	@if [ -z "$(INT_MASK_TESTS)" ]; then \
		echo "No tests in tests/rvv/int_mask_tests/*.S"; \
		echo "TESTS passed=0 failed=1"; \
		exit 1; \
	fi
	$(ENV) env CONFIG=$(CONFIG) ./scripts/run_rvv_verilator.sh $(INT_MASK_TESTS)

vec-fpu-div-test:
	@if [ -z "$(FPU_DIV_TESTS)" ]; then \
		echo "No tests in tests/rvv/fpu_div_tests/*.S"; \
		echo "TESTS passed=0 failed=1"; \
		exit 1; \
	fi
	$(ENV) env CONFIG=$(CONFIG) TIMEOUT_CYCLES=$${TIMEOUT_CYCLES:-20000000} ./scripts/run_rvv_verilator.sh $(FPU_DIV_TESTS)

vlen-test:
	$(ENV) env CONFIG=$(CONFIG) ./scripts/run_rvv_verilator.sh $(VLEN_TESTS)

test: vpu-unit-test soc-smoke-test vxrm-test vec-exc-test csr-decode-test vec-lsu-test vec-int-mask-test vec-fpu-div-test vlen-test
