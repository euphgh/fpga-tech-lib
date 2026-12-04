# FTL — FPGA Technology Library Architecture

Status: agreed architectural baseline; memory contract specified, other primitive details and backend qualification remain open.
Date: 2026-11-28

## 1. Purpose and scope

FTL (FPGA Technology Library) is an independent, FPGA-first SystemVerilog technology-dependent primitive library managed with Bender. It isolates application RTL from vendor-specific primitives, macros, synthesis attributes and physical implementation requirements. It is not a general-purpose RTL component library or a complete portable replica of XPM.

A primitive qualifies when its implementation needs dedicated hardware resources, technology-specific physical guarantees, synthesis attributes or constraints, or a vendor-specific interface that cannot reliably be replaced by ordinary portable RTL. Keep the technology layer thin, with single-purpose interfaces. Build higher-level protocols from these primitives in application RTL or common-cell libraries.

Non-goals for the initial release:

- Technology-independent arbiters, counters, stream pipelines and ordinary logic gates.
- Pulse/handshake CDC protocols, asynchronous FIFO and other composite components, unless a later use case establishes a distinct technology-dependent requirement.
- Complete ASIC compatibility, PULP API compatibility, or coverage of every FPGA vendor.
- Exposing all vendor-specific IP parameters through the public interface.
- PLL/MMCM, SERDES, DDR I/O, DSP and other advanced resources until their abstraction is justified.

The project can coexist with PULP common_cells and tech_cells_generic. Any compatibility layer is optional and must avoid duplicate module definitions. Reused external code must retain applicable license and copyright notices.

## Design philosophy

The library is both a convenience layer for native hardware resources and a disciplined frontend design model. Public interfaces shall guide callers toward clean, portable RTL, not expose every feature that vendors happen to provide. Abstraction starts from real design needs and native device capabilities.

| Principle | Requirement |
| --- | --- |
| Use-case driven abstraction | Derive interfaces from genuine frontend design requirements, not the union of vendor IP parameter lists. A vendor feature alone is insufficient justification for a public parameter. |
| Minimum necessary contract | Specify required observable behavior precisely, and leave unnecessary behavior unspecified. Callers must not depend on unspecified behavior. |
| Native capability first | Prefer native primitives, macros and qualified inference. Permit resource composition, but generally exclude feature emulation. |
| Fail fast | Reject unsupported configurations explicitly. Never silently relax a functional, timing, resource or physical requirement. If a parameter repeatedly causes incompatibility, reconsider its inclusion or semantics rather than add hidden fallback. |
| Portability by construction | Use public interfaces and validity rules that discourage technology-specific dependencies, not merely backend adapters that reproduce every possible behavior. |
| Explicit escape hatch | Users needing specialized features may directly instantiate platform-specific primitives or IP; the library need not abstract them all. |

Resource composition includes width/depth expansion, padding, address decoding, enable translation and necessary selection logic. Feature emulation includes read-modify-write, unnecessary bypass logic, arbitrary external pipelines and multi-cycle access used to simulate unsupported native capabilities. Do not introduce such logic merely to support an overly broad public API. Higher-level functionality belongs in application RTL or common components.

Generic simulation should expose unspecified behavior where practical (for example, X on invalid memory read response slots), so accidental caller dependencies become visible. This diagnostic policy does not require physical hardware to reproduce unknown values. The public specification remains authoritative, and verification shall compare only defined behavior.

Explicit backend inheritance is not a license to retry unsupported parameters against another backend. Resolve a qualified implementation deterministically; if the requested configuration is unsupported, diagnose it rather than silently replace it. An AUTO resource selection delegates the choice among eligible implementations, not permission to weaken the contract.

## 2. Initial primitive inventory

Memory module names follow the agreed development conventions. CDC, reset and clock names and detailed contracts remain candidates pending Q06. P0 is the initial target inventory; P1 is deferred.

