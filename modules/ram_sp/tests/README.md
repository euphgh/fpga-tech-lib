# Single-port RAM — test and qualification plan

Scope: the Generic functional reference and the Xilinx XPM backend of ftl_ram_sp. The initial matrix passed local simulation on 2026-11-30; see [the project README](../../../README.md#local-validation-results-2026-11-30) for tool versions, results and environment limitations. P2 results and resource qualification are recorded in the [Xilinx plan](../../../docs/ram-sp-xilinx-plan.md). Generic remains simulation-only; no backend is deployment-qualified.

The expected behavior is defined in [memory.md](../../../docs/memory.md) and the shared methodology in [verification.md](../../../docs/verification.md).

## Normal tests

Generic uses VCS and Verilator; Xilinx uses VCS and XSim with the same testbench. `RESOURCE_KIND` selects the public enum (0=AUTO, 1=BLOCK, 2=DISTRIBUTED), defaulting to AUTO.

| Case | Configuration / purpose |
| --- | --- |
| baseline | 32-bit words, 32 words, full-word writes, latency 1 |
| min_depth | One word, 8-bit data, minimum address width |
| non_power_of_two | 17 words; legal boundary addresses |
| byte_write | 32-bit words, 16 words, independent 8-bit lanes |
| latency_2 | 64-bit words, 17 words, 8-bit lanes, latency 2 |
| init_zero | 16-bit words, 5 words, full-word writes, zero initialization, latency 2 |
| init_file | Eight 8-bit words, deterministic hexadecimal initialization |

Each case checks valid read responses, sequential access, read/write/idle transitions, pending reads, full-word and applicable lane writes, preservation of disabled lanes and no write on idle. Alternating mixed masks and distinct data patterns also check that disabled lanes retain their contents. The scoreboard does not compare unspecified response slots.

For Xilinx, `min_depth` is **unsupported**, because XPM requires at least two words.
`init_file` is **unsupported**, because portable file ingestion is not yet qualified.
The runner prints these classifications; it does not count them as passes. Dedicated
negative cases below verify explicit rejection. The other five existing cases apply.
The following additional normal cases apply to Xilinx:

| Case | DATA_WIDTH | DEPTH | WRITE_GRANULARITY | READ_LATENCY | RESOURCE | INIT_MODE |
| --- | ---: | ---: | ---: | ---: | --- | --- |
| block_word | 32 | 1024 | 32 | 1 | BLOCK | NONE |
| block_byte | 32 | 1024 | 8 | 1 | BLOCK | NONE |
| block_latency2 | 64 | 1024 | 8 | 2 | BLOCK | NONE |
| distributed_word | 32 | 32 | 32 | 1 | DISTRIBUTED | NONE |
| distributed_latency2 | 32 | 32 | 32 | 2 | DISTRIBUTED | NONE |
| block_zero | 32 | 1024 | 32 | 2 | BLOCK | ZERO |
| distributed_byte | 32 | 32 | 8 | 2 | DISTRIBUTED | NONE |
| block_nine | 36 | 1024 | 9 | 2 | BLOCK | NONE |

These are explicit tested configurations, not qualification of the full parameter
Cartesian product. Both read latencies exercise read followed by same-address
write and read followed by idle. Synthesis uses the same named configurations.

## X diagnostics

Generic/VCS only. Cases latency_1 and latency_2 verify startup, unwritten storage, partial writes, invalid response slots, unknown inactive inputs and valid reads followed by write/idle. Compare exact four-state data. Verilator is not a four-state substitute.

## Negative tests

Run isolated processes with expected FTL diagnostic IDs. The runner requires compile/elaboration success followed by the designated runtime rejection. VCS W-2024.09-SP1 can return zero after `$fatal`; the runner additionally requires exactly one Fatal record, a finish record and the expected diagnostic. XSim 2024.2 also returns zero after `$fatal`; it requires one Fatal record and `$finish called at time`, together with the expected diagnostic. Verilator accepts exit 1 or 134 with the expected diagnostic. Tool-specific rejection at an earlier stage needs local review rather than automatic acceptance.

| Case(s) | Expected diagnostic |
| --- | --- |
| invalid_width | FTL_RAM_SP_INVALID_WIDTH |
| invalid_depth | FTL_RAM_SP_INVALID_DEPTH |
| invalid_granularity, zero_granularity | FTL_RAM_SP_INVALID_GRANULARITY |
| invalid_latency | FTL_RAM_SP_INVALID_LATENCY |
| invalid_resource | FTL_RAM_SP_INVALID_RESOURCE |
| invalid_init_mode | FTL_RAM_SP_INVALID_INIT_MODE |
| missing_init_name, unexpected_init_name | FTL_RAM_SP_INVALID_INIT_FILE |
| init_missing | FTL_RAM_SP_INIT_OPEN |
| init_short, init_long | FTL_RAM_SP_INIT_COUNT |
| init_digit, init_directive | FTL_RAM_SP_INIT_DIGIT |
| init_overflow | FTL_RAM_SP_INIT_WIDTH |
| invalid_address | FTL_RAM_SP_INVALID_ADDR |
| unknown_en, unknown_we, unknown_addr | FTL_RAM_SP_UNKNOWN_CONTROL (VCS and Xilinx/XSim; not Verilator) |

File-content negatives (`init_missing` through `init_directive`) apply only to
Generic. Xilinx instead checks `unsupported_init_file`; this does **not** validate
file contents or missing-file handling. All other original negative cases apply
to Xilinx, including unknown controls in both four-state simulators.

| Xilinx-only case | Expected diagnostic |
| --- | --- |
| unsupported_depth | FTL_RAM_SP_XILINX_DEPTH |
| unsupported_lane | FTL_RAM_SP_XILINX_LANE |
| unsupported_width | FTL_RAM_SP_XILINX_SIZE |
| unsupported_size | FTL_RAM_SP_XILINX_SIZE |
| unsupported_address_width | FTL_RAM_SP_XILINX_SIZE |
| unsupported_init_file | FTL_RAM_SP_XILINX_INIT_FILE |

## P3 case organization (implementation pending local regression)

The explicit case inventory is in [cases.sh](cases.sh). Normal and synthesis runners use the same numeric geometry rows; parameter-negative cases directly override the testbench parameters instead of selecting nested TEST_CASE expressions. HAS_INIT_FILE selects the fixed negative.hex fixture name without simulator-specific string quoting. Operation negatives retain their existing selector. The P2 results below are historical; the refactored flows must be rerun before claiming P3 qualification.

## Local execution

From the repository root:

```sh
make lint
make lint-test
make format-check
make test MODULE=ram_sp SIM=vcs
make test MODULE=ram_sp SIM=verilator
make test-xprop MODULE=ram_sp SIM=vcs
make test-negative MODULE=ram_sp SIM=vcs
make test-negative MODULE=ram_sp SIM=verilator
make test MODULE=ram_sp SIM=vcs CASE=latency_2
make lint BACKEND=xilinx
make lint-test BACKEND=xilinx
make test BACKEND=xilinx SIM=vcs
make test BACKEND=xilinx SIM=xsim
make test-negative BACKEND=xilinx SIM=vcs
make test-negative BACKEND=xilinx SIM=xsim
make synth BACKEND=xilinx PART=xcku040-ffva1156-2-e CASE=all CLOCK_PERIOD=10
```

The runner stages generated initialization files in the individual simulator working directory. For external use, relative INIT_FILE paths are relative to the simulator working directory. Run artifacts, configuration, commands, tool versions and logs are under build/. Simulator exit behavior is summarized in the project README; per-case parameter overrides are recorded in config.txt.

## P2 execution results (2026-12-01)

- Xilinx: 13 normal and 19 negative cases passed in each of VCS and XSim (64 runs).
  The original min_depth/init_file cases remain unsupported, not passed.
- Generic: VCS 7 normal, 2 X and 19 negative; Verilator 7 normal and 16 negative
  passed (51 runs). Unknown-control and X diagnostics remain inapplicable to Verilator.
- Synthesis: all 13 legal cases and 5 expected rejection cases passed on
  xcku040-ffva1156-2-e, Vivado 2024.2. Reports and limits are in the P2 plan.
- Both backends passed design/normal-test Slang lint and format-check.

## Synthesis and support boundary

The synthesis harness exposes DUT inputs/outputs directly. The XDC defines a
10 ns clock by default and 2 ns input/output delays. `CASE=all` runs the 13 legal
Xilinx configurations and five rejection cases: `invalid_depth`,
`unsupported_depth`, `unsupported_lane`, `unsupported_size`, `unsupported_init_file`.
Expected synthesis rejection requires a nonzero tool exit and the intended FTL ID;
a tool crash or unrelated error is not a pass. Vivado 2024.2 evaluates the constant
`$fatal` branch during synthesis (`Synth 8-6058`). Runtime diagnostics are simulation-only.

XPM sources come from `XILINX_VIVADO`, or the installation located through `vivado`
on PATH. Keep the `vivado`, `xvlog`, `xelab` and `xsim` executables from that same
release. VCS compiles the installed XPM sources; XSim analyzes them with `xvlog`,
elaborates with `xelab`, then runs the snapshot. Slang also analyzes the actual
XPM library, without black-box stubs or unresolved-module waivers.

Evidence paths:
- `build/test/ram_sp/<backend>/<sim>/<category>/<case>/`: source lists, parameters,
  command lines, versions, compile/elaboration/simulation logs and `result.txt`.
- `build/synth/ram_sp/xilinx/<part>/<case>/`: configuration, commands, reports,
  primitive cell list, register mapping, checkpoint, netlist and `result.txt`.
- `build/p2/`: inspected source selections, signatures and experiment evidence.

Refer to the P2 plan for actual results, warning review, accepted parameter bounds
and remaining risks. INIT_FILE staging/conversion and physical deployment checks
remain future work. Generic INIT_FILE and X diagnostics retain their existing flow.
