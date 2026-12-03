# FTL Development Conventions

Status: Q07 development conventions agreed; implementation and deferred infrastructure remain pending.

This document governs handwritten design and verification code in FTL (FPGA Technology Library). Read [architecture.md](architecture.md) for design philosophy and backend selection, and the applicable primitive specification for functional requirements. MUST denotes a requirement; SHOULD denotes a default that may be departed from for a documented technical reason. Generated and third-party code is not subject to formatting rules; retain required license and copyright notices.

## 1. Repository organization (S01–S03, S17–S18)

Organize by public primitive rather than backend. Keep each primitive's implementations, common functional tests and private physical constraints together. Maintain one root Bender package; do not create a separate package for each primitive.

```text
ftl/
  Bender.yml
  Makefile
  .editorconfig
  .gitignore
  README.md
  AGENTS.md
  .agents/
    skills/
      design/SKILL.md
      verification/SKILL.md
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
    integration/            # cross-primitive tests; build/override tests deferred
  scripts/
  build/                    # generated, ignored by Git
  .github/
    workflows/              # future CI
```

This is the intended layout, not a statement that these files already exist. Create directories as needed; do not create empty scaffolding. A primitive directory uses its public module name without the ftl_ prefix. Shared design code is limited to genuine internal reuse, not a general-purpose common-cell library. Private helpers belong to their owning primitive unless shared by multiple primitives. Platform-specific helpers must be selected with their owning backend, outside basename override groups unless they are intentional replacements.

Keep architecture decisions in architecture.md, development rules here, verification methodology in [verification.md](verification.md), and functional contracts in the relevant primitive specification (e.g. memory.md). AGENTS.md shall serve as a concise entry point linking these normative documents, not duplicate them. The Agent workflow is described in section 7.6; the entry point and skills will be authored separately.

Every public primitive shall provide a module-local README describing its public parameters, ports, timing/behavior, backend limitations and usage examples, with links to the normative specification and verification record. Add concise English comments to public parameters, derived widths and ports in each backend declaration; keep the declarations consistent.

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

Validate every static public parameter and supported parameter combination. Reject invalid values and unsupported backend configurations early. A simulation initial/$fatal check is not proof of synthesis rejection; the supported build/qualification flow must reliably detect invalid instantiated configurations. Do not silently round, substitute or emulate unsupported requirements. Select reliable checks for each primitive and tool during implementation, following verification.md; no general-purpose static validation framework is required.

Use the shared checks in common/design/ftl_assert.svh rather than repeating raw fatal checks in ordinary primitive code. Express independent static constraints with separate FTL_PARAM_CHECK instances, each with a stable diagnostic ID. Where invalid configurations must prevent elaboration of arrays or native IP, define named validity predicates and reuse them for the checks and the structural generate guard. Do not encode diagnostic selection in a long conditional string expression. Multiple independently invalid parameters need not report diagnostics in a deterministic order.

By naming convention, FTL_*_CHECK macros are mandatory and FTL_ASSERT* macros may be disabled by FTL_ASSERTION_DISABLE. Distinguish optional runtime assertions (FTL_ASSERT, FTL_ASSERT_PROC and FTL_ASSERT_COMB) from required legality checks. Required procedural checks such as strict initialization file validation use FTL_PROC_CHECK and must remain active under FTL_ASSERTION_DISABLE; static checks use FTL_PARAM_CHECK. The caller owns synthesis exclusion for simulation-only procedural checks. Preserve diagnostic IDs and rejection behavior during refactoring.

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

The build and artifact policy is defined below. Concrete case-list formats, diagnostic naming details and execution scripts evolve with the reference implementation.

## 7. Development workflow

Keep development infrastructure minimal and driven by real engineering needs. Prefer mature tools and small glue scripts over custom build, validation or scheduling frameworks. A required contract is not necessarily a requirement to automate its enforcement immediately.

### 7.1 Build system and scripting

Use one root GNU Makefile as the common development entry point, and one root Bender.yml as the authoritative HDL dependency, source selection and compilation-order description. Use a current Bender release supporting native override_files. Generic is the default backend; explicit backend and test targets are independent. Make and EDA scripts shall consume Bender-resolved sources, not maintain parallel RTL file lists or reimplement target resolution.

| Tool | Responsibility |
| --- | --- |
| GNU Make | User-facing goals, configuration variables and task/build dependencies |
| Bender | HDL dependencies, compilation order, source lists and backend selection |
| Bash / Shell | Tool invocation, environment checks, parameter substitution, simple arithmetic, loops, conditionals and exit status/log handling |
| Python | Complex text/report parsing, structured data processing and result aggregation |
| Tcl | Vivado and other EDA-tool-native operations, constraints, netlist queries and reports |