| Category | Candidate module | Function | Priority | Xilinx implementation candidate |
| --- | --- | --- | --- | --- |
| CDC | ftl_cdc_sync | Single-bit level synchronizer | P0 | XPM_CDC_SINGLE |
| Reset | ftl_rst_sync | Asynchronous assertion, synchronous deassertion | P0 | XPM_CDC_ASYNC_RST |
| Memory | ftl_ram_sp | Single-port RAM | P0 | XPM_MEMORY_SPRAM |
| Memory | ftl_ram_sdp | Simple dual-port RAM | P0 | XPM_MEMORY_SDPRAM |
| Memory | ftl_ram_tdp | True dual-port RAM | P0 | XPM_MEMORY_TDPRAM |
| Memory | ftl_rom_sp | Single-port ROM | P0 | XPM_MEMORY_SPROM |
| Memory | ftl_rom_dp | Dual-port ROM | P0 | XPM_MEMORY_DPROM |
| Clock | ftl_clk_buf | Dedicated clock buffering | P0 | BUFG or equivalent |
| Clock | ftl_clk_gate | Functional clock gating | P0 | BUFGCE or equivalent |
| Clock | ftl_clk_mux2 | Static or controlled clock selection | P0 | BUFGMUX or equivalent |
| Clock | ftl_clk_inv | Clock inversion | P1 | Device-specific or RTL |
| Clock | ftl_clk_and2 / ftl_clk_or2 / ftl_clk_xor2 | Clock logic | P1 | Device-specific, if safe |
| Clock | ftl_clk_mux2_glitchfree | Dynamic glitch-free switching | P1 | BUFGCTRL or equivalent |
| Clock | ftl_clk_div | Clock division | P1 | BUFGCE_DIV or equivalent |

### 2.1 CDC and reset

The initial CDC primitive is a destination-domain synchronizer for a single stable level. Proposed interface: destination clock, input bit, output bit and configurable synchronizer stages. Source-domain input registering belongs to the caller; the XPM implementation can set SRC_INPUT_REG to zero. A reset-free CDC interface is preferred but not yet frozen. Initialization, minimum/maximum stage counts, source stability and sampling assumptions must be specified.

Reset synchronization is a separate public primitive even if the generic implementations share a flip-flop chain. The proposed interface is destination clock, active-low asynchronous reset input, active-low synchronized reset output and stage count. It must assert without a running clock and release only in relation to destination clock edges. Reset polarity, initialization, minimum input pulse width, and exact release latency under valid input assumptions need a specification. Do not promise deterministic sampling at an asynchronous transition near a clock edge. Synchronous assertion/release is deferred unless it requires a distinct technology contract.

### 2.2 Memory abstraction

See [Memory Primitive Specification](memory.md) for the agreed interface and behavioral contracts, public signatures, Generic X exposure, resource requirements, validation and M01–M20 decisions.

| Public architecture | Port A | Port B |
| --- | --- | --- |
| SPRAM | Read/write | — |
| SDPRAM | Write | Read |
| TDPRAM | Read/write | Read/write |
| SPROM | Read | — |
| DPROM | Read | Read |

Classify memories by logical port structure and access semantics, independently of physical storage resources. The initial scope is synchronous reads with latency 1 or 2, symmetric widths, vector write enables, explicit initialization, and common or independent clocks where applicable. No standalone asynchronous-read LUTRAM or DPDISTRAM interface is provided. A backend may use LUTRAM internally if it satisfies the complete synchronous contract and implementation constraints.

No public WRITE_MODE, runtime reset, REGCE or response-valid port is provided. Only accepted legal read response slots have guaranteed data; write and idle response slots are unspecified. The caller tracks read validity. Generic four-state simulation shall support diagnostic X exposure, enabled by default, without poisoning pending valid reads. Native RDW behavior is a backend detail. Callers avoid same-address cross-port collisions involving writes.

RESOURCE has exactly three public categories: MEM_AUTO, MEM_BLOCK and MEM_DISTRIBUTED. Explicit categories are requirements, not preferences. AUTO selects among eligible implementations. Unsupported configurations must fail; no silent resource substitution or feature emulation. Backend-specific mapping capabilities require qualification.

