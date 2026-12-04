# FTL Verification and Qualification

Status: agreed verification methodology (Q07.5); development workflow policy is defined in [development/development.md](development/development.md). Implementation remains pending.

## 1. Purpose and scope

Verification establishes functional correctness, enforcement of public contracts, and suitability of implementations for actual FPGA resources. The [architecture](architecture.md), [development conventions](development/development.md) and applicable primitive specification define the requirements; neither the Generic model nor a vendor model is the sole oracle.

Use lightweight, self-checking SystemVerilog module-level testbenches. Directed tests are required; randomized stimulus, reference models, scoreboards and assertions are used where appropriate to the primitive. Do not introduce UVM, Cocotb or a library-wide verification framework. Formal verification, code coverage, functional coverage and assertion coverage metrics are deferred. This does not remove the requirement to exercise each specified behavior and important contract check.

## 2. Functional simulation and tool qualification

Every supported backend requires two independent simulation toolchains for its normal functional tests.

| Backend | First simulator | Second simulator |
| --- | --- | --- |
| Generic | VCS | Verilator |
| Xilinx | VCS with required vendor libraries | Vivado Simulator (xvlog, xelab, xsim) |
| Future platform | VCS with required libraries | A second compatible simulator, selected during platform onboarding |

Run complete compile, elaboration and simulation flows; compile/elaboration success alone is not a functional test pass. Enable assertions as required by the test plan, including the appropriate Verilator assertion and timing support. Record tool versions, backend, device/library configuration, parameter values, test name and random seed where applicable.

Normal tests for the same supported configuration shall pass in both required simulators. Test applicability may differ for a documented tool limitation: Verilator does not provide faithful general four-state X propagation, and simulators differ in SVA and language support. Execute X-specific tests in VCS or an appropriate four-state simulator; execute negative tests in both toolchains where the relevant diagnostic is supported. Record unsupported test/tool combinations explicitly with a reason, rather than counting them as passes. A required normal test cannot be waived merely because an implementation fails. Prefer the common supported SystemVerilog subset for shared testbenches. The second tool is not a substitute for missing VCS results.

## 3. Test ownership and organization

A public primitive owns its testbench and test plan. Reuse the same contract-driven normal testbench across its backends through Bender source selection. Do not require different primitives to share testbenches, scoreboards or base classes. Shared utilities (result reporting, timeouts, simple helpers) may live under common/tests/ when genuine reuse warrants it. Avoid recreating a general-purpose verification framework.

A testbench shall use the public interface, not private implementation hierarchy, for functional checks. Use tasks and reference models as needed; separate driver/monitor classes are not mandatory. Drive and sample signals with explicit scheduling discipline to avoid races, particularly around clock edges and nonblocking updates. For asynchronous primitives, respect the specified sampling uncertainty; simulation cannot prove metastability resistance or physical glitch freedom.

Keep normal, X-diagnostic and expected-failure tests separate. Example layout:

```text
modules/ram_sp/
  design/
    generic/ftl_ram_sp.sv
    xilinx/ftl_ram_sp.sv
  tests/
    normal/
      ftl_ram_sp_tb.sv
    xprop/
      ftl_ram_sp_xprop_tb.sv
    negative/
      ftl_ram_sp_param_negative_tb.sv
      ftl_ram_sp_op_negative_tb.sv
    synthesis/
      xilinx/
        ftl_ram_sp_synth_top.sv
        constraints.xdc
        synth.tcl
```

Create only directories and tests that apply. The filenames are illustrative, following the agreed naming conventions. Keep test selection orthogonal to backend and simulator selection; ordinary consumer builds must not include test sources. Cross-primitive integration and Bender resolution tests belong under tests/integration/.

Each primitive shall maintain a concise test plan tracing public requirements to named tests, applicable backends/tools and parameter configurations. This is requirements traceability, not a coverage-percentage requirement. Test plans and qualification evidence shall distinguish executed, not applicable, not yet run, passed and failed cases.

## 4. Test categories and contract enforcement

| Category | Purpose | Expected outcome |
| --- | --- | --- |
| Normal | Legal parameters and operations, data, latency and functional behavior | Successful self-checking completion |
| X propagation / diagnostics | Verify specified exposure of undefined or invalid response values | Successful self-checking completion with expected X behavior |
| Parameter negative | Reject illegal parameters or unsupported backend configurations | Expected rejection at the designated stage |
| Operation negative | Detect an illegal runtime operation or violated caller assumption | Expected contract diagnostic |

### 4.1 Normal tests and X diagnostics

Normal tests exercise representative legal configurations, boundary values, continuous and sparse operations, state changes, initialization, and clock/reset behavior as applicable. Compare only behavior guaranteed by the public contract. Do not compare unspecified output values across implementations.

