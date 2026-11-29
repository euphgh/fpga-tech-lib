# FTL Development Conventions

Status: S01–S18, project naming and Q07.5 verification methodology agreed; Q07.6 development workflow remains open.

This document governs handwritten design and verification code in FTL (FPGA Technology Library). Read [architecture.md](architecture.md) for design philosophy and backend selection, and the applicable primitive specification for functional requirements. MUST denotes a requirement; SHOULD denotes a default that may be departed from for a documented technical reason. Generated and third-party code is not subject to formatting rules; retain required license and copyright notices.

## 1. Repository organization (S01–S03, S17–S18)

Organize by public primitive rather than backend. Keep each primitive's implementations, common functional tests and private physical constraints together. Maintain one root Bender package; do not create a separate package for each primitive.

```text
ftl/
  Bender.yml
  README.md
  AGENTS.md
  LICENSE
  docs/
    architecture.md
    development.md
    verification.md
    memory.md
  modules/
    ram_sp/
      design/
        generic/
          ftl_ram_sp.sv
        xilinx/
          ftl_ram_sp.sv
      tests/
        ftl_ram_sp_tb.sv
      constraints/          # only when needed
        xilinx/
    cdc_sync/
      design/
        generic/
          ftl_cdc_sync.sv
      tests/
        ftl_cdc_sync_tb.sv
  common/
    design/                 # shared types and internal helpers
      ftl_mem_pkg.sv
    tests/                  # shared verification helpers
  tests/
    integration/            # cross-primitive and build/override tests
  scripts/
  .github/
    workflows/
```

This is the intended layout, not a statement that these files already exist. Create directories as needed; do not create empty scaffolding. A primitive directory uses its public module name without the ftl_ prefix. Shared design code is limited to genuine internal reuse, not a general-purpose common-cell library. Private helpers belong to their owning primitive unless shared by multiple primitives. Platform-specific helpers must be selected with their owning backend, outside basename override groups unless they are intentional replacements.

Keep architecture decisions in architecture.md, development rules here, verification methodology in [verification.md](verification.md), and functional contracts in the relevant primitive specification (e.g. memory.md). AGENTS.md shall serve as a concise entry point linking these normative documents, not duplicate them. Its detailed workflow remains Q07.6.

## 2. Naming conventions (S04–S07, S09)

| Object | Rule | Example |
| --- | --- | --- |
| Project | FTL — FPGA Technology Library | FTL |
| Repository (agreed final name) | ftl | euphgh/ftl |
| Bender package | ftl | package.name: ftl |
| Public module | ftl_<category>_<function> | ftl_ram_sp |
| Internal module | ftl_<function>_<role> | ftl_ram_sp_lane |
| Package | ftl_<category>_pkg | ftl_mem_pkg |
| Interface, test top and shared verification unit | ftl_ prefix and meaningful role | ftl_ram_sp_tb |
| File | Same stem as declared unit | ftl_ram_sp.sv |
| Parameter/localparam | UPPER_SNAKE_CASE | DATA_WIDTH |
| Port/signal | lower_snake_case | rd_en |
| Typedef | lower_snake_case + _t | mem_addr_t |
| Enum type | lower_snake_case + _e | mem_resource_e |
| Enum literal | UPPER_SNAKE_CASE | MEM_BLOCK |
| Macro | FTL_ + UPPER_SNAKE_CASE | FTL_ASSERT |
| Instance | u_<function>[_<role>] | u_ram_buffer |
| Generate label | gen_<purpose> | gen_write_lane |
| Backend target | ftl_<backend> | ftl_generic, ftl_xilinx |
| Test target (initial convention) | ftl_test_<primitive> | ftl_test_ram_sp |

The GitHub repository rename is an administrative operation separate from these document changes. Use the agreed name in new project-facing documentation; the existing URL remains usable until the rename.

Names shall describe function and role. Avoid meaningless names, double underscores, unnecessary abbreviations and vendor names in public identifiers. All backend implementations of a public module MUST use identical module and file names; the directory and Bender target distinguish implementations. Private design units also use the FTL namespace to reduce collisions in downstream dependencies.

Use no direction suffix by default for ports; the input/output declaration expresses direction. Do not mix suffix conventions within an interface. Role prefixes group multi-port or multi-domain signals: a_/b_ for symmetric ports, wr_/rd_ for distinct write/read ports, src_/dst_ for clock domains. Use clk, rst_n (active-low reset), rst (active-high reset), and _q/_d for registered state and next state where useful. Use valid/ready rather than vld/rdy in interfaces that have those concepts. Protocol-standard field names may be preserved.

