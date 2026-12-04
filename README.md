# FTL — FPGA Technology Library

FTL is a lightweight, FPGA-first library of technology-dependent SystemVerilog primitives with portable public interfaces and replaceable platform implementations.

It isolates technology-specific hardware resources and physical implementation details from application RTL, while encouraging clean, portable frontend design. FTL is not a general-purpose common-cell library or a one-to-one replacement for vendor IP libraries.

## Project status

FTL is in initial development. The Generic `ftl_ram_sp` reference and the first Xilinx XPM backend are implemented. The initial Generic validation is recorded below; P2 adds shared VCS/XSim verification and Vivado synthesis qualification for an explicit NONE/ZERO initialization scope on `xcku040-ffva1156-2-e`. See [P2 results](#p2-xilinx-validation-2026-12-01) and the [P2 plan and risk register](docs/ram-sp-xilinx-plan.md). INIT_FILE and depth-one configurations are explicitly unsupported by the Xilinx backend. Other primitives and FPGA deployment qualification remain pending; this is not a general-purpose qualified release.

The project, GitHub repository and Bender package are named `ftl`.

## Design philosophy

- **Use-case driven:** expose capabilities needed by frontend designs, not every parameter offered by vendor IP.
- **Minimum necessary contract:** guarantee required behavior precisely; leave unnecessary behavior unspecified.
- **Native capability first:** use native hardware resources and qualified inference, without unnecessary feature emulation.
- **Fail fast:** reject unsupported configurations rather than silently relaxing requirements.
- **Portability by construction:** guide application RTL away from technology-specific assumptions.
- **Explicit escape hatch:** use vendor primitives directly when specialized capabilities fall outside FTL's contract.

For example, FTL memories guarantee valid synchronous read responses without exposing a public WRITE_MODE. Generic four-state models expose invalid response slots as X to reveal accidental dependencies. Explicit memory resource selections are requirements, not advisory hints.

## Planned primitive inventory

| Category | Primitive | Purpose |
| --- | --- | --- |
| CDC | `ftl_cdc_sync` | Single-bit level synchronizer |
| Reset | `ftl_rst_sync` | Asynchronous assertion, synchronous deassertion |
| RAM | [`ftl_ram_sp`](modules/ram_sp/README.md) | Single-port RAM |
| RAM | `ftl_ram_sdp` | Simple dual-port RAM |
| RAM | `ftl_ram_tdp` | True dual-port RAM |
| ROM | `ftl_rom_sp` | Single-port ROM |
| ROM | `ftl_rom_dp` | Dual-port ROM |
| Clock | `ftl_clk_buf` | Dedicated clock buffering |
| Clock | `ftl_clk_gate` | Functional clock gating |
| Clock | `ftl_clk_mux2` | Static or controlled clock selection |

This table describes the initial planned scope. Memory interfaces are specified in [docs/memory.md](docs/memory.md); CDC, reset and clock names and detailed contracts remain subject to their specifications. Advanced clock functions and other technology-specific resources may be added when justified by concrete requirements.

## Backend model

Each public primitive has the same module name and interface across backends. Generic provides the complete functional reference implementation set as the library is developed. A platform can replace individual Generic implementations using Bender's native `override_files` mechanism and inherit the remaining sources.

```text
Application RTL
    |
FTL public primitive contracts
    |
Bender source selection
    |
Generic baseline + optional platform replacements
```

The default backend is Generic. The explicit targets are `ftl_generic` and `ftl_xilinx`, with additional platform targets introduced as needed. Select at most one backend target; independent test and EDA-tool targets may be combined with it. Unsupported configurations must not trigger dynamic fallback. Generic simulation support does not automatically establish FPGA deployment support.

The Bender manifest selects the Generic single-port RAM by default. `ftl_xilinx` replaces it with the XPM implementation, preserving the public interface. Source replacement has been checked with Bender 0.32.1. See [architecture](docs/architecture.md) for the source-selection contract and limitations of basename overrides.

## Repository organization

FTL uses a primitive-centric layout with one root Bender package. The following is the intended structure, not a list of files already implemented.

```text
ftl/
  Bender.yml
  Makefile
  README.md
  AGENTS.md
  .agents/skills/
  docs/
  modules/
    ram_sp/
      design/
        generic/
        xilinx/
      tests/
      constraints/    # when needed
  common/
    design/
    tests/
  tests/integration/
  scripts/
  build/              # generated, ignored by Git
```

Each primitive owns its backend implementations and contract-driven tests. Shared packages and reusable utilities live under common/. Handwritten HDL follows SystemVerilog conventions, one design unit per file, and the `ftl_` namespace.

## Development and verification

GNU Make is the development entry point; Bender manages HDL dependencies and source selection. Shell scripts handle command execution and simple orchestration, Python handles complex data processing, and Tcl handles EDA-native operations. Slang provides dedicated HDL lint and Verible provides formatting.

Functional verification uses self-checking SystemVerilog testbenches shared across backends of the same primitive:

| Backend | Required normal-test simulators |
| --- | --- |
| Generic | VCS and Verilator |
| Xilinx | VCS and Vivado Simulator (xvlog, xelab, xsim) |

Separate X-diagnostic and expected-failure tests validate unspecified-response diagnostics and contract enforcement. FPGA hardware implementations require synthesis, resource mapping inspection and post-synthesis timing review; deployment qualification additionally requires applicable physical implementation checks. Formal verification and coverage metrics are deferred.

Engineers install tools locally and record the actual tool versions and device/configuration used for qualification. Hosted CI and automated interface/backend isolation checks are low-priority follow-up work, not substitutes for required engineering verification.

## Initial local validation

Install Bender, GNU Make, Bash, Slang, Verible Formatter and the applicable simulators locally. From the repository root:

```sh
make help
make lint
make lint-test
make format-check
make test MODULE=ram_sp SIM=vcs
make test MODULE=ram_sp SIM=verilator
make test-xprop MODULE=ram_sp SIM=vcs
make test-negative MODULE=ram_sp SIM=vcs
make test-negative MODULE=ram_sp SIM=verilator
```

Use CASE to select an individual case (for example, CASE=latency_2 with the normal test). See the [single-port RAM test plan](modules/ram_sp/tests/README.md) for the case inventory and expected outcomes. Results and tool records are written under build/. The results and environment limitations of the local run are recorded below. The Generic RAM is a functional reference model, not a qualified synthesis implementation.

### Local validation results (2026-11-30)

The initial Generic `ram_sp` matrix passed all 51 applicable simulation runs:

| Category | VCS | Verilator |
| --- | --- | --- |
| Normal | 7/7 passed | 7/7 passed |
| X diagnostics | 2/2 passed | Not applicable: two-state simulation |
| Negative | 19/19 passed | 16/16 passed; 3 unknown-control cases not applicable |

Normal tests completed 147 valid read comparisons per simulator. Negative tests
matched the intended FTL diagnostic and termination; operation tests also reached
the trigger marker. VCS returned 0 after the expected `$fatal`, while Verilator
returned 1. The runner checks diagnostics and termination records as well as exit
status. Slang design and normal-test lint passed with zero errors and warnings
after supplying the default `1ns/1ps` timescale.

Tools used: GNU Make 4.4.1, Bash 5.2.21, Bender 0.32.1,
Slang 11.0.0+7ddf4059f, VCS W-2024.09-SP1_Full64, Verilator 5.054,
GCC 9.5.0 and Clang 18.1.3. VCS ran outside the agent sandbox and emitted
`LINX_KRNL` for Linux 6.17.11-061711-generic; these results do not establish vendor
support for the host OS. The missing-file negative test also emitted the expected
`STASKW_CO` warning before its FTL diagnostic.

Formatting subsequently passed with system-installed Verible
v0.0-4302-gc6b29d62 and `.verible-format`. The configuration retains four-space
indentation and a 100-column target; narrowly scoped native format-control comments
preserve separate time declarations and task formal arguments as documented in
[development conventions](docs/development/development.md#6-static-analysis-and-formatting).
Repeated formatting changed no files. Token comparisons for all six SV files
matched after excluding added format-control comments, and both lint targets
passed again. Simulation was not repeated for these whitespace/comment-only changes.

Per-case parameters, commands, tool records and logs are under
`build/test/ram_sp/generic/<sim>/<category>/<case>/`; lint evidence is under
`build/lint/generic/`, and the result inventory and source hashes are under
`build/qualification/`. Formatting follow-up snapshots are under
`build/format/layout-fix/`. These generated artifacts are ignored by Git and must
be retained separately when transferring validation evidence.

This result covers only the explicit cases in the [test plan](modules/ram_sp/tests/README.md).
Normal cases use `MEM_AUTO`. No synthesis, physical resource mapping, timing,
implementation or board qualification was performed in that initial Generic run; Xilinx P2 results follow below.

### P2 Xilinx validation (2026-12-01)

| Check | Actual result |
| --- | --- |
| Xilinx normal tests | VCS 13/13; XSim 13/13 passed |
| Xilinx negative tests | VCS 19/19; XSim 19/19 passed |
| Generic regression | VCS 7 normal + 2 X + 19 negative; Verilator 7 normal + 16 negative passed |
| Slang and formatting | Design/normal-test lint passed for both backends, zero warnings; format-check passed |
| Vivado synthesis | 13 legal configurations passed; 5 static rejection cases passed; resource/timing reports reviewed |

The simulation total is 115 applicable runs. Original Xilinx `min_depth` and
`init_file` cases are classified as unsupported and verified by rejection tests;
they are not counted as normal passes. Mixed-mask tests now give 151 valid read
comparisons per Generic simulator and 6422 per Xilinx simulator. Generic RTL and
the public interface remain unchanged.

Tools: Vivado/XSim 2024.2 build 5239630, VCS W-2024.09-SP1_Full64,
Verilator 5.054, Bender 0.32.1, Slang 11.0.0+7ddf4059f and
Verible v0.0-4302-gc6b29d62. VCS/Slang/XSim consume the installed XPM sources;
Vivado uses its native XPM library. Select matching tools on PATH and optionally
set `XILINX_VIVADO` to their installation root.

```sh
make lint BACKEND=xilinx
make lint-test BACKEND=xilinx
make test BACKEND=xilinx SIM=vcs
make test BACKEND=xilinx SIM=xsim
make test-negative BACKEND=xilinx SIM=vcs
make test-negative BACKEND=xilinx SIM=xsim
make synth BACKEND=xilinx PART=xcku040-ffva1156-2-e CASE=all CLOCK_PERIOD=10
```

The wrapper accepts widths 1–4608, depths 2–2^20, at most 150994944 storage bits,
full-word/8-bit/9-bit lanes that divide the width, read latency 1/2, AUTO/BLOCK/
DISTRIBUTED and INIT_NONE/INIT_ZERO. This envelope is not exhaustive qualification:
only the explicit combinations in the [module test plan](modules/ram_sp/tests/README.md)
are tested. Unsupported static parameters are rejected before native elaboration;
Vivado synthesis rejection is also exercised. INIT_NONE permits native zero contents.
INIT_FILE remains rejected: a native short-file experiment continued with missing
words read as X, demonstrating that direct XPM loading does not enforce FTL's file contract.

On the stated UltraScale part, explicit BLOCK cases use BRAM, including native
latency-2 output registers; explicit DISTRIBUTED cases use LUTRAM with documented
synchronous-register overhead. The 10 ns OOC runs have WNS 6.583–7.376 ns,
TNS/THS zero, and no missing clocks, unconstrained endpoints, black boxes or critical
warnings. These are post-synthesis estimates, not routed timing or Fmax claims.
VCS host-kernel, XSim compiler-environment and Vivado OOC clock-location warnings
remain documented. No place-and-route or board qualification was executed.

Per-case evidence is under `build/test/ram_sp/` and
`build/synth/ram_sp/xilinx/xcku040-ffva1156-2-e/`; source selections, experiment logs,
result inventories and source hashes are under `build/p2/`. These ignored artifacts
must be retained separately. The P2 plan contains the full mapping, resource table,
warning review, risk resolutions and remaining work.

## Documentation

| Document | Contents |
| --- | --- |
| [Architecture](docs/architecture.md) | Design philosophy, scope, backend selection and architectural decisions |
| [Development conventions](docs/development/development.md) | Repository layout, common coding style, naming, tools and development workflow |
| [Verification and qualification](docs/verification.md) | Simulation tools, test organization, negative tests and hardware acceptance |
| [Memory specification](docs/memory.md) | Public RAM/ROM interfaces, timing, initialization, resource selection and collision contracts |
| [P2 Xilinx development plan](docs/ram-sp-xilinx-plan.md) | Single-port RAM vendor implementation, integration, verification, qualification and risk register |
| [P3 workflow consolidation specification](docs/p3-workflow-consolidation.md) | Workflow correctness, module documentation, common checks/test utilities, refactoring and skill refinement |

The documentation is intended for engineers and automated development agents alike. Agent-specific execution procedures are maintained separately in AGENTS.md and .agents/skills/ rather than embedded in the technical specifications.

## Development direction

The P2 implementation and local qualification establish a tested NONE/ZERO initialization scope. Remaining work includes validated INIT_FILE ingestion, additional device/configuration qualification and physical deployment checks. The next milestone is [P3 Workflow Consolidation](docs/p3-workflow-consolidation.md): consolidate the proven reference workflow, qualify common design/test checks (including native simulator severity behavior), improve module documentation and case organization, resolve workflow correctness issues, and rerun the P2 baseline before refining Agent skills. P3 does not expand the native memory support envelope. Use the [P2 risk register](docs/ram-sp-xilinx-plan.md) and actual flow evidence as the regression baseline.

FTL draws inspiration from [PULP tech_cells_generic](https://github.com/pulp-platform/tech_cells_generic), [OpenTitan hardware primitives](https://opentitan.org/book/hw/ip/prim/index.html) and native FPGA primitive libraries, while retaining its own public contracts and scope.
