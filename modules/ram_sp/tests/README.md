# Single-port RAM — initial test plan

Scope: Generic functional reference implementation of ftl_ram_sp. The initial matrix passed local simulation on 2026-11-30; see [the project README](../../../README.md#local-validation-results-2026-11-30) for tool versions, results and environment limitations. This model is not synthesis- or deployment-qualified; Xilinx is a subsequent development step.

The expected behavior is defined in [memory.md](../../../docs/memory.md) and the shared methodology in [verification.md](../../../docs/verification.md).

## Normal tests

Run every case with VCS and Verilator using the same testbench.

| Case | Configuration / purpose |
| --- | --- |
| baseline | 32-bit words, 32 words, full-word writes, latency 1 |
| min_depth | One word, 8-bit data, minimum address width |
| non_power_of_two | 17 words; legal boundary addresses |
| byte_write | 32-bit words with independent 8-bit lanes |
| latency_2 | 64-bit words, 17 words, 8-bit lanes, latency 2 |
| init_zero | Zero initialization, latency 2 |
| init_file | Eight 8-bit words, deterministic hexadecimal initialization |

Each case checks valid read responses, sequential access, read/write/idle transitions, pending reads, full-word and applicable lane writes, preservation of disabled lanes and no write on idle. The scoreboard does not compare unspecified response slots.

## X diagnostics

VCS only. Cases latency_1 and latency_2 verify startup, unwritten storage, partial writes, invalid response slots, unknown inactive inputs and valid reads followed by write/idle. Compare exact four-state data. Verilator is not a four-state substitute.

## Negative tests

Run isolated processes with expected FTL diagnostic IDs. The runner requires compile/elaboration success followed by the designated runtime rejection. VCS W-2024.09-SP1 can return zero after `$fatal`; the runner additionally requires exactly one Fatal record, a finish record and the expected diagnostic. Verilator accepts exit 1 or 134 with the expected diagnostic. Tool-specific rejection at an earlier stage needs local review rather than automatic acceptance.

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
| unknown_en, unknown_we, unknown_addr | FTL_RAM_SP_UNKNOWN_CONTROL (VCS only) |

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
```

The runner stages generated initialization files in the individual simulator working directory. For external use, relative INIT_FILE paths are relative to the simulator working directory. Run artifacts, configuration, commands, tool versions and logs are under build/. Simulator exit behavior is summarized in the project README; per-case parameter overrides are recorded in config.txt.

## Remaining qualification

- The initial applicable simulation cases have passed locally; retain the run evidence and rerun affected cases after changes. Formatting checks also pass with the shared configuration and documented local exceptions.
- Add further valid and invalid initialization cases, resource enum cases, geometry/mask boundaries and mixed operation patterns if needed after baseline testing. The initial normal cases use MEM_AUTO; the other resource categories have no Generic physical qualification claim.
- Establish and qualify a Xilinx implementation, including native resource mapping, VCS/XSim tests and FPGA synthesis/timing evidence. Do not claim hardware support based on this Generic model.
