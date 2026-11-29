# Initial local development entry points for the Generic reference module.
SHELL := /bin/bash
.DEFAULT_GOAL := help

MODULE ?= ram_sp
BACKEND ?= generic
SIM ?= vcs
CASE ?= all

.PHONY: help lint lint-test format format-check test test-xprop test-negative clean

help:
	@printf '%s\n' \
	    'make lint [BACKEND=generic]' \
	    'make lint-test [BACKEND=generic]' \
	    'make format | make format-check' \
	    'make test MODULE=ram_sp SIM=vcs|verilator [CASE=all]' \
	    'make test-xprop MODULE=ram_sp SIM=vcs [CASE=all]' \
	    'make test-negative MODULE=ram_sp SIM=vcs|verilator [CASE=all]' \
	    'make clean' \
	    'Initial scope: Generic functional simulation only; Xilinx and synthesis pending.'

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

clean:
	rm -rf -- build