### 2.3 Clock cells

Clock gates are functional, not power-optimization hints: never silently bypass gating or change the number of passed clock edges. Specify enable timing, stopped output level, startup state and permissible transitions. Generic latch-and-AND behavior is only a functional model until implementation is qualified.

Distinguish controlled/static clock selection from dynamic glitch-free switching. The former does not promise glitch freedom under arbitrary select transitions; the latter requires explicit switching assumptions (including clock availability) and guarantees. Clock logic gates do not automatically guarantee glitch-free output or dedicated routing. Unsupported mappings must fail rather than silently use unsafe fabric logic.

## 3. Backend architecture

The Generic backend provides a complete functional reference implementation of every public primitive. A platform backend implements only the primitives requiring a platform-specific implementation and inherits the remaining Generic RTL. The public specification, module name and interface are identical across implementations.

```text
Application RTL
    |
Public primitive contract
    |
Bender target selection and override_files
    |
Complete Generic source set + selected platform overrides
    |
Exactly one implementation per public primitive
```

Generic and Xilinx are the initial development targets. Other vendors and device families may be added incrementally; no support is implied by their names or by the availability of Generic RTL.

### 3.1 Static implementation inheritance (Q04)

Implementation inheritance is a deterministic source-selection operation, not a runtime or parameter-dependent fallback mechanism.

- Generic defines every public primitive.
- A platform declares only its replacement RTL files; unoverridden Generic files remain selected.
- Each public primitive resolves to exactly one implementation in a build. An override must preserve the public interface and contract.
- A missing platform-specific implementation does not prevent simulation using the inherited Generic model, but it does not imply synthesis or deployment support.
- Once an implementation has been selected, unsupported parameters, resource requirements, synthesis failures or physical constraints shall result in explicit errors. Never retry with another implementation or silently substitute resources.
- Qualification applies to the instantiated primitive, selected implementation, device family, tool version and parameter combination, rather than requiring every primitive in a partially implemented backend to be deployable before any can be used.

Distinguish functional simulation, synthesis acceptance and hardware deployment qualification. Generic models may be simulation-only; synthesizability alone is not evidence of safe deployment. For example, a Generic clock gate may be suitable for functional simulation but not safe for FPGA clock routing. A Generic RAM must not claim physical RESOURCE compliance without the applicable deployment checks.

Backend documentation shall record selected/inherited implementations and their qualification status. A machine-readable capability manifest is not required initially. Unsupported instantiated primitives must fail at the earliest reliable build, elaboration, synthesis or qualification stage. The exact enforcement mechanism is tool-dependent; a simulation-only fatal diagnostic is not sufficient evidence of synthesis rejection.

### 3.2 Bender native source overrides (Q05)

Use the current Bender release with native `override_files: true` support. Compatibility with older versions lacking this feature is not a requirement. Engineers install Bender locally and record the actual tested version in validation evidence; see [development/development.md](development/development.md).

The unconditional source set contains shared packages and all Generic primitive RTL. Each vendor target adds an override source group containing only that platform's implemented replacements. Use Bender's native same-basename replacement mechanism rather than duplicate full source lists, growing per-cell exclusion expressions, generated wrappers, or a custom backend resolver.

Illustrative Bender.yml (not yet an implemented or tested manifest):

```yaml
package:
  name: ftl

sources:
  - common/design/ftl_mem_pkg.sv

  # Complete Generic baseline (abridged example).
  - files:
      - modules/cdc_sync/design/generic/ftl_cdc_sync.sv
      - modules/rst_sync/design/generic/ftl_rst_sync.sv
      - modules/ram_sp/design/generic/ftl_ram_sp.sv
      - modules/clk_gate/design/generic/ftl_clk_gate.sv

  # Partial Xilinx implementation.
  - target: ftl_xilinx
    override_files: true
    files:
      - modules/cdc_sync/design/xilinx/ftl_cdc_sync.sv
      - modules/rst_sync/design/xilinx/ftl_rst_sync.sv
```

