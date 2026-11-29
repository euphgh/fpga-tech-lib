# FPGA Technology Library — Initial Architecture

Status: agreed architectural baseline; memory contract specified, other primitive details and backend qualification remain open.
Date: 2026-11-28

## 1. Purpose and scope

fpga-tech-lib is an independent, FPGA-first SystemVerilog technology-dependent primitive library managed with Bender. It isolates application RTL from vendor-specific primitives, macros, synthesis attributes and physical implementation requirements. It is not a general-purpose RTL component library or a complete portable replica of XPM.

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

The following names and priorities are working proposals, not frozen public APIs. P0 is the initial target inventory; P1 is deferred.

| Category | Candidate module | Function | Priority | Xilinx implementation candidate |
| --- | --- | --- | --- | --- |
| CDC | tc_cdc_single | Single-bit level synchronizer | P0 | XPM_CDC_SINGLE |
| Reset | tc_rst_async | Asynchronous assertion, synchronous deassertion | P0 | XPM_CDC_ASYNC_RST |
| Memory | tc_mem_spram | Single-port RAM | P0 | XPM_MEMORY_SPRAM |
| Memory | tc_mem_sdpram | Simple dual-port RAM | P0 | XPM_MEMORY_SDPRAM |
| Memory | tc_mem_tdpram | True dual-port RAM | P0 | XPM_MEMORY_TDPRAM |
| Memory | tc_mem_sprom | Single-port ROM | P0 | XPM_MEMORY_SPROM |
| Memory | tc_mem_dprom | Dual-port ROM | P0 | XPM_MEMORY_DPROM |
| Clock | tc_clk_buf | Dedicated clock buffering | P0 | BUFG or equivalent |
| Clock | tc_clk_gate | Functional clock gating | P0 | BUFGCE or equivalent |
| Clock | tc_clk_mux2 | Static or controlled clock selection | P0 | BUFGMUX or equivalent |
| Clock | tc_clk_inv | Clock inversion | P1 | Device-specific or RTL |
| Clock | tc_clk_and2 / tc_clk_or2 / tc_clk_xor2 | Clock logic | P1 | Device-specific, if safe |
| Clock | tc_clk_mux2_glitchfree | Dynamic glitch-free switching | P1 | BUFGCTRL or equivalent |
| Clock | tc_clk_div | Clock division | P1 | BUFGCE_DIV or equivalent |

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

The public primitive specification is independent of any implementation. Generic is the complete functional reference backend for RTL simulation. Platform-specific backends can override individual primitives, and may inherit qualified implementations rather than reimplement every cell.

```text
Application RTL
    |
Public primitive contract
    |
Build-time resolution (Bender)
    |
Device family -> Vendor -> Generic
```

Example future chain: xilinx_ultrascale_plus -> xilinx -> generic. Initial implementation targets Generic and Xilinx; other vendors and families are future work, not currently supported platforms.

### 3.1 Resolution and fallback

- Resolve each primitive to exactly one implementation in a build.
- Prefer the most specific applicable backend; walk its parent chain for missing implementations.
- Inherit only implementations explicitly permitted for the requested usage and device/tool combination.
- Generic completeness means functional simulation coverage, not universal synthesis or hardware deployment support.
- If no eligible implementation exists, fail clearly. Do not silently fall back for unsupported parameter configurations or unsafe clock/CDC mappings.
- Record the selected backend and source list reproducibly. Reject conflicting selections and duplicate definitions.

Distinguish three qualification levels: functional simulation, synthesis acceptance, and hardware deployment qualification (including relevant resource/physical checks). A synthesizable generic clock gate or synchronizer is not automatically qualified for FPGA deployment.

### 3.2 Bender integration

Initially use same-name replacement source files, one file per primitive where practical, with mutually exclusive Bender target expressions. No additional runtime platform selector or mandatory generated wrapper is required. Bender does not implement inheritance itself; the target expressions encode selection and permitted fallback.

Illustrative configuration only (not an implemented build file):

```yaml
sources:
  - target: not(tc_xilinx)
    files:
      - src/generic/tc_cdc_single.sv
  - target: tc_xilinx
    files:
      - src/xilinx/tc_cdc_single.sv
```

