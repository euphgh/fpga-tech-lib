# Local validation and qualification entry points.
SHELL := /bin/bash
.DEFAULT_GOAL := help

MODULE ?= ram_sp
BACKEND ?= generic
SIM ?= vcs
CASE ?= all
PART ?=
CLOCK_PERIOD ?= 10

.PHONY: help lint lint-test format format-check test test-xprop test-negative synth clean \
    check-workflow test-utilities check-macros check-severity

help:
	@printf '%s\n' \
	    'make lint [BACKEND=generic|xilinx]' \
	    'make lint-test [BACKEND=generic|xilinx]' \
	    'make format | make format-check' \
	    'make check-workflow' \
	    'make test MODULE=ram_sp [BACKEND=generic|xilinx] SIM=<simulator> [CASE=all]' \
	    'make test-xprop MODULE=ram_sp SIM=vcs [CASE=all]' \
	    'make test-negative MODULE=ram_sp [BACKEND=generic|xilinx] SIM=<simulator> [CASE=all]' \
	    'make test-utilities SIM=vcs|verilator|xsim' \
	    'make check-macros SIM=vcs|verilator|xsim|vivado|all' \
	    'make check-severity SIM=vcs|verilator|xsim' \
	    'make clean' \
	    'Xilinx: BACKEND=xilinx SIM=vcs|xsim; Generic: SIM=vcs|verilator.' \
	    'make synth MODULE=ram_sp BACKEND=xilinx PART=<device> [CASE=all] [CLOCK_PERIOD=10]'

lint:
	@bash scripts/lint.sh "$(BACKEND)" design

lint-test:
	@bash scripts/lint.sh "$(BACKEND)" normal

format:
	@bash scripts/format.sh apply

format-check:
	@bash scripts/format.sh check

check-workflow:
	@for script in scripts/*.sh tests/integration/*.sh; do bash -n "$$script"; done
	@bash tests/integration/check_workflow.sh
	@bash tests/integration/check_result_classification.sh
	@python3 tests/integration/check_timing_classifier.py

test-utilities:
	@bash tests/integration/run_utilities.sh "$(SIM)"

check-macros:
	@bash tests/integration/check_macros.sh "$(SIM)"

check-severity:
	@bash tests/integration/check_severity_flow.sh "$(SIM)"

test:
	@bash scripts/run_test.sh "$(MODULE)" "$(BACKEND)" "$(SIM)" normal "$(CASE)"

test-xprop:
	@bash scripts/run_test.sh "$(MODULE)" "$(BACKEND)" "$(SIM)" xprop "$(CASE)"

test-negative:
	@bash scripts/run_test.sh "$(MODULE)" "$(BACKEND)" "$(SIM)" negative "$(CASE)"

synth:
	@bash scripts/synth_ram_sp.sh "$(MODULE)" "$(BACKEND)" "$(PART)" "$(CASE)" "$(CLOCK_PERIOD)"

clean:
	rm -rf -- build