The memory public names are ftl_ram_sp, ftl_ram_sdp, ftl_ram_tdp, ftl_rom_sp, ftl_rom_dp and ftl_mem_pkg. CDC/reset/clock candidate names are listed in architecture.md; their final functional naming and signatures are resolved in Q06.

## 3. HDL units, language and formatting (S08–S12)

Handwritten HDL uses SystemVerilog. Distinguish synthesizable RTL, Generic behavioral reference models (which may be simulation-only), and verification code. Use .sv for modules, interfaces and packages; _pkg.sv for packages; _intf.sv for interfaces; .svh for included macros or class declarations when needed. Do not mix Verilog-2005 and SystemVerilog style profiles.

One declared design unit per file is mandatory (module, package or interface); verification units follow the same principle, with a package allowed to include separately maintained class headers when required. Match filename and unit name. Do not create toolbox files containing unrelated modules. Include only headers, never implementation .sv files. Use named package references or imports inside the consuming unit; avoid compilation-unit wildcard imports. Compile packages before consumers.

Formatting:
- Four spaces, no tabs, 100-column target (unbreakable strings/paths excepted), UTF-8, LF, one final newline, no trailing whitespace.
- One port, declaration or statement per line. Group related ports and separate declarations, logic and process blocks with blank lines; local alignment is permitted.
- Use begin/end for control-flow bodies, including single-statement branches; begin shares the control statement's line and end else begin shares a line.
- English // comments explain intent, assumptions, timing, bit mappings, physical constraints, X semantics and workarounds rather than restating syntax.
- Short file header (typically 5–8 lines) identifies purpose, implementation/backend and relevant specification. Retain legally required license/SPDX/copyright notices. Do not add author lists or modification history.
- No commented-out code. TODO/FIXME should identify an actionable issue and exit condition.

Code budgets are SHOULD guidelines, measured excluding comments and blank lines: leaf module 300 lines, integration module 150 lines, process 40 lines, function 30 lines, control nesting 3 levels, RTL loop nesting 2 levels. There is no fixed maximum number of processes. Prefer single responsibility and clear structure over artificial wrapper layers or splitting native primitive mappings merely to meet a line count. Explain substantial exceptions in review.

## 4. RTL coding rules (S08, S12–S13)

### 4.1 Types and interfaces

Use four-state logic for runtime hardware signals and explicitly sized four-state state enums. Do not inadvertently collapse X into two-state runtime signals. Explicit net types (e.g. wire) are permitted when required by net semantics or native connections. Use int unsigned for static numeric parameters and bit for static Boolean parameters; these are elaboration configuration, not runtime hardware state. Explicitly declare configuration enum base types.

Use ANSI ports, explicit types and widths, packed vectors and ordinary module ports. Public interfaces shall not require vendor types, attributes, complex type parameters or SystemVerilog interface ports. Internal unpacked arrays are appropriate for memory models. Use typed parameter declarations and localparam for derived values; derive widths with $clog2/$bits and guard invalid configurations against malformed ranges or division by zero.

### 4.2 Processes and expressions