This example demonstrates two-backend exclusivity only; production configuration must distinguish simulation and deployment, reject unsupported or conflicting targets, and handle inherited cells explicitly. A manifest and generator/validator may be introduced later when manual target maintenance becomes burdensome.

Candidate repository layout:

```text
Bender.yml
docs/
src/
  generic/
  xilinx/
  altera/       # future
constraints/
test/
scripts/
```

Directory layout, target names, module namespace and coding conventions remain provisional.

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
| D09 | Platform backends may override individual primitives and inherit eligible implementations. |
| D10 | Fallback requires explicit qualification for the usage scenario. |
| D11 | Resolve implementations at build time with Bender; begin with explicit target rules. |
| D12 | Define common interface, functional, timing, parameter and physical contracts. |
| D13 | Common functional verification plus platform-specific qualification. |
| D14 | Apply the design philosophy to all primitives: minimum necessary contracts, native capability first, portability by construction, explicit failure and platform-specific escape hatches. |
| D15 | Memory provides no WRITE_MODE guarantee; only valid read responses are defined. Generic supports diagnostic X exposure. |
| D16 | Memory RESOURCE is AUTO/BLOCK/DISTRIBUTED; explicit resource categories are requirements, with no silent fallback. |

## 6. Open questions and development risks

The architecture is agreed; the following questions remain open. Q01–Q03 are archived below.

| ID | Open question | Priority |
| --- | --- | --- |
| Q04 | How to declare, enforce and test eligible generic/inherited fallback for simulation and deployment. | High |
| Q05 | Concrete Bender target namespace, exclusivity rules and scalable per-cell inheritance. | High |
| Q06 | CDC/reset initialization, stage bounds, reset polarity and physical constraints; clock gating/mux switching contracts. | Before respective implementation |
| Q07 | Final module naming, source organization and coding convention. | Before API freeze |

### Resolved questions

| ID | Resolution |
| --- | --- |
| Q01 | Memory interface architecture and parameter/behavior contracts agreed; see [memory specification](memory.md). Final naming (Q07), implementation and qualification remain pending. |
| Q02 | Synchronous-read public interfaces only; no independent LUTRAM or DPDISTRAM interface. Compliant internal LUTRAM implementations permitted. |
| Q03 | Public resource enum AUTO/BLOCK/DISTRIBUTED, explicit requirements and no silent fallback; see memory specification. |

### Development risks

Risks to validate during development: family-specific memory mode/parameter limitations, vendor simulation versus generic initialization/collision differences, tool-specific constraints and resource inference, vendor library availability in CI, and duplicate module definitions in mixed PULP projects. No family-level capability matrix or actual FPGA synthesis/implementation results have yet been established.

Suggested development order: settle Q04/Q05 and project conventions (Q07); finalize CDC/reset contracts and implement Generic primitives using the agreed memory specification; add Xilinx overrides and shared tests; qualify clock cells and FPGA mappings. Deferred features should not block the initial core unless a concrete requirement arises.

## 7. References

- [PULP tech_cells_generic](https://github.com/pulp-platform/tech_cells_generic): thin technology abstraction and Bender source selection.
- [OpenTitan Hardware Primitives](https://opentitan.org/book/hw/ip/prim/index.html#primitive-implementations--libraries): technology-dependent primitives and implementation mapping.
- [AMD UltraScale Architecture Libraries Guide (UG974)](https://docs.amd.com/r/en-US/ug974-vivado-ultrascale-libraries): XPM CDC, memory and native primitives.
- [Altera AN 307 — Memory Mode](https://docs.altera.com/r/docs/683562/24.1/an-307-altera-fpga-design-flow-for-amd-xilinx-users/memory-mode): cross-vendor memory mode comparison.
- [Bender](https://github.com/pulp-platform/bender): HDL dependency and target-based source management.
- [BaseJump STL](https://github.com/bespoke-silicon-group/basejump_stl): memory interfaces and technology hardening.
- [LambdaLib](https://github.com/siliconcompiler/lambdalib): technology abstraction library.