In this example the Generic selection contains all four example modules. The Xilinx selection is expected to replace the CDC and reset files while retaining Generic SPRAM and clock gate files. Validate actual same-package override behavior using the current Bender release before accepting the manifest; the example is not evidence that this behavior has already been tested.

### 3.3 Target selection

Backend targets use a library-specific namespace, independent of EDA tool and build-flow targets. The agreed target namespace is ftl_:

| Backend selection | Effective source set |
| --- | --- |
| No backend target | Generic |
| ftl_generic | Generic |
| ftl_xilinx | Generic plus Xilinx overrides |
| ftl_altera (future) | Generic plus Altera overrides |
| Multiple backend targets | Invalid |

An explicit Generic target is equivalent to the default, but must not be combined with a vendor target. Vendor targets are mutually exclusive. Bender targets are additive flags, so exclusivity is a documented consumer requirement rather than a guarantee of the YAML manifest. Do not combine explicit Generic and Vendor targets or multiple vendor targets. The official Makefile accepts a single backend selection. A dedicated target exclusivity checker is not required. Test targets remain orthogonal to backend selection. Tool targets (e.g. vivado, simulation, synthesis) shall not implicitly change the selected backend.

Initial architecture needs only one Generic baseline and direct platform overrides. Do not implement an additional multi-level inheritance framework, generator or HDL wrapper. If family-specific overrides become necessary, evaluate their ordering and selection explicitly before extending the manifest.

### 3.4 Source naming and override isolation

One RTL module per source file is a mandatory convention for this library. The filename stem shall match the module name. A platform replacement uses the exact same basename and public module name as its Generic counterpart; helper modules and packages use separate, uniquely named files. Public and private design units shall use the ftl_ namespace defined in [development/development.md](development/development.md).

Bender overrides match file basenames rather than HDL module identity. One-module-per-file and consistent names make replacement predictable, but do not alone prevent collisions with other packages in the dependency graph. Therefore:

- Use library-specific names for RTL modules, packages and their file basenames.
- Only intended replacement files belong to an override group; unrelated helpers or constraints must not be included in that group.
- Engineers inspect replacement basenames and resolved source lists when adding or modifying implementations. Confirm the intended Generic file is replaced, unrelated files remain selected, and each public module has exactly one implementation.
- Validate actual same-package replacement when establishing the initial Bender manifest. Use the resolved sources in compilation and simulation.
- Keep potential cross-dependency basename collisions visible as an integration risk. Known conflicts must be resolved; naming conventions reduce but do not eliminate the risk.

Automatic interface comparison, backend source-list validation, basename collision detection, dependency isolation checks and dedicated integration fixtures are deferred low-priority work. Initial enforcement is through documented usage constraints, manual engineering checks and normal builds/tests. No custom resolution engine or mandatory automated target checker is required. See [development/development.md](development/development.md) for the workflow and priorities.

### 3.5 Repository layout

The agreed organization is primitive-centric: each primitive has a directory under modules/ containing design/<backend>/, tests/ and optional constraints/<backend>/. Shared design and verification infrastructure is centralized under common/; cross-primitive integration tests reside under tests/integration/. Maintain one root Bender.yml. See [development conventions](development/development.md) for the normative directory tree, naming and RTL rules.

## 4. Primitive implementation contract

All implementations claiming support for a primitive must conform to its public specification. The specification, not the Generic RTL, is authoritative.

| Contract | Required behavior |
| --- | --- |
| Interface | Same public module name, parameter names/types/defaults/meaning, port names/directions/types/widths. No vendor-specific public ports. |
| Functional | Equivalent observable behavior for legal inputs and supported configurations; no silent degradation. |
| Timing | Cycle-exact behavior for deterministic primitives; specify sampling uncertainty for asynchronous CDC/reset instead of demanding arbitrary phase equivalence. |
| Parameters | Define mandatory and optional configurations, legal ranges and combinations. Reject unsupported requests at build, elaboration or synthesis as appropriate. |
| Undefined behavior | Explicitly distinguish defined, unspecified and illegal operations; avoid guaranteeing hardware behavior that is not portable. |
| Resource mapping | Explicit resource selections are mandatory requirements, not hints. AUTO delegates eligible resource selection. Verify mandatory mappings from synthesis/implementation reports; reject unsupported combinations. |
| Physical implementation | Supply required attributes, timing constraints, vendor libraries and tool/device compatibility information. |
| Verification | Common functional tests and assertions plus backend-specific synthesis, timing, CDC/RDC and resource checks. |

