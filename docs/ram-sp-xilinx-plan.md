# P2 — Single-port RAM Xilinx Backend Development Plan

Status: P2.1–P2.5 complete for the explicitly tested NONE/ZERO scope.
INIT_FILE and depth one remain explicitly unsupported; deployment is not qualified.
Execution record: 2026-11-30 through 2026-12-01; results below supersede candidate mappings.
Baseline: initial Generic local validation recorded on 2026-11-30.

## 1. Objective and scope

Implement and qualify the first Xilinx backend for `ftl_ram_sp` while preserving the public contract in [memory.md](memory.md). Use this work to establish a repeatable vendor-backend development flow, not to expand the public memory API or introduce a general-purpose build framework.

The Generic reference implementation has passed the initial 51 applicable simulation runs (VCS: 28; Verilator: 23), Slang design/normal-test lint and formatting checks, as recorded in the [project README](../README.md#local-validation-results-2026-11-30) and [test plan](../modules/ram_sp/tests/README.md). The recorded matrix is sufficient to start P2; it is not exhaustive qualification. Raw local evidence under build/ is not committed and must be retained separately.

Read [AGENTS.md](../AGENTS.md), the [design skill](../.agents/skills/design/SKILL.md), [verification skill](../.agents/skills/verification/SKILL.md), [architecture](architecture.md), [development conventions](development/development.md) and [verification methodology](verification.md) before executing the plan.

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
| R-P2-01 | Native parameter combinations differ from Generic legality, including masked lane sizes, depth one, non-power-of-two geometries and memory-size limits. | Early design | Addressed for the stated envelope: installed DRC reviewed; depth one, non-native lane, width/size/address limits rejected. Non-power-of-two, 8-bit and 9-bit positive cases are in the shared matrix. See §5.1 and test/negative evidence. |
| R-P2-02 | XPM enable, output register control and write mode may cancel or delay a pending read when a later request is write/idle. | P2-blocking | Addressed by native read_first and regcea=1; both simulators check read→same-address write and read→idle at latency 2. See normal/latency_2, block_latency2 and distributed_latency2. |
| R-P2-03 | Explicit resource category may map to unexpected storage or be unsupported for a parameter combination. | P2-blocking | Per-configuration synthesis mapping is checked and recorded in §5.3 results; explicit BLOCK/DISTRIBUTED must have only the requested RAM category. AUTO observations are not generalized. |
| R-P2-04 | Portable initialization file format, extension, path and XPM initialization controls may differ between simulator and synthesis. | P2-blocking for INIT_FILE support | Explicitly unsupported: INIT_FILE rejected in simulation and synthesis. A native XSim probe accepts a short 2-word file for a 4-word array and reads X at missing locations (build/p2/experiments/native-init-file). Portable validation/staging and synthesis ingestion remain unqualified; no FTL file-content test is counted as passed. |
| R-P2-05 | Static validation may be ignored by synthesis or native elaboration may fail before FTL diagnostics. | P2-blocking for affected configuration | Vivado evaluates the constant invalid branch as Synth 8-6058 with the FTL ID. Five targeted synthesis rejection cases exercise this path. Runtime checks remain simulation-only. See synthesis rejection logs. |
| R-P2-06 | Bender basename replacement may not behave as expected within the package or may affect downstream dependencies. | Early integration | Resolved for this package with Bender 0.32.1: build/p2/sources contains default, Generic, Xilinx and Xilinx+TB lists. Cross-dependency basename collisions remain a consumer risk; no generalized checker added. |
| R-P2-07 | VCS, XSim and Slang may require different XPM libraries/options or handle fatal termination differently. | Early verification | Actual XPM sources pass Slang and compile in both VCS and XSim. Tool-specific zero-exit fatal records are checked. Typed string synthesis incompatibility fixed and its failure retained in build/p2/experiments. See §5.2. |
| R-P2-08 | Current normal matrix uses MEM_AUTO only; tiny configurations may not expose physical resource behavior. | P2-blocking for resource qualification | RESOURCE_KIND added without changing the default. Eight explicit native cases extend five applicable original cases; resource-specific synthesis results are recorded below. Depth-one and INIT_FILE originals are explicitly unsupported. |
| R-P2-09 | Synthesis harness optimization or missing constraints may produce misleading utilization/timing results. | P2-blocking | Observable OOC top, 10 ns clock and 2 ns I/O delays; reports retain storage and actual paths. See check_timing.rpt and utilization.rpt per case. No physical clock location is asserted; timing remains estimated. |
| R-P2-10 | Tool licenses, supported OS/device families and missing raw evidence may limit reproducibility. | Local environment | Local versions, XPM hashes, part and commands recorded. VCS kernel and XSim compiler-environment warnings retained. build/ evidence is not committed and requires separate retention. See warning review. |
| R-P2-11 | Generic regression or public interface drift while adding vendor support. | P2-blocking | Public declarations compared identically; Generic RTL/package unchanged. Full Generic regression rerun with mixed-mask test additions; final counts recorded in the execution results. |
| R-P2-12 | Post-synthesis timing may overstate deployability. | Deferred deployment | Deferred: no place-and-route, routed timing or board evidence. Synthesis qualification does not grant deployment qualification. |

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

## 5. Implementation and qualification record

The completed scope comprises 13 Xilinx normal cases on each required simulator,
19 Xilinx negative cases on each, all 51 Generic regression runs, 13 successful
synthesis configurations and five expected synthesis rejections. Unsupported
features and unexecuted deployment checks are not counted as passes.

| Package | Actual completion |
| --- | --- |
| P2.1 | Native XPM wrapper and diagnostics implemented; NONE/ZERO validated, INIT_FILE explicitly rejected |
| P2.2 | Same-package Bender replacement confirmed; real-library Slang and formatting pass |
| P2.3 | Shared normal tests and applicable negatives pass in VCS/XSim; tool exit handling characterized |
| P2.4 | Observable OOC synthesis flow, resource/clock/timing/netlist evidence and static rejection verified |
| P2.5 | Scoped qualification and warning/risk review recorded; complete Generic regression passed |

### 5.1 Native mapping and accepted envelope

The Xilinx source preserves the complete Generic public declaration, including
parameter order, enum types, defaults, derived localparams and guarded zero-width
ports. The inspected declaration snapshots are under `build/p2/*-signature.txt`.
The Generic RTL is unchanged. This implementation uses one `xpm_memory_spram`;
it adds no storage array, write bypass, read-modify-write engine or external pipeline.

Mapping was checked against the installed Vivado 2024.2 XPM and
[UG974 2024.2](https://docs.amd.com/r/2024.2-English/ug974-vivado-ultrascale-libraries/XPM_MEMORY_SPRAM).
Installed evidence is `$XILINX_VIVADO/data/ip/xpm/xpm_memory/hdl/xpm_memory.sv`:
byte-lane checks around lines 471–478, width bound around 574, distributed write-mode
DRC around 620, minimum-depth DRC around 660, and the SPRAM wrapper around 8733.
Per-run XPM source hashes identify the actual files; they are not copied into FTL.

| Item | Implemented mapping / boundary |
| --- | --- |
| Geometry | Symmetric read/write widths; 64-bit unsigned product computed before narrowing MEMORY_SIZE |
| Accepted width / depth | Width 1–4608, depth 2–2^20, width × depth <= 150994944 bits |
| Lane width | Full word, 8 or 9 bits; must divide DATA_WIDTH |
| Read latency | 1 or 2, directly mapped to READ_LATENCY_A |
| Resource | AUTO/BLOCK/DISTRIBUTED map to auto/block/distributed |
| Write mode | Native read_first for every resource; distributed SPRAM requires it in 2024.2 |
| Enable | ena=en, wea=we; regcea=1 so a later idle/write does not stop a pending response |
| Unused features | Reset, sleep and ECC injection inactive; ECC disabled; error outputs unused |
| Initialization | NONE and ZERO use native zero initialization (unspecified NONE permits zero); no runtime reset |
| File initialization | Explicitly unsupported, with FTL_RAM_SP_XILINX_INIT_FILE; no file parsing or substitution |
| Diagnostics | Public invalid parameters and native limitations rejected before XPM elaboration; active unknown controls and out-of-range addresses checked only in simulation |

The accepted envelope is a validation boundary, **not** a claim that every legal
combination fits this FPGA or has been simulated/synthesized. Qualification is
restricted to the explicit configurations in the module test plan and results below.
Depth one is rejected instead of padded. No public memory contract was changed.

`MEMORY_KIND` deliberately retains a packed string-literal type. A typed SV
`string` localparam passed simulation/lint but failed Vivado synthesis with
`Synth 8-281` at XPM's integer/string alias comparisons. Removing that internal
type annotation preserves the mapped value and permits synthesis. The original
failure is retained in `build/p2/experiments/typed-memory-kind-synth-failure.log`.

`MEMORY_INIT_PARAM="0"`, `MEMORY_INIT_FILE="none"` and `USE_MEM_INIT=1` request
native zero initialization. XPM treats the zero/empty init-param sentinel specially;
the nonzero inline-init 4 Kbit restriction is not a blanket ban on zero-initialized
larger arrays. The block_zero case exercises a 32 Kbit array. Synthesized memory
INIT fields were inspected: all 16 RAM32X1S INIT fields in init_zero and all 144
RAMB36E2 INIT/INITP fields in block_zero are zero (build/p2/zero-initialization-review.txt).

### 5.2 Build and simulation integration

Bender 0.32.1 native `override_files` was tested within this package. Default and
explicit Generic selection retain the Generic RAM; Xilinx replaces exactly that
file and retains the shared package. Adding the normal-test target adds only its
TB. Actual lists are in `build/p2/sources/`. Cross-package basename collision and
mutually exclusive backend selection remain documented consumer responsibilities.

Slang 11.0.0+7ddf4059f analyzes the real installed XPM memory and CDC sources.
Both Xilinx design and normal-test lint pass without warnings, stubs or unresolved
module waivers. The same source files are compiled directly with VCS; XSim uses a
Bender-derived PRJ file, then separate xvlog, xelab and xsim stages. Vivado synthesis
uses its native XPM library. `XILINX_VIVADO` may specify an installation; otherwise
the scripts locate it from `vivado` on PATH. All Vivado executables must match it.

VCS W-2024.09-SP1 and XSim 2024.2 both return status zero for the tested SV `$fatal`
terminations. VCS's finish record and XSim's `$finish called at time` record differ;
the runner requires each tool's fatal/finish records plus the expected FTL ID.
XSim's initial runner mismatch was a flow defect, not a successful negative test.
All negative operation cases must also show the trigger marker. Generic retains
VCS/Verilator and its separate VCS X diagnostics. File-content negatives remain
Generic-only; rejecting INIT_FILE does not count as validating file contents.

### Simulation execution results (2026-12-01)

| Backend / simulator | Normal | X diagnostics | Negative | Valid read comparisons |
| --- | --- | --- | --- | ---: |
| Generic / VCS W-2024.09-SP1 | 7/7 PASS | 2/2 PASS | 19/19 PASS | 151 |
| Generic / Verilator 5.054 | 7/7 PASS | Not applicable | 16/16 PASS; 3 X cases not applicable | 151 |
| Xilinx / VCS W-2024.09-SP1 | 13/13 PASS; 2 original cases unsupported | Generic-only | 19/19 PASS | 6422 |
| Xilinx / XSim 2024.2 | 13/13 PASS; 2 original cases unsupported | Generic-only | 19/19 PASS | 6422 |

All 115 applicable runs passed; the two unsupported original Xilinx cases are not
included in the pass count. Per-case diagnostic IDs and completion markers were
reviewed; `build/p2/simulation-results.json` records the inventory. Mixed-mask checks
increase the Generic read comparison count from the earlier 147 to 151 per tool.
Negative TB line wrapping was adjusted after the runs; Verible token comparison
confirmed whitespace-only equivalence. Generic package and implementation sources
remain unchanged. Format-check and design/normal-test lint pass for both backends.

Tool versions: Bender 0.32.1, Slang 11.0.0+7ddf4059f,
Verible v0.0-4302-gc6b29d62, Vivado/XSim 2024.2 build 5239630,
VCS W-2024.09-SP1_Full64 and Verilator 5.054. VCS and Vivado flows ran outside
the agent sandbox. See `build/p2/tool-versions.txt`, per-case simulator banners
and source hashes for the local environment. Tests are deterministic (no random seed).

### 5.3 Synthesis scope and evidence

Target: `xcku040-ffva1156-2-e`, Vivado 2024.2, out-of-context synthesis.
The harness exposes all DUT inputs and outputs without extra datapath state.
The test clock is 10 ns with 2 ns input/output delays. Reports include utilization,
primitive cells, native BRAM output-register properties, timing, check_timing,
clocks, exceptions, synthesized Verilog and a checkpoint. The flow rejects black
boxes and checks actual BRAM/LUTRAM cells for explicit resource requests.

The first block_latency2 run mapped to two RAMB36E2 with DOA_REG=1 and no external
FFs. Vivado recognizes the constant invalid-configuration `$fatal` branch during
synthesis and reports `Synth 8-6058` with the FTL diagnostic; it is not discarded
as a simulation-only assertion. Representative rejection cases are in the explicit
synthesis case list. No arbitrary compilation failure is treated as rejection.

The synthesis clock has no placed clock-source location (`HD.CLK_SRC`); Vivado
reports Timing 38-242. Timing here excludes final clock-tree/routing effects and
is only a constrained post-synthesis estimate. No place-and-route, routed signoff,
CDC/RDC deployment analysis or board verification was executed.

### Synthesis execution results (2026-12-01)

All 13 legal cases synthesized successfully on the stated part. These counts come
from `report_utilization -hierarchical`, not raw hierarchical RAM object counts
(which can include both macro objects and their internal RAMS32 cells).

| Case | RAMB36 | RAMB18 | LUTRAM LUTs | Logic LUTs | FFs | WNS (ns) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| baseline | 0 | 0 | 32 | 1 | 32 | 7.202 |
| non_power_of_two | 0 | 0 | 64 | 18 | 32 | 7.158 |
| byte_write | 0 | 1 | 0 | 0 | 0 | 6.712 |
| latency_2 | 1 | 0 | 0 | 0 | 0 | 7.322 |
| init_zero | 0 | 0 | 16 | 1 | 32 | 7.218 |
| block_word | 1 | 0 | 0 | 0 | 0 | 6.598 |
| block_byte | 1 | 0 | 0 | 0 | 0 | 6.583 |
| block_latency2 | 2 | 0 | 0 | 0 | 0 | 7.376 |
| distributed_word | 0 | 0 | 32 | 1 | 32 | 7.202 |
| distributed_latency2 | 0 | 0 | 32 | 1 | 64 | 7.202 |
| block_zero | 1 | 0 | 0 | 0 | 0 | 7.376 |
| distributed_byte | 0 | 0 | 32 | 20 | 64 | 7.234 |
| block_nine | 1 | 0 | 0 | 0 | 0 | 7.376 |

TNS and THS are 0.000 ns for all cases. Estimated WHS ranges from 0.098 to
1.936 ns. Every check_timing category reports zero issues, with no unresolved
black boxes, synthesis errors or critical warnings. Normal warnings are reviewed
below. These are post-synthesis estimates at 10 ns, not routed results or a claimed Fmax.

The explicit BLOCK cases use only BRAM storage; latency-2 BLOCK cases use native
output registers, with no soft FFs. Distributed configurations use LUTRAM plus
one data-register stage per cycle of read latency (32 or 64 FFs for 32-bit data).
That synchronous LUTRAM adaptation is inside XPM and its cost is explicit here.
The non-power-of-two depth-17 case is split into banks by synthesis, accounting
for additional LUTRAM and address-selection logic. The distributed byte-write
netlist's 20 logic LUTs implement native input/enable gating (including data AND
ena and lane write enables), not a read-modify-write or forwarding datapath.
No wrapper-level feature emulation was introduced.

Five synthesis negatives also passed: invalid_depth, unsupported_depth,
unsupported_lane, unsupported_size and unsupported_init_file. Each returned status 1
with the intended FTL diagnostic in `Synth 8-6058`, followed only by the expected
parent-module synthesis failures (`8-6156`) and overall failure (`Common 17-69`).
No missing library, license failure, arbitrary syntax failure or crash counted as
successful rejection. See `build/p2/synthesis-rejections.json` and per-case logs.

Full reports are under `build/synth/ram_sp/xilinx/xcku040-ffva1156-2-e/<case>/`.
`build/p2/synthesis-results.json` records the reviewed resource/timing summary.

### Warning review

- VCS `LINX_KRNL`: host Linux 6.17.11 is outside this VCS release's listed support;
  complete local simulation is recorded, not vendor OS certification.
- XSim `43-3431`: inherited `CPATH` and `LIBRARY_PATH` are present; compilation and
  elaboration completed. Reproduction should retain or explicitly review this environment.
- Vivado `Synth 8-7129`: unused XPM port B, ECC/reset/sleep controls in the selected
  single-port/no-ECC configuration. These do not indicate unconnected public DUT ports.
- Vivado `Synth 8-6014`: XPM's unused enable pipeline register is removed with
  latency 2 and regcea tied high. Valid pending reads are exercised in both simulators;
  the retained output registers are inspected in the netlist.
- Vivado `Synth 8-7080`: the small design does not meet parallel synthesis criteria;
  this affects execution strategy, not mapping correctness.
- Vivado `12-180` in the initial baseline reports an empty optional cell query;
  subsequent flow queries use `-quiet`. This is not an unresolved black box.
- Vivado `Timing 38-242`: OOC clock-source location is unset; post-synthesis timing
  is an estimate, not routed clock-tree signoff. This limitation is retained explicitly.

### 5.4 Remaining work and engineering decisions

An isolated native XPM/XSim probe used a 4-word distributed array and a 2-word
`short.mem`. It completed without rejection, returning 11, 22, X, X at the four
addresses. Evidence: `build/p2/experiments/native-init-file/{probe.sv,short.mem,run.sh,sim.log}`.
This demonstrates that passing a file directly to XPM does not enforce FTL's exact
word-count contract. It is an exploratory native test, not a passing FTL INIT_FILE test.

INIT_FILE remains unsupported within P2's permitted scope: portable word-count,
word-width and digit validation, staging/extension conversion, and actual XPM
synthesis ingestion have not been implemented or qualified. Candidates for a
future engineering decision are a release-specific validated file-staging flow,
or continued explicit rejection. Neither a relaxed file contract nor silent zero
substitution is acceptable. No public API/architecture decision was needed for
the implemented NONE/ZERO scope.

Qualification of other devices, tool releases and untested combinations, full
physical implementation, and cross-dependency source isolation remain outside
this result. Raw evidence is ignored under build/ and must be retained separately.

## References

Use the release-specific versions matching the local toolchain:
- [AMD UltraScale architecture libraries (UG974)](https://docs.amd.com/r/en-US/ug974-vivado-ultrascale-libraries)
- [AMD Vivado synthesis (UG901)](https://docs.amd.com/r/en-US/ug901-vivado-synthesis)
- [AMD Vivado logic simulation (UG900)](https://docs.amd.com/r/en-US/ug900-vivado-logic-simulation)
- [Bender](https://github.com/pulp-platform/bender)