X-diagnostic tests are separate positive tests, not expected failures. For Generic memories, check the specified startup, write and idle response slots, uninitialized lanes and preservation of pending valid reads across later writes/idle, including multiple read latencies. If an entire response must be X, use an exact four-state comparison rather than $isunknown alone (which also accepts partially unknown values or Z).

```systemverilog
if (rdata !== {DATA_WIDTH{1'bx}}) begin
    $fatal(1, "Expected an all-X invalid read response");
end
```

Only demand diagnostic X behavior where specified; do not require hardware or vendor models to reproduce Generic X injection. Two-state tests may use randomized unspecified values as complementary checks but cannot certify four-state behavior.

### 4.2 Assertions and negative tests

Treat assertions and parameter diagnostics as verification assets that themselves require testing. Distinguish static parameter legality, backend capability checks, runtime caller-contract assertions, and internal implementation invariants. Exercise important parameter and runtime checks with targeted negative tests. Normal tests must also demonstrate that legal behavior does not spuriously trigger those checks. Internal invariants may be monitored throughout normal tests; deliberately corrupting DUT internals is not a general requirement.

Run each expected terminating failure in an isolated process. Multiple cases may share a parameterized negative testbench, but one failure shall not prevent the remaining cases from being tested. Negative operation tests shall reach the intended operation before checking the diagnostic; parameter rejection may occur at build, elaboration, simulation startup or synthesis as appropriate. Static simulation diagnostics alone do not establish rejection by synthesis.

FTL-owned diagnostics shall carry a stable machine-identifiable ID, for example:

```systemverilog
initial begin : check_parameters
    if (DEPTH == 0) begin
        $fatal(1, "[FTL_RAM_SP_INVALID_DEPTH] DEPTH must be positive");
    end
end
```

Use a portable assertion/check style where practical and document tool limitations. Concrete diagnostic naming details and runner implementation will be established during reference-module development. If a vendor/tool diagnostic is the expected rejection, identify its specific reason and stage; prefer an FTL-owned check when feasible.

### 4.3 Pass/fail criteria

A normal or X-diagnostic test passes only when all applicable checks succeed and the test reports explicit successful completion. A premature finish, assertion error, timeout or infrastructure failure is not a pass.

An expected-failure test passes only if the actual stage, diagnostic/reason and termination or rejection behavior match its declared expectation, with no unrelated error invalidating the result. A nonzero process status alone is insufficient. Missing libraries, unavailable licenses, compiler bugs, crashes, arbitrary syntax errors and timeouts are not successful negative tests. Unexpected success is a failure. Do not suppress unrelated diagnostics simply because an expected ID was also emitted. For nonterminating assertions, explicitly check their occurrence and the planned completion behavior.

## 5. Parameterized tests and configuration selection

Keep four configuration dimensions separate:

| Dimension | Mechanism |
| --- | --- |
| DUT static configuration | Testbench top parameters forwarded explicitly to the DUT |
| Runtime stimulus | Plusargs, including random seed/test count when needed |
| Backend | Bender targets and native source overrides |
| Simulator | External execution flow |

Parameterize testbench tops where relevant; do not edit RTL or testbench source to run another configuration. A negative top may intentionally use fixed invalid parameters or a dedicated case selector.

Initially use explicit, finite representative cases rather than a full Cartesian product. Include defaults, minimum/boundary values, non-power-of-two sizes, alternative latency/clock/resource modes, relevant masked-write configurations, and important interactions according to the specification. Positive cases must be supported by the selected backend; negative cases distinguish illegal public values from legal-but-unsupported backend combinations.

Illustrative Generic RAM cases (not a validated matrix):

| Case | DATA_WIDTH | DEPTH | WRITE_GRANULARITY | READ_LATENCY | Expected |
| --- | --- | --- | --- | --- | --- |
| baseline | 32 | 32 | 32 | 1 | Success |
| min_depth | 8 | 1 | 8 | 1 | Success |
| non_power_of_two | 32 | 17 | 32 | 1 | Success |
| byte_write | 32 | 64 | 8 | 1 | Success |
| latency_2 | 64 | 32 | 8 | 2 | Success |
| invalid_depth | 32 | 0 | 32 | 1 | Rejection |
| invalid_granularity | 32 | 32 | 3 | 1 | Rejection |
| invalid_latency | 32 | 32 | 32 | 3 | Rejection |

Each case records its name, parameter values, applicable backend/tool, expected outcome and, for rejection, expected stage and diagnostic. Excluding a combination from execution is distinct from expecting it to fail. Never silently drop a declared negative case.