### 4.1 Physical implementation requirements

Backend ownership includes the primitive's internal physical requirements: synchronizer recognition and preservation, inter-stage timing/layout requirements, clock routing, and vendor library dependencies. Caller responsibilities (clock definitions, source timing assumptions, reset distribution and external constraints) must be stated separately.

Do not apply broad false paths that hide synchronizer inter-stage timing or downstream reset recovery/removal checks. Where applicable, use narrowly scoped exceptions and inspect timing/CDC reports. Functional simulation cannot prove metastability resistance, MTBF or glitch-free physical operation.

### 4.2 Verification and qualification

The normative verification methodology and acceptance criteria are defined in [verification.md](verification.md). Q07.5 is resolved: use self-checking SystemVerilog tests, VCS plus Verilator for Generic, VCS plus Vivado Simulator for Xilinx, separate diagnostic and negative tests, and explicit parameter cases. Formal verification and coverage metrics are deferred. Hardware implementations require synthesis, resource mapping and post-synthesis timing checks; deployment qualification additionally requires applicable physical implementation evidence.

Each primitive requires a written specification and common testbench before support is claimed. Test normal behavior, boundary parameters, initialization, timing, illegal operations, and supported configurations. Generic and vendor simulations use the same contract and tests where practical; asynchronous primitives require property-based checks that respect sampling uncertainty.

For FPGA deployment, additionally check elaboration and synthesis, intended resource mapping, necessary constraints and attributes, CDC/RDC analysis and relevant timing/implementation reports. Record supported tool versions and device families. Keep a capability matrix distinguishing implemented, simulation-tested, synthesis-tested and deployment-qualified configurations. Missing validation is not equivalent to support.

## 5. Architecture decisions

| ID | Agreed baseline |
| --- | --- |
| D01 | Independent FPGA-first library limited to technology-dependent primitives. |
| D02 | Use XPM and native FPGA primitives as references, not as mandatory public APIs. |
| D03 | Initial CDC scope is a single-bit level synchronizer. |
| D04 | Initial reset scope is asynchronous assertion and synchronous deassertion. |
| D05 | Memory baseline is three RAM and two ROM architectures. |
| D06 | No independent DPDISTRAM interface initially. |
| D07 | Classify memory by logical port structure and access semantics independently of physical resources; initial public interfaces are synchronous-read only. LUTRAM may be used internally if compliant. |
| D08 | Generic provides complete functional simulation reference implementations. |
| D09 | Platform backends declare partial native replacements and inherit remaining Generic sources at build time. |
| D10 | Static Generic inheritance is permitted; deployment requires per-primitive qualification. No parameter-dependent or failure-triggered fallback. |
| D11 | Resolve implementations at build time using current Bender native override_files and mutually exclusive library-specific backend targets; Generic is the default. |
| D12 | Define common interface, functional, timing, parameter and physical contracts. |
| D13 | Common functional verification plus platform-specific qualification. |
| D14 | Apply the design philosophy to all primitives: minimum necessary contracts, native capability first, portability by construction, explicit failure and platform-specific escape hatches. |
| D15 | Memory provides no WRITE_MODE guarantee; only valid read responses are defined. Generic supports diagnostic X exposure. |
| D16 | Memory RESOURCE is AUTO/BLOCK/DISTRIBUTED; explicit resource categories are requirements, with no silent fallback. |
| D17 | One RTL module per file, matching module/file names across overrides and library-specific names; inspect intended source selection manually, with automated dependency isolation deferred. |
| D18 | Project identity FTL; repository and Bender package ftl; ftl_ namespace. Primitive-centric layout and development conventions S01–S18 are defined in development/development.md. |

