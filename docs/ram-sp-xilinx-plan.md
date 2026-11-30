# P2 — Single-port RAM Xilinx Backend Development Plan

Status: approved development direction; implementation and qualification pending.
Baseline: initial Generic local validation recorded on 2026-11-30.

## 1. Objective and scope

Implement and qualify the first Xilinx backend for `ftl_ram_sp` while preserving the public contract in [memory.md](memory.md). Use this work to establish a repeatable vendor-backend development flow, not to expand the public memory API or introduce a general-purpose build framework.

The Generic reference implementation has passed the initial 51 applicable simulation runs (VCS: 28; Verilator: 23), Slang design/normal-test lint and formatting checks, as recorded in the [project README](../README.md#local-validation-results-2026-11-30) and [test plan](../modules/ram_sp/tests/README.md). The recorded matrix is sufficient to start P2; it is not exhaustive qualification. Raw local evidence under build/ is not committed and must be retained separately.

Read [AGENTS.md](../AGENTS.md), the [design skill](../.agents/skills/design/SKILL.md), [verification skill](../.agents/skills/verification/SKILL.md), [architecture](architecture.md), [development conventions](development.md) and [verification methodology](verification.md) before executing the plan.

P2 includes the native RAM wrapper, Bender integration, shared functional tests, Xilinx simulation flows, synthesis qualification and documented support limits. Full place-and-route and board qualification are separate unless explicitly requested. Q06 primitive contracts, other memory primitives, CI, automatic interface comparison, dependency isolation tools and general parameter sweep infrastructure are out of scope.

Do not change the approved public contract to make a backend pass. Where native support is insufficient, reject the configuration, document the limitation and request a separate engineering decision if a contract change is needed.

## 2. Development sequence

| Work package | Scope | Completion evidence |
| --- | --- | --- |
| P2.1 — Native implementation | XPM wrapper, parameter mapping, capability checks, initialization and operation diagnostics | RTL, reviewed native mapping and configuration limits |
| P2.2 — Backend integration | Bender override, source selection and library-aware Slang checks | Actual resolved source lists; lint and formatting results |
| P2.3 — Functional verification | Shared normal testbench, VCS and XSim, applicable negative tests | Per-case results, diagnostics and tool versions |
| P2.4 — Synthesis flow | Minimal observable top, device and timing constraints, Vivado Tcl and Make entry | Synthesis logs, netlist, utilization and timing evidence |
| P2.5 — Qualification | Evaluate results, document supported combinations, run affected Generic regression | Reviewed qualification record and remaining limitations |

Implement these packages incrementally. Start with a small legal native configuration and validate a minimal read/write path before broadening parameter coverage. The work packages may overlap when a tool experiment is necessary to resolve a design choice.

### 2.1 Native implementation

Create modules/ram_sp/design/xilinx/ftl_ram_sp.sv with the exact Generic public module name, parameter types/defaults/order, guarded widths and ports. Use xpm_memory_spram as the preferred native implementation. Consult the XPM documentation and installed source/templates for the actual Vivado release and target device before freezing the mapping.

Candidate mapping (not an established capability matrix):

| FTL contract | XPM candidate |
| --- | --- |
| DATA_WIDTH | WRITE_DATA_WIDTH_A and READ_DATA_WIDTH_A |
| DEPTH | MEMORY_SIZE = DATA_WIDTH * DEPTH, in bits |
| ADDR_WIDTH | ADDR_WIDTH_A |
| WRITE_GRANULARITY | BYTE_WRITE_WIDTH_A |
| READ_LATENCY | READ_LATENCY_A |
| MEM_AUTO / MEM_BLOCK / MEM_DISTRIBUTED | MEMORY_PRIMITIVE = auto / block / distributed |
| INIT_MODE / INIT_FILE | Documented XPM initialization parameters and staged file |

Calculate memory size with sufficient width; check native parameter ranges before narrowing. Check minimum depth/address width, non-power-of-two depth, native lane widths, total size, latency, resource and initialization restrictions as a combination. Do not assume mathematical legality implies native support. Preserve the agreed public signature without adding vendor-specific parameters.

Candidate port connections:

```systemverilog
.clka(clk),
.ena(en),
.wea(we),
.addra(addr),
.dina(wdata),
.douta(rdata),
.regcea(1'b1),
.rsta(1'b0)
```

Check these against the installed macro, including sleep, ECC/error injection, output status and other required ports/parameters. Tie unused controls to documented inactive values. No reset, output register enable or write-mode parameter is exposed publicly. Select a native WRITE_MODE_A compatible with the legal operation contract and resource choice; no_change is a candidate, not a universal requirement. Do not add forwarding or read-modify-write logic to emulate unsupported native behavior.

Implement and test INIT_NONE and INIT_ZERO first. INIT_NONE allows unspecified startup array contents, including zeros; it does not guarantee X in a vendor model. Treat INIT_FILE as a separate work item within P2.1: determine file-format conversion, path staging, actual XPM parameter behavior and synthesis ingestion before claiming support. Reject unsupported or invalid requests rather than silently substituting zeros. The Generic strict parser is a functional reference, not a required hardware architecture.

Provide stable FTL-owned diagnostics where practical. Separate simulation-only file/operation checking from synthesizable native mapping. Invalid static configurations must be rejected by the supported flow at a reliable stage; a simulation-only fatal does not establish synthesis rejection. Avoid elaborating a native macro with malformed dimensions when a preceding validation can reject the configuration.

### 2.2 Bender and build integration

Add a partial platform source group to the existing Bender.yml using the agreed native override mechanism:

```yaml
- target: ftl_xilinx
  override_files: true
  files:
    - modules/ram_sp/design/xilinx/ftl_ram_sp.sv
```

Keep the Generic baseline and shared package unchanged except for justified fixes. Use actual Bender-resolved sources throughout. Manually inspect default, explicit Generic and Xilinx selections, including a normal test target: exactly one public ftl_ram_sp, correct backend file, retained ftl_mem_pkg and no unintended test sources in ordinary builds. Confirm same-package override behavior with the actual installed Bender release before accepting this integration. Backend targets are mutually exclusive by documented contract. Do not implement a new resolver or deferred automated checker.

Extend the existing root Makefile and shell scripts with only the functionality required by the new backend. Use actual installed XPM simulation sources or compiled libraries and the matching vendor environment for Slang and VCS; do not globally ignore unresolved modules. If Slang cannot analyze a particular native library construct, document the specific limitation and validate the wrapper using an appropriate legitimate declaration/library environment and actual simulator compilation. Do not count a black-box declaration as validation of the vendor model.

Retain the current Generic commands, case names and output paths. Discover tool installation and configuration locally; record actual versions. No automatic EDA installation or new Python command orchestrator is required.

### 2.3 Functional verification

Extend the shared normal testbench to parameterize RESOURCE while preserving the existing default MEM_AUTO. Reuse it with the Xilinx backend and compare only valid read responses. Do not require vendor models to reproduce Generic X exposure.

Run normal tests on both VCS (with matching Xilinx libraries) and the complete Vivado Simulator flow (xvlog, xelab, xsim). Separate compile, elaboration and simulation evidence where the tools expose those stages. Keep the existing Generic VCS/Verilator regression intact.

Evaluate all seven existing normal cases against the chosen native support matrix. Unsupported cases must be explicitly classified, with a reason and targeted rejection test where applicable; do not silently drop them or declare them passed. Add configurations that exercise explicit resource selection:

| Candidate case | DATA_WIDTH | DEPTH | WRITE_GRANULARITY | READ_LATENCY | RESOURCE |
| --- | ---: | ---: | ---: | ---: | --- |
| block_word | 32 | 1024 | 32 | 1 | MEM_BLOCK |
| block_byte | 32 | 1024 | 8 | 1 | MEM_BLOCK |
| block_latency2 | 64 | 1024 | 8 | 2 | MEM_BLOCK |
| distributed_word | 32 | 32 | 32 | 1 | MEM_DISTRIBUTED |
| distributed_latency2 | 32 | 32 | 32 | 2 | MEM_DISTRIBUTED |

These are proposed configurations, not verified native capabilities. Adjust the explicit case list based on device/tool evidence; record why a configuration is supported, rejected or pending. Ensure representative full-word writes, byte masks where supported, both read latencies, initialized data, legal boundary addresses and non-power-of-two depths are exercised. Include consecutive reads and a latency-2 read followed immediately by write or idle (including same-address write after read). Check that the accepted response remains intact. Consider adding mixed masks and independent patterns to make corruption of disabled lanes observable.

Reuse applicable parameter/operation negative cases and add native-specific unsupported configuration cases. For INIT_FILE, exercise valid data, missing files, malformed words, wrong word count and excessive width wherever file initialization is supported. Check actual stage, diagnostic and termination, not merely exit code. The current VCS runner already handles zero exit status after an expected fatal; characterize XSim separately. Unknown-control tests require four-state simulation. Generic X diagnostics remain a Generic-only regression.

Keep per-case logs, commands, source selection, parameters, versions, diagnostic IDs and result records under build/. Update modules/ram_sp/tests/README.md to describe actual applicability and reproduction commands. Mark unexecuted and not-applicable cases distinctly from successful cases.

### 2.4 FPGA synthesis and qualification flow

Add a minimal observable synthesis top and Vivado Tcl flow under modules/ram_sp/tests/synthesis/xilinx/ (or reuse a small shared flow only where justified). Use an explicitly selected FPGA PART and clock period; record the actual Vivado version and device. Prefer out-of-context synthesis when it produces meaningful resource and timing evidence. The harness must prevent accidental removal of the DUT while keeping harness resources separable.

Use Bender-selected design sources and native XPM setup appropriate to the installed Vivado release. Ensure file initialization dependencies are staged/registered consistently with simulation. The synthesis top should support representative configurations, including explicit block/distributed cases and both read latencies where supported.

Provide a Make synthesis entry, backed by shell and Tcl rather than a new build framework. Candidate command (not yet implemented):

```sh
make synth MODULE=ram_sp BACKEND=xilinx PART=<device> CASE=block_word
```

Produce and inspect synthesis logs, utilization, netlist/cell queries, clock constraints, check_timing and post-synthesis timing reports. A checkpoint may be retained under build/. Check actual array mapping (BRAM vs LUTRAM for explicit resource requests), native registers, absence of unintended fabric emulation, and that meaningful paths remain constrained. Report critical warnings, unresolved black boxes, WNS/TNS where applicable and any unexpected optimization. Do not infer mapping from the XPM parameter alone. For MEM_AUTO record the observed resource choice; no single category is promised.

No universal Fmax threshold is imposed. Meet any specified test constraint or record an estimated timing baseline with limitations. Post-synthesis timing is not routed signoff. Full deployment support requires the additional physical evidence in verification.md.

## 3. Potential risks and resolution criteria

Priority indicates when to address a risk, not whether its outcome is already known. P2-blocking risks must be resolved for the affected supported configuration or explicitly rejected before claiming qualification. Non-blocking risks may remain documented.

| ID | Risk | Priority | Resolution / evidence |
| --- | --- | --- | --- |
| R-P2-01 | Native parameter combinations differ from Generic legality, including masked lane sizes, depth one, non-power-of-two geometries and memory-size limits. | Early design | Review installed XPM rules; enumerate supported/rejected combinations; run representative positive and negative cases. No silent fallback. |
| R-P2-02 | XPM enable, output register control and write mode may cancel or delay a pending read when a later request is write/idle. | P2-blocking | Verify latency 1/2 using shared scoreboard, especially read then same-address write and read then idle. Use native controls that preserve the contract. |
| R-P2-03 | Explicit resource category may map to unexpected storage or be unsupported for a parameter combination. | P2-blocking | Inspect actual synthesized array cells and utilization for MEM_BLOCK and MEM_DISTRIBUTED. Reject unsupported combinations; record AUTO choices. |
| R-P2-04 | Portable initialization file format, extension, path and XPM initialization controls may differ between simulator and synthesis. | P2-blocking for INIT_FILE support | Establish documented staging/conversion and validation rules; test file contents and missing/invalid files; demonstrate synthesis ingestion. INIT_FILE may remain explicitly unsupported until resolved. |
| R-P2-05 | Static validation may be ignored by synthesis or native elaboration may fail before FTL diagnostics. | P2-blocking for affected configuration | Establish reliable rejection in supported build flow; record expected stages/reasons, including tool-native diagnostics. Do not accept arbitrary compilation failure. |
| R-P2-06 | Bender basename replacement may not behave as expected within the package or may affect downstream dependencies. | Early integration | Inspect actual source lists for default/Generic/Xilinx and test selection. Confirm intended replacement. Retain cross-dependency collision risk and naming rules; defer generalized automation. |
| R-P2-07 | VCS, XSim and Slang may require different XPM libraries/options or handle fatal termination differently. | Early verification | Record local versions, library setup and tool-specific command/exit semantics; verify complete flows. Do not substitute Verilator for the required Xilinx simulator pair. |
| R-P2-08 | Current normal matrix uses MEM_AUTO only; tiny configurations may not expose physical resource behavior. | P2-blocking for resource qualification | Parameterize RESOURCE; add block/distributed cases and inspect synthesis evidence; distinguish unsupported from untested. |
| R-P2-09 | Synthesis harness optimization or missing constraints may produce misleading utilization/timing results. | P2-blocking | Use observable outputs and real clock constraints; inspect remaining cells and relevant paths; document exemptions. |
| R-P2-10 | Tool licenses, supported OS/device families and missing raw evidence may limit reproducibility. | Local environment | Record actual tools, part, environment warnings, commands and evidence locations. Unavailable checks remain unqualified. |
| R-P2-11 | Generic regression or public interface drift while adding vendor support. | P2-blocking | Manually compare signatures and preserve contract; rerun affected Generic cases, preferably the full small matrix at handoff. |
| R-P2-12 | Post-synthesis timing may overstate deployability. | Deferred deployment | Clearly distinguish synthesis-qualified from deployment-qualified; require routed checks before claiming deployment support. |

Keep this risk register up to date as experiments resolve questions. If evidence shows a candidate mapping is unsuitable, record the reason and revised mapping without treating the proposal as a frozen requirement.

## 4. Deliverables and acceptance

Expected new or changed files (illustrative; create only what is needed):

```text
Bender.yml
Makefile
scripts/                         # minimal extensions to existing flows
modules/ram_sp/
  design/xilinx/ftl_ram_sp.sv
  tests/
    README.md
    normal/ftl_ram_sp_tb.sv       # shared with Generic
    negative/                   # existing and native-specific cases
    synthesis/xilinx/
      ftl_ram_sp_synth_top.sv
      constraints.xdc
      synth.tcl
```

P2 is complete for a documented support scope when:

- The Xilinx wrapper preserves the public interface and functional contract; native limitations are documented and unsupported requests are rejected.
- Bender selection has been verified with actual resolved sources; applicable Slang/format checks are completed and diagnostics reviewed.
- Shared normal tests pass with VCS and XSim for all claimed configurations; applicable negative tests match the intended stage and reason. Generic regression results remain valid, with affected tests rerun.
- Synthesis passes for representative claimed hardware configurations, including explicit resource selections where supported; actual mapping, structure and post-synthesis timing/constraints are reviewed.
- A human-readable qualification record identifies tested configurations, actual device/tool versions, supported/unsupported/untested combinations, commands, logs and remaining risks. README and module test plan reflect actual results, not aspirational support.

A partial implementation may be delivered for review before all gates pass, but it must remain explicitly unqualified where evidence is missing. INIT_FILE and any other deferred capability must be reported as unsupported/pending, not silently treated as complete. Do not claim FPGA deployment qualification from synthesis alone.

After P2, refine the design and verification skills with proven commands and lessons from the Generic and Xilinx flows. Do not expand the skills into a speculative framework during P2.

## References

Use the release-specific versions matching the local toolchain:
- [AMD UltraScale architecture libraries (UG974)](https://docs.amd.com/r/en-US/ug974-vivado-ultrascale-libraries)
- [AMD Vivado synthesis (UG901)](https://docs.amd.com/r/en-US/ug901-vivado-synthesis)
- [AMD Vivado logic simulation (UG900)](https://docs.amd.com/r/en-US/ug900-vivado-logic-simulation)
- [Bender](https://github.com/pulp-platform/bender)
