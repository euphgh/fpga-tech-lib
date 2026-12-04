---
name: verification
description: Verify FTL primitives against approved contracts using self-checking SystemVerilog tests, negative and X-diagnostic cases, dual-simulator execution, and FPGA synthesis or deployment qualification. Use for test planning, test implementation, execution and result review.
---

# FTL verification workflow

## 1. Establish the verification scope

Read the root AGENTS.md, README.md, docs/verification.md, docs/development/development.md and the applicable primitive specification. Consult architecture.md for backend and physical requirements.

Identify the primitive, selected implementations, device/tool scope and claimed support level. Inspect existing tests and build infrastructure. Derive expected behavior from the approved contract before using RTL to understand implementation details. Do not treat the DUT or Generic model as the sole oracle.

## 2. Plan tests

Create or update a concise primitive-level test plan linking requirements to named cases, parameters, applicable backends/tools and expected outcomes. Use representative legal configurations, boundaries and relevant parameter interactions; do not build a general parameter sweep engine.

Separate normal functional tests, specified four-state X diagnostics, invalid parameter tests and illegal operation tests. For each expected failure record the intended stage, diagnostic or reason, and termination behavior. Exclusion and expected failure are different outcomes.

Identify synthesis/resource/timing checks and any additional deployment checks needed for the requested qualification. Do not infer hardware support from simulation.

## 3. Implement tests

Use self-checking SystemVerilog and the primitive's own tests directory. Share normal tests across backends of the same primitive. Do not introduce UVM, a common verification framework, formal flows or coverage infrastructure in the initial scope.

Use public interfaces for functional checking, explicit clock-edge scheduling and appropriate reference models. Forward static configurations through testbench parameters and keep runtime controls separate. Compare only defined outputs in normal tests. Check specified X behavior in separate four-state tests. Give each terminating negative case an isolated execution.

Maintain explicit successful completion and useful failure diagnostics. Do not weaken expected results to match an incorrect DUT. Report design defects separately; change the DUT only when explicitly assigned design work, following the design skill.

## 4. Execute and assess

Discover real Make targets, Bender source selection and local tool availability. Use existing flows or, when in scope, minimal shell/Tcl integration. Do not fabricate commands or silently substitute a missing tool.

Execute applicable normal tests with the required simulator pairs from docs/verification.md: Generic with VCS and Verilator; Xilinx with VCS and the complete Vivado Simulator flow. Run X-specific and negative tests with appropriate tool capabilities. Record exclusions and limitations rather than treating them as passes.

For expected failures, confirm the intended stage, diagnostic and rejection behavior. A nonzero exit status, unrelated compile error, missing license/library, crash or timeout is not evidence of a correct rejection.

For FPGA synthesis qualification, use meaningful constraints and an observable test design. Inspect synthesis logs, actual resource mapping, netlist structure and post-synthesis timing. For deployment qualification, perform the additional applicable implementation and physical checks. Do not treat estimated synthesis timing as routed signoff.

Keep independent runs isolated and preserve reproducible evidence. Record actual tool versions, backend, device, parameters, case, seed where relevant, commands and result locations.

## 5. Report qualification

Summarize the test plan, changed test sources and actual results by backend, tool and configuration. Distinguish pass, fail, not run and not applicable, with reasons. Report assertion failures, unexpected results, resource/timing observations and design defects without hiding them behind exclusions.

State the highest qualification level supported by evidence and what is still missing. An unavailable tool or unexecuted check remains unverified. Return actionable findings to the design owner; do not redefine the contract or declare unsupported configurations qualified.

Refine this workflow using real reference-module experience rather than adding hypothetical infrastructure or untested commands.