## 6. Open questions and development risks

The architecture and Q07 development policies are agreed; the remaining primitive contracts are listed below. Resolved questions are archived for traceability.

| ID | Open question | Priority |
| --- | --- | --- |
| Q06 | CDC/reset initialization, stage bounds, reset polarity and physical constraints; clock gating/mux switching contracts. | Before respective implementation |

### Resolved questions

| ID | Resolution |
| --- | --- |
| Q01 | Memory interface architecture and parameter/behavior contracts agreed; see [memory specification](memory.md). Naming is aligned with development/development.md; implementation and qualification remain pending. |
| Q02 | Synchronous-read public interfaces only; no independent LUTRAM or DPDISTRAM interface. Compliant internal LUTRAM implementations permitted. |
| Q03 | Public resource enum AUTO/BLOCK/DISTRIBUTED, explicit requirements and no silent fallback; see memory specification. |
| Q04 | Complete Generic baseline with static partial platform inheritance; no dynamic fallback. Document qualification per instantiated primitive/configuration. |
| Q05 | Current Bender native override_files, Generic default, mutually exclusive namespaced targets, one module per file and library-specific basenames. No custom resolver. Initial native override validation is required; automated isolation/source resolution checks are deferred. |
| Q07.1–Q07.4, Q07.7 | Primitive-centric organization, naming, HDL coding rules, platform boundaries and FTL project identity agreed (S01–S18); see [development conventions](development/development.md). See Q07.5 and Q07.6 below for verification and workflow. |
| Q07.5 | Lightweight self-checking SystemVerilog tests, dual-tool simulation, separate X/negative tests, explicit parameter cases, and mandatory hardware synthesis qualification; see [verification specification](verification.md). |
| Q07.6 | GNU Make and Bender, shell-first scripting, Slang lint, Verible formatting, manual interface/backend checks, local tool version records, deferred CI, unrestricted Git/review style, and incremental Agent skills; see [development workflow](development/development.md#5-build-system-and-scripting). |

### Development risks

Risks to validate during development: family-specific memory mode/parameter limitations, vendor simulation versus generic initialization/collision differences, tool-specific constraints and resource inference, local vendor library and license availability, duplicate module definitions in mixed PULP projects, and unintended basename overrides across dependencies. Validate native same-package replacement with the actual Bender release before adopting the production manifest. Backend target exclusivity is a documented constraint; automated target, backend and dependency isolation checks are not initial gates. No family-level capability matrix or actual FPGA synthesis/implementation results have yet been established.

Suggested development order: complete the human-readable README and specifications; establish a concise AGENTS.md and minimal design/verification skills; implement and validate the Bender/Make baseline with a Generic reference primitive (recommended: ftl_ram_sp), shared tests and its first Xilinx override; refine the skills using actual engineering results; complete Q06 contracts before implementing their corresponding primitives and expand the library. CI and deferred automation are not initial blockers.

## 7. References

- [PULP tech_cells_generic](https://github.com/pulp-platform/tech_cells_generic): thin technology abstraction and Bender source selection.
- [OpenTitan Hardware Primitives](https://opentitan.org/book/hw/ip/prim/index.html#primitive-implementations--libraries): technology-dependent primitives and implementation mapping.
- [AMD UltraScale Architecture Libraries Guide (UG974)](https://docs.amd.com/r/en-US/ug974-vivado-ultrascale-libraries): XPM CDC, memory and native primitives.
- [Altera AN 307 — Memory Mode](https://docs.altera.com/r/docs/683562/24.1/an-307-altera-fpga-design-flow-for-amd-xilinx-users/memory-mode): cross-vendor memory mode comparison.
- [Bender](https://github.com/pulp-platform/bender): HDL dependency and target-based source management.
- [BaseJump STL](https://github.com/bespoke-silicon-group/basejump_stl): memory interfaces and technology hardening.
- [LambdaLib](https://github.com/siliconcompiler/lambdalib): technology abstraction library.