Use shell recipes for short commands and standalone Bash scripts when reuse or complexity warrants them. Do not introduce Python merely to wrap commands in subprocess calls when shell can express the flow clearly. Python may invoke tools when genuinely necessary for a data-processing task. Quote variables, propagate failures, handle pipeline exit status and explicitly handle expected failures rather than ignoring errors. Use Tcl for operations that require the EDA tool's internal object model. Do not develop a general parameter sweep engine or simulator framework in FTL.

The root Makefile should provide a small, consistent set of goals for help, lint, format, format-check, test, test-xprop, test-negative, synth and clean. Example intended usage (not implemented commands):

```sh
make help
make lint BACKEND=generic
make format-check
make test MODULE=ram_sp BACKEND=generic SIM=vcs
make test MODULE=ram_sp BACKEND=generic SIM=verilator
make test-xprop MODULE=ram_sp
make test-negative MODULE=ram_sp CASE=invalid_depth
make synth MODULE=ram_sp BACKEND=xilinx PART=<device>
```

Use a single BACKEND selection (default generic), explicit MODULE for module-specific goals, SIM (default vcs where appropriate), CASE for a selected case or applicable default case set, and a specified or preconfigured PART for synthesis. Do not silently switch simulators or ignore missing tools. X-specific tests require a suitable four-state simulator. Exact goal names, case-list formats and tool options may evolve during implementation. Keep Make includes and scripts simple; split only when useful.

Place generated sources lists, simulator work directories, executables, waveforms, logs, reports and checkpoints under build/, ignored by Git. Isolate independent runs by module/backend/tool/category/case and configuration as needed to avoid overwrites and allow reproduction. Preserve qualification evidence according to verification.md; ignored artifacts do not remove the obligation to retain or record evidence. Clean targets must not remove handwritten sources or unrelated files.

### 7.2 Static analysis and formatting

Slang is the only dedicated HDL lint tool in the initial scope. Use Bender-resolved source lists and appropriate library definitions for the chosen backend. Do not globally ignore unresolved modules to manufacture a passing lint result. Distinguish synthesizable RTL, behavioral reference models and testbench code; intentional negative cases must not be treated as ordinary legal elaborations.

Resolve errors and review meaningful warnings. Narrow, technically justified waivers are permitted for documented modeling or inference patterns; do not suppress actual contract violations. VCS, Verilator and Vivado diagnostics during their normal simulation/synthesis flows still require review, but there is no separate Verilator lint or Verible lint flow.

Use verible-verilog-format for handwritten SystemVerilog, with four-space indentation and a 100-column target as defined in section 3. Maintain common formatter options and .editorconfig settings (UTF-8, LF, final newline, no trailing whitespace). Provide a mutating format goal and a read-only format-check goal that fails on differences. Exclude third-party, vendor-generated and other generated code. Where formatting conflicts with legal native inference or required structure, preserve correctness and use narrowly scoped, justified exceptions. Do not build a custom formatter; engineers review naming and style rules not covered by formatting.

The shared formatter flag file is `.verible-format`; both Make targets load it with
`--flagfile`. Direct editor/tool invocations should load the same file. It sets
four-space indentation and continuation indentation, a 100-column target, and
`--failsafe_success=false` so parser/formatter failures are not reported as success.

