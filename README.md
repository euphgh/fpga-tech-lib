# FTL — FPGA Technology Library

FTL is a lightweight, FPGA-first library of technology-dependent SystemVerilog primitives with portable public interfaces and replaceable platform implementations.

It isolates technology-specific hardware resources and physical implementation details from application RTL, while encouraging clean, portable frontend design. FTL is not a general-purpose common-cell library or a one-to-one replacement for vendor IP libraries.

## Project status

FTL is in the specification and initial development stage. The architecture, memory contracts, development conventions and verification methodology are documented. The first Generic implementation of ftl_ram_sp, shared memory package, local Make/Bender flow and initial testbenches are available for local validation. No simulation, lint, synthesis or platform qualification results have yet been established; this is not a usable release. Xilinx implementation remains pending.

The agreed project and Bender package name is `ftl`. The GitHub repository currently retains its original name, `fpga-tech-lib`, pending a separate rename.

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
| RAM | `ftl_ram_sp` | Single-port RAM |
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

The default backend is Generic. The intended explicit targets are `ftl_generic` and `ftl_xilinx`, with additional platform targets introduced as needed. Select at most one backend target; independent test and EDA-tool targets may be combined with it. Unsupported configurations must not trigger dynamic fallback. Generic simulation support does not automatically establish FPGA deployment support.

The initial Bender manifest selects the Generic single-port RAM. Explicit Xilinx selection is not implemented or supported yet. A consumer will eventually select the backend without changing its primitive instantiations. See [architecture](docs/architecture.md) for the source-selection contract and limitations of basename overrides.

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

Use CASE to select an individual case (for example, CASE=latency_2 with the normal test). See the [single-port RAM test plan](modules/ram_sp/tests/README.md) for the case inventory and expected outcomes. Results and tool records are written under build/. These initial commands are unvalidated and may need local tool-specific adjustments. The Generic RAM is a functional reference model, not a qualified synthesis implementation.

## Documentation

| Document | Contents |
| --- | --- |
| [Architecture](docs/architecture.md) | Design philosophy, scope, backend selection and architectural decisions |
| [Development conventions](docs/development.md) | Repository layout, naming, RTL coding, tools and development workflow |
| [Verification and qualification](docs/verification.md) | Simulation tools, test organization, negative tests and hardware acceptance |
| [Memory specification](docs/memory.md) | Public RAM/ROM interfaces, timing, initialization, resource selection and collision contracts |

The documentation is intended for engineers and automated development agents alike. Agent-specific execution procedures are maintained separately in AGENTS.md and .agents/skills/ rather than embedded in the technical specifications.

## Development direction

The next milestone is local validation and refinement of the initial `ftl_ram_sp` Generic implementation, followed by Xilinx implementation, shared tests and synthesis qualification. The actual workflow will inform further development of the remaining primitives and reusable development skills.

FTL draws inspiration from [PULP tech_cells_generic](https://github.com/pulp-platform/tech_cells_generic), [OpenTitan hardware primitives](https://opentitan.org/book/hw/ip/prim/index.html) and native FPGA primitive libraries, while retaining its own public contracts and scope.