FTL owns its test configurations and expected results, not a general-purpose parameter sweep engine. A small explicit case list and simple execution scripts suffice initially. Future matrix expansion, include/exclude rules, constraints, parallel scheduling, result aggregation and reproduction may be provided by an independent tool/repository. Do not build that tool inside FTL or make it an initial dependency. Use the GNU Make and shell-first workflow in development/development.md; concrete case formats and execution entry points will be established during implementation.

## 6. FPGA synthesis and physical qualification

### 6.1 Mandatory synthesis baseline

Every vendor implementation and every inherited Generic implementation intended for FPGA deployment shall undergo synthesis qualification on the applicable device/tool/configuration. A Generic simulation-only model is not required to synthesize and must not be presented as deployable. Use representative supported configurations and test resource-specific requirements where applicable; qualification scope must be stated rather than inferred for untested configurations.

Use a minimal observable synthesis top and meaningful constraints where needed to retain DUT behavior and resources, expose relevant timing paths and prevent accidental constant optimization. Test harness logic must not obscure the DUT's resource cost or timing. A single global Fmax requirement is not appropriate across all primitives, devices and parameter configurations.

At minimum inspect and retain:

| Evidence | Required checks |
| --- | --- |
| Synthesis log | Successful synthesis, no unresolved black boxes or unexplained critical warnings |
| Utilization | Actual resource classes and counts, unexpected fabric logic or registers |
| Netlist/cell inspection | Required primitive mapping, preserved attributes, structure and absence of unintended feature emulation |
| Post-synthesis timing and constraint reports | Clock definitions, meaningful constrained paths, WNS/TNS where applicable, critical paths and unexplained unconstrained paths |

Verify actual storage-array resource mapping for explicit RESOURCE requirements; a vendor IP parameter or inference attribute alone is not evidence. Check memory organization, masks and native output registers where relevant. For CDC/reset, inspect synchronizer structure and attributes; for clock cells, inspect dedicated clock resources and avoid unsafe fabric substitutions.

Record target device, tool version, parameters, constraints, utilization and timing results. Meet any stated test-specific performance requirement; if none exists, record estimated timing as a baseline rather than inventing a universal threshold. A timing report without meaningful constraints is insufficient. Document any intentional exemptions and unexpected results; do not claim qualification for unresolved requirements.

### 6.2 Deployment qualification

Distinguish synthesis qualification (mandatory minimum for hardware implementations) from deployment qualification. Post-synthesis timing is an estimate, not post-route signoff. A concrete FPGA deployment support claim requires applicable implementation/place-and-route results, routed timing, CDC/RDC and clock/physical constraint checks. Hardware or board tests are performed when required by the primitive or deployment claim. Not every development iteration must run full implementation.

Simulation cannot establish MTBF, recovery/removal closure or physical clock routing correctness. Keep the qualification status per primitive, selected implementation, device family, tool version and tested configuration. Inheritance does not waive hardware checks. Missing results or unavailable tools must be reported as unqualified, not passed.

## 7. Verification deliverables and acceptance

Before claiming functional or hardware support, maintain the applicable primitive specification, test plan, testbench/case sources and reproducible result evidence. The initial acceptance baseline is:

- Shared normal tests pass on both required simulator toolchains for the claimed configurations.
- Applicable four-state X tests and parameter/operation negative tests pass with the intended diagnostics; limitations are explicitly recorded.
- No unverified assertion or known contract violation is hidden by test exclusions.
- Vendor and deployment-intended inherited implementations meet the synthesis, resource and post-synthesis timing review requirements above.
- Deployment claims are supported by the additional physical implementation checks.

The agreed build workflow, local tool-version records, artifact policy, deferred CI and Agent workflow are defined in development/development.md. Concrete result formats, diagnostic naming and execution scripts will be refined with actual implementations. This specification does not claim any tests, synthesis or hardware qualification have already run.

## 8. Decision traceability

The agreed Q07.5 decisions are consolidated by topic rather than treated as independent implementation tasks.

| Decisions | Governing sections |
| --- | --- |
| V01–V04 | Scope and lightweight SV methodology (section 1) |
| V05–V08 | Dual-tool simulation and applicability (section 2) |
| V09–V10, V24 | Primitive test ownership and traceability (sections 3 and 7) |
| V11–V13 | Explicit parameter cases and external sweep-tool boundary (section 5) |
| V14–V19 | Separate test categories, assertion validation and expected-failure rules (section 4) |
| V20–V23 | Synthesis, resource/timing checks and deployment qualification (section 6) |

Q07.5 and Q07.6 are resolved at the policy level. Implementation and qualification remain pending.

## References

- [AMD Vivado Logic Simulation (UG900)](https://docs.amd.com/r/en-US/ug900-vivado-logic-simulation)
- [AMD Vivado Synthesis (UG901)](https://docs.amd.com/r/en-US/ug901-vivado-synthesis)
- [Verilator language limitations](https://verilator.org/guide/latest/languages.html)
