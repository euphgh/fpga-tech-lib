# Local validation and qualification entry points.
SHELL := /bin/bash
.DEFAULT_GOAL := help

MODULE ?= ram_sp
BACKEND ?= generic
SIM ?= vcs
CASE ?= all
PART ?=
CLOCK_PERIOD ?= 10

.PHONY: help lint lint-test format format-check test test-xprop test-negative synth clean

help:
	@printf '%s\n' \
	    'make lint [BACKEND=generic|xilinx]' \
	    'make lint-test [BACKEND=generic|xilinx]' \
	    'make format | make format-check' \
	    'make test MODULE=ram_sp [BACKEND=generic|xilinx] SIM=<simulator> [CASE=all]' \
	    'make test-xprop MODULE=ram_sp SIM=vcs [CASE=all]' \
	    'make test-negative MODULE=ram_sp [BACKEND=generic|xilinx] SIM=<simulator> [CASE=all]' \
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