- Default to always_ff for sequential state and always_comb for combinational logic; use nonblocking assignments for sequential state and blocking assignments for combinational logic.
- Plain edge-triggered always is permitted for documented memory inference/modeling patterns (notably dual-port RAM with multiple writing processes). Do not force always_ff where its single-writer restrictions are incompatible with the model.
- always_latch is permitted only for an explicitly justified primitive such as a latch-based Generic clock gate.
- initial is permitted for memory initialization, static diagnostics and behavior models; no arbitrary runtime state initialization in synthesizable design outside a specified supported hardware contract.
- No implicit nets, accidental multiple drivers, unintended latches, casex, full_case/parallel_case pragmas or design-side hierarchical signal access. Explicit multi-port memory model exceptions must follow the primitive specification.
- Combinational paths assign all outputs; case statements have an appropriate default. Use unique/priority or wildcard cases only with explicit justified semantics.
- Fixed-bound RTL loops describe parallel hardware or static elaboration, not execution across cycles. No unbounded runtime software loops in synthesizable RTL.
- Explicit width/sign conversions; no implicit truncation or accidental sign extension. Use sized constants or context fills ('0, '1, 'x); ordinary mathematical literals are not magic numbers. Name constants with independent architectural meaning.
- Use ==/!= for ordinary RTL equality; four-state checks (===, !==, $isunknown) are permitted in verification and diagnostic model code.
- No delay, force/release, fork/join or other simulation-only constructs in synthesizable paths. Behavioral models may use simulation constructs only when required by their specification, not to invent hardware timing.

### 4.3 Instantiation and parameters

Use named parameter and explicit named port connections; no positional mappings, .* or defparam. List unused outputs explicitly with (). Simple enable/mask expressions at native primitive ports are acceptable; use named intermediate signals for nontrivial transforms or width/sign conversions. Name all generate blocks consistently. Access other modules only through explicit interfaces.

Validate every static public parameter and supported parameter combination. Reject invalid values and unsupported backend configurations early. A simulation initial/$fatal check is not proof of synthesis rejection; the supported build/qualification flow must reliably detect invalid instantiated configurations. Do not silently round, substitute or emulate unsupported requirements. Exact static checking mechanisms are pending Q07.6.

## 5. Platform boundaries (S14–S16)

| Code category | Boundary |
| --- | --- |
| Shared design | No vendor libraries, types, primitives or attributes |
| Generic implementation | No vendor dependencies; complete functional reference contract; may expose diagnostic X |
| Vendor implementation | Native primitives, macros, inference templates, attributes and constraints of its selected platform are allowed |
| Verification | Shared functional tests are vendor-independent; backend-specific qualification may use corresponding vendor tooling |

Backend selection is exclusively through Bender source groups and native override_files, not vendor conditional macros inside public modules. See architecture.md for source isolation and target exclusivity. Tool/flow macros may gate diagnostics but must not change defined behavior. Generic synthesizability is desirable where practical but not assumed to confer deployment qualification. Do not impose REMUS-specific checkpoint, scan or legacy Verilog-2001 interface requirements on this standalone library.

Vendor implementations preserve all public signatures and defined behavior. Native behavior outside the public contract need not match Generic X diagnostics. Preserve physical requirements and fail explicitly for unsupported configurations; do not add feature emulation just to reproduce a nonessential vendor behavior.

Do not expose public TECH_* or FTL_* attribute abstraction macros in the initial scope. A backend owns its own native attributes and constraints. Revisit public attribute abstraction only for a demonstrated frontend requirement.

## 6. Verification organization (S17; Q07.5 resolved)

The normative methodology, tool matrix, test categories, parameter cases, diagnostics, synthesis checks and acceptance criteria are defined in [verification.md](verification.md).

Every public primitive owns its test plan and reusable contract-driven SystemVerilog tests. Organize applicable test sources under tests/normal/, tests/xprop/, tests/negative/ and tests/synthesis/<backend>/. Share the normal testbench across backends of the same primitive; do not force reuse across different primitives. Keep common test utilities under common/tests/ and cross-primitive or source-selection tests under tests/integration/. Create subdirectories only when needed.

Generic normal tests require VCS and Verilator; Xilinx normal tests require VCS and Vivado Simulator. Apply four-state X checks and negative tests according to documented tool capabilities. Vendor hardware implementations and deployment-intended inherited implementations require synthesis, actual resource inspection and post-synthesis timing review. Formal and coverage metrics are deferred.

Test runner commands, case-list format, diagnostic naming details, CI scheduling and artifact management remain Q07.6.

## 7. Build, CI and contribution workflow (Q07.6 open)

Use one root Bender.yml and the current Bender release supporting native override_files. Backend names are ftl_generic, ftl_xilinx and future ftl_<vendor>; Generic is default. Explicit test targets are orthogonal to backend/tool targets. The architecture requires verification of source-list completeness, exclusive backend selection, override isolation, interface agreement and per-instance qualification.

The exact toolchain, version pinning policy, commands, CI jobs, formatting/lint enforcement, commit/review process and AGENTS.md content remain open. Do not treat illustrative commands or directory examples as implemented infrastructure.

## 8. Decision record

| Decision | Agreed baseline |
| --- | --- |
| S01–S03 | Primitive-centric modules/design/tests; centralized shared infrastructure; one root Bender package. |
| S04–S07 | FTL namespace; RAM/ROM names as above; no required direction suffix; role prefixes. |
| S08–S12 | SystemVerilog, one unit per file, agreed formatting and recommended budgets; justified native modeling exceptions. |
| S13–S16 | Explicit parameter validation, platform isolation, no public attribute macros initially, Bender-only backend selection. |
| S17–S18 | Shared contract tests plus backend qualification; independent development document and AGENTS.md index. |
| Q07.7 | FTL — FPGA Technology Library; repository and Bender package name ftl; ftl_ / FTL_ identifiers. |

Q07.1–Q07.5 and Q07.7 are resolved. Q07.6 remains open. No RTL, tests, Bender manifest or CI implementation is implied by these conventions.

## References

Adapted selectively from [HDL coding, naming and structure](https://github.com/euphgh/slang/blob/master/docs/hdl/hdl-style.md) and [HDL portability and platform boundaries](https://github.com/euphgh/slang/blob/master/docs/hdl/hdl-portability.md). The FTL architecture and primitive specifications take precedence over REMUS-specific rules in those references.