With Verible v0.0-4302-gc6b29d62, alignment `preserve` options do not preserve
separate `timeunit`/`timeprecision` lines or enforce one task/function formal
argument per line. Use narrow native `// verilog_format: off` / `on` regions with
an explanatory comment around these declarations or the subroutine header only;
keep the body formatted. Current exceptions cover four testbench time declarations
and two task headers. Module parameters and ports remain formatted normally.
These exceptions preserve manually written layout, not automatic enforcement for
new code. Do not add a custom postprocessor. Revisit the exceptions when the
formatter supports the required layout. See the
[Verible formatting controls](https://github.com/chipsalliance/verible/blob/c6b29d62/verible/verilog/tools/formatter/README.md#disabling-formatting).

### 7.3 Manual interface and backend checks

Public module names, parameter and localparam declarations, defaults, types, port names, directions, width expressions and declaration order must remain consistent across implementations. The primitive specification is authoritative. Engineers compare vendor declarations against the Generic implementation and specification, update all existing implementations and documentation together on interface changes, and compile the shared testbench against applicable backends.

Automatic interface extraction, signature comparison and interface consistency tools are deferred to low priority. Do not introduce a separate interface DSL, header generator or include-based module declaration generation in the initial scope.

Backend selection must obey the mutually exclusive backend-target contract in architecture.md: never combine ftl_generic with a vendor backend or multiple vendor backend targets. Test targets may be combined with one backend. Document this requirement; a dedicated target exclusivity checker is not required. The Makefile takes a single backend selection, not arbitrary combinations.

Engineers inspect actual Bender source lists and use compilation/simulation to check that selected sources are appropriate, that each primitive has one implementation, and that intended replacements leave other Generic and shared sources intact. Validate native same-package override behavior once when establishing the first Bender manifest. Maintain library-specific basenames, one unit per file and intentional replacement groups. Be aware of potential cross-package basename collisions in consumer dependency graphs.

Automated backend validation, dependency isolation checks, basename collision detection and dedicated Bender integration fixtures are deferred, low-priority tasks. Do not create these tools or fixtures before a demonstrated need. Manual inspection and documented usage constraints remain the initial approach; known conflicts must be resolved rather than ignored. These deferrals do not relax primitive functional, synthesis or physical qualification requirements.

### 7.4 Tool environment and CI

Engineers install and configure their own local toolchains. There is no mandatory repository-managed installation or globally fixed EDA version. Use a Bender release with the required native override capability. Record actual versions (and revision when relevant), device part, vendor library configuration and applicable parameters in validation logs or qualification records. Record the versions actually used, not just recommended versions. Qualification on one tool/device configuration does not establish qualification on another.

CI implementation is low priority and not an initial development gate. A future hosted GitHub CI environment is assumed not to have licensed VCS or Xilinx/Vivado toolchains. Limit it to available open-source checks, such as Slang lint, Verible format checks, Bender source resolution and Generic Verilator simulation. Verilator is used for simulation, not a dedicated lint flow. CI does not replace required local VCS, XSim, synthesis or applicable implementation checks. Do not report unexecuted commercial-tool tests as passed. Exact CI jobs and scheduling can be decided when CI is implemented.

### 7.5 Git and collaboration

No project-specific mandatory commit-message format, commit granularity, branch naming, PR template or review workflow is imposed. Engineers choose their own Git and review practices. Technical contracts, code conventions and verification acceptance requirements still apply; freedom in collaboration style is not a waiver of those requirements.

### 7.6 Documentation and Agent workflow

README.md and docs/ are human-readable project documentation that engineers and Agents share. They establish the project purpose, architecture, interfaces, design rationale and verification requirements. AGENTS.md is a concise Agent entry point: introduce FTL, identify the relevant README and specifications, and direct Agents to the appropriate skill. Avoid duplicating normative documentation or turning it into an Agent-only instruction manual.

Maintain two repository-local Agent skills under .agents/skills/:

| Skill | Responsibility |
| --- | --- |
| design/SKILL.md | Read the contract, plan implementation, implement RTL, update source lists as needed, lint and report limitations |
| verification/SKILL.md | Derive tests from the contract, implement and run applicable tests, inspect synthesis/physical evidence and report qualification status |

Skills describe execution steps, not new technical contracts. Design work must not silently alter the public contract to accommodate an unsupported backend. Verification must derive expected behavior from the specification, not the implementation; do not weaken tests or modify DUT behavior without authorization to hide defects. Report unavailable tools, skipped checks and unsupported configurations accurately.

Develop skills iteratively. Start with a short AGENTS.md and minimal design/verification skills after the human-readable documentation is established. Then build a real reference primitive and its Generic tests, implement its Xilinx override and qualification flow, and refine the skills using actual commands, results and lessons learned. Single-port RAM (ftl_ram_sp) is the recommended first reference because memory.md already specifies its contract and it exercises the main workflows. Expand to other primitives once the basic workflow is validated. Do not document hypothetical commands as proven infrastructure. Add skill references, scripts or assets only when needed; share ordinary build scripts with engineers through the root Makefile and scripts/.

The Agent entry point and skill files are separate implementation deliverables. This document does not itself create them.

## 8. Decision record

| Decision | Agreed baseline |
| --- | --- |
| S01–S03 | Primitive-centric modules/design/tests; centralized shared infrastructure; one root Bender package. |
| S04–S07 | FTL namespace; RAM/ROM names as above; no required direction suffix; role prefixes. |
| S08–S12 | SystemVerilog, one unit per file, agreed formatting and recommended budgets; justified native modeling exceptions. |
| S13–S16 | Explicit parameter validation, platform isolation, no public attribute macros initially, Bender-only backend selection. |
| S17–S18 | Shared contract tests plus backend qualification; independent development document and AGENTS.md index. |
| Q07.7 | FTL — FPGA Technology Library; repository and Bender package name ftl; ftl_ / FTL_ identifiers. |

Q07.1–Q07.7 are resolved at the policy level. Q07.6.1–Q07.6.8 are consolidated in section 7: W01–W05 (build and scripting), W06–W13 (lint and formatting), W14–W20 (manual checks and deferred automation), W21–W24 (CI and tool records), W25–W26 (collaboration), and W27–W32 (Agent workflow). The initial implementation, concrete commands, CI and deferred automated checks remain development work. No RTL, tests, Bender manifest or CI implementation is implied by these conventions.

## References

Adapted selectively from [HDL coding, naming and structure](https://github.com/euphgh/slang/blob/master/docs/hdl/hdl-style.md) and [HDL portability and platform boundaries](https://github.com/euphgh/slang/blob/master/docs/hdl/hdl-portability.md). The FTL architecture and primitive specifications take precedence over REMUS-specific rules in those references.
