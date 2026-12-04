# P3 — Workflow Consolidation Specification

Status: initial P3.1–P3.3 source changes submitted for local validation; compatibility experiments and full regression pending.
Baseline: [P2 qualification record](ram-sp-xilinx-plan.md), 2026-12-01.

## 1. Retrospective and objectives

P1 and P2 established a complete reference primitive: Generic and Xilinx implementations of ftl_ram_sp, native Bender overrides, shared contract-driven normal tests, four simulator/backend combinations, static analysis, formatting and Vivado synthesis qualification. P2 records 115 applicable simulation runs, 13 successful synthesis configurations and five expected synthesis rejections. Xilinx qualification is limited to the tested NONE/ZERO scope on xcku040-ffva1156-2-e with Vivado 2024.2; INIT_FILE and depth one are explicitly unsupported. No deployment qualification is implied.

The architecture and lightweight verification methodology are retained. P3 consolidates the proven workflow before adding further primitives. The main shortcomings are hard-to-maintain negative parameter selection, missing module-level user documentation, duplicated RTL/test checks, module-specific logic in common runners, duplicated simulation/synthesis case definitions and ambiguous result/toolchain semantics.

Read [AGENTS.md](../AGENTS.md), the relevant skills, [architecture](architecture.md), [development](development/development.md), [verification](verification.md) and [memory specification](memory.md). Those documents govern existing contracts. This specification defines P3 work and acceptance; candidate APIs and file layouts below are not frozen until tested. Do not change public primitive behavior or expand the Xilinx support envelope merely to facilitate refactoring.

## 2. Work packages

| ID | Work package | Priority | Completion |
| --- | --- | --- | --- |
| P3.1 | Workflow correctness | High | Explicit unsupported result, consistent Vivado installation, independent synthesis/mapping/timing outcomes |
| P3.2 | Test case organization | High | Parameterized negative top, module-owned case definitions, shared simulation/synthesis configuration |
| P3.3 | Primitive documentation | High | User-facing module README, public parameter/port comments, development convention |
| P3.4 | Common design utilities | High | Qualified static/dynamic checks and stable diagnostics |
| P3.5 | Common test utilities | High | Minimal comparison/reporting helpers, native error semantics and self-tests |
| P3.6 | Reference refactoring | High | Migrate both RAM implementations and tests; complete regression |
| P3.7 | Agent skill refinement | High | Update human-readable conventions and skills from proven workflow |

Perform P3.1 first, then P3.2/P3.3 and utility development. Qualify utility mechanisms before migrating the reference module. Refine the skills after actual execution, not in anticipation of unimplemented APIs.

## 3. Workflow correctness (P3.1)

### 3.1 Result semantics

Distinguish PASS, FAIL, UNSUPPORTED, NOT_APPLICABLE, NOT_RUN and INFRA_ERROR in human-readable output and retained evidence. PASS requires actual execution and the applicable success or expected-rejection criteria. A bulk CASE=all run may skip explicitly unsupported/inapplicable cases, reporting names and reasons without counting them as passes. An explicitly selected unsupported/inapplicable case or unknown case must return non-success; do not report an empty selection as success. Missing tools, licenses, crashes and timeouts are infrastructure errors, not expected failures. A simple exit-code policy is sufficient; no elaborate status framework is required.

Exercise explicit unsupported Xilinx init_file/min_depth, invalid case names, inapplicable X diagnostics, bulk classification and actual successful cases. Ensure stale results cannot be mistaken for a new run.

### 3.2 Xilinx toolchain selection

Resolve one Vivado installation from explicit XILINX_VIVADO or the local vivado executable. Use that installation's actual vivado, xvlog, xelab, xsim and XPM sources consistently, including synthesis, lint and VCS library setup as applicable. Either invoke resolved absolute executables or enforce an equivalent verified PATH. Check required tools and source paths before execution; record the actual paths, versions and native source hashes. Reject inconsistent installations rather than silently mixing releases. Verify explicit root selection and default discovery, including a deliberately inconsistent PATH where feasible. No automatic tool installation or version manager.

### 3.3 Synthesis and timing outcomes

Report synthesis execution, resource mapping and timing/constraint review separately. Synthesis may succeed even when timing is violated. A synthesis success marker must not imply timing qualification. Check meaningful constrained paths, actual clock period, constraint completeness and applicable setup/hold results (WNS/TNS, WHS/THS); record MET, VIOLATED or NOT_ASSESSED for timing, with reasons. A performance-estimation run may retain successful synthesis with negative slack, but must not claim timing MET or qualification. Specify how the Make goal communicates this distinction. Test a timing violation using a real constrained run or a clearly labeled result-classification fixture, and retain actual OOC evidence. Preserve existing black-box and explicit resource checks, with human review of netlist, storage mapping and warning reports. Do not equate OOC timing with routed signoff.

## 4. Test case organization (P3.2)

Replace ftl_ram_sp_param_negative_tb's TEST_CASE-dependent nested conditional parameter definitions with a small parameterized top that forwards configuration values directly to the DUT (including enum conversion and guarded widths where needed). The external case definition selects invalid static parameters, expected diagnostic and expected failure stage. A new ordinary parameter-negative case should not require modifying the TB source. Keep expected terminating failures isolated in separate processes.

Operation-negative tests may retain a small selector because they describe different stimulus sequences. Named cases/tasks selected by a runtime plusarg are preferred when this improves readability, but migration from the current selector is medium priority and must not complicate the runner. Preserve the trigger marker and expected termination checks.

Move explicit module-specific case data into the module's tests directory (for example tests/cases.sh or tests/cases/*.sh). Keep reusable shell execution, tool invocation, source resolution and result checking in scripts/. Share the same configuration definition for a named normal case used in both simulation and synthesis. Case metadata includes name, static parameters, optional stimulus selector, applicability, expected result/stage/diagnostic and synthesis applicability where appropriate. File fixtures and module-specific stimulus remain module-owned. Retain existing meaningful case names and documented Make entry points where practical.

Use simple explicit lists and shell functions/data; do not create a general matrix engine, YAML DSL, automatic discovery, simulator plugin framework or scheduler. Python is only for genuinely complex data processing, not simple subprocess orchestration. Bender remains the source-list authority. Minimize abstractions until additional primitives demonstrate a need.

## 5. Primitive documentation (P3.3)

Create modules/ram_sp/README.md as the first module datasheet. Every future public primitive shall have an analogous user-facing README, proportionate to complexity. Include module name and purpose; parameter types/defaults/units/constraints; port direction/width/meaning; operation and timing contract; backend capabilities, restrictions and tested configurations; example instantiation; limitations; links to authoritative specifications and verification evidence.

For WRITE_GRANULARITY, explain positive divisor semantics, WE_WIDTH, lane-to-bit mapping, full-word default, and concrete 32-bit word/8-bit lane examples. Distinguish Generic functional legality from Xilinx's full-word/8/9-bit accepted envelope and actually tested configurations. Explain that unsupported combinations must be rejected; no claim of exhaustive qualification. Document INIT_FILE and depth-one Xilinx limitations, RESOURCE requirements, read response validity and latency 1/2. Include an example that can be used with the documented backend scope.

Add concise English comments to public parameters, derived localparams and ports in both implementations. Keep declarations and comments consistent, and link to module README for detailed backend support. Do not alter public signatures. Root README links to each implemented primitive. Global specifications remain authoritative; module README is the user-facing contract summary and tests/README.md remains the verification plan/results. Update development conventions to require this structure after implementation.

## 6. Common design utilities (P3.4)

Introduce a minimal vendor-independent common header (candidate common/design/ftl_assert.svh). Use FTL-prefixed macro names and include guards, explicit Bender include paths and portable diagnostic conventions. Do not add vendor selection macros or module-specific rules to the shared header. Concrete conditions and stable diagnostic IDs remain owned by primitives.

Candidate interfaces:

| Macro | Purpose |
| --- | --- |
| FTL_PARAM_CHECK(NAME, COND, ERR_MSG) | Static parameter/configuration rejection |
| FTL_ASSERT_FF(NAME, CLK, ENABLE, COND, ERR_MSG) | Simple clocked check when enabled |
| FTL_PROC_CHECK(NAME, COND, ERR_MSG) | Mandatory procedural legality check; never disabled |
| FTL_ASSERT_PROC(NAME, COND, ERR_MSG) | Optional immediate procedural assertion |
| FTL_ASSERT(NAME, CLK, DISABLE_COND, PROP, ERR_MSG) | Concurrent property with explicit disable condition |
| FTL_ASSERT_COMB(NAME, COND, ERR_MSG) | Settled combinational check, candidate deferred immediate assertion |

Names and signatures are candidates. No legacy aliases are needed. Use meaningful named scopes, stable IDs, message, location/time where appropriate. A condition that is unknown shall not silently pass a check that requires a definite true result. Document enable-X behavior explicitly; use separate known-control checks where required. ENABLE is not necessarily a reset; concurrent disable iff abort semantics differ from a clocked enable. Do not insert hardware state or alter sampling behavior through a helper.

### 6.1 Static check experiment

Compare direct generate elaboration $error, direct generate elaboration $fatal, and the proven invalid generate branch containing initial $fatal. Test legal and illegal configurations with Slang, VCS, Verilator, XSim and Vivado synthesis as applicable. Record actual rejection stage, diagnostic, termination/exit behavior and legal branch success. Select the simplest reliable mechanism; do not replace the existing qualified mechanism until evidence supports it.

A check macro does not replace structural generate guards needed to prevent malformed dimensions or illegal native instantiation. Preserve static rejection through synthesis; static checks must never be disabled by a dynamic assertion switch. Verify guarded invalid parameters including zero dimensions and unsupported native configurations.

### 6.2 Dynamic check experiment

Qualify clocked and procedural helpers first. Evaluate concurrent SVA and deferred immediate assert final with the installed tool versions, including delta-cycle settling and disable behavior. If a form is not reliably supported, document it and defer that form rather than silently weakening required checks or introducing broad compatibility workarounds.

Runtime caller-contract violations that currently terminate (for example illegal active address or unknown active controls) retain fatal behavior and diagnostic IDs. Internal invariants default to fatal unless a deliberate nonfatal diagnostic is justified. Synthesis excludes simulation-only runtime checks through a proven mechanism; do not rely on an unverified macro definition. A namespaced optional dynamic assertion-off control may be introduced only if its behavior is consistent and documented. It must not disable static or initialization legality checks. Qualification runs keep applicable runtime checks enabled.

## 7. Common test utilities (P3.5)

Introduce small shared test helpers under common/tests/ (candidate ftl_test.svh and, only if useful, ftl_test_pkg.sv). These are test-only sources/headers, never included by ordinary consumers. Reuse basic checks, diagnostics and completion reporting, not module-specific scoreboards, clocking, stimulus or base classes. GoogleTest/pytest are conceptual references for concise checks and useful actual/expected diagnostics, not frameworks to port.

### 7.1 Native fatal and nonfatal semantics

Prefer SystemVerilog's native severity tasks rather than reimplementing an error-counting framework:

- Nonfatal EXPECT checks call $error on failure, allowing subsequent stimulus/checks to execute when the simulator supports continuation with the selected options.
- Fatal ASSERT checks call $fatal(1, ...) and terminate the simulation immediately.
- Use simulator-native error summaries/counts and runner evidence where reliable. Do not implement a parallel global failed-expect counter by default. A lightweight explicit failure flag or counter is a fallback only if experiments establish that native diagnostics cannot reliably support completion classification across the required tools; document why it is necessary.
- Successful completion of stimulus is not proof of test success. The runner must reject a normal test if any unexpected $error, $fatal, failed assertion or other disqualifying error occurred, even when the process exits zero or prints a completion marker. A completion marker must have an unambiguous meaning; if it only denotes end of stimulus, do not label it PASS. Final PASS is awarded only after checking completion, native diagnostics and tool outcome.

VCS is expected to support nonterminating $error and native error reporting, but its actual behavior, error limit and exit status depend on the installed release/options. P2 already showed zero exit status after $fatal in VCS and XSim. Do not assume $error continues or counts errors identically in Verilator or XSim.

Before selecting implementation details, run isolated probes on VCS W-2024.09-SP1, Verilator 5.054 and XSim 2024.2 (or record the actual replacement versions). Verify:

| Probe | Required observation |
| --- | --- |
| Clean test with completion | No errors; runner PASS |
| One $error followed by marker and normal finish | Whether execution continues, severity record, error count/summary, process status; runner FAIL |
| Multiple $error calls | Continuation, count accuracy, error-limit behavior and option effects; runner FAIL |
| $fatal followed by unreachable marker | Immediate termination; diagnostic, exit status, finish record; no later marker |
| Failed immediate/concurrent assertion where supported | Native severity and termination behavior with selected options |
| Error plus apparently successful completion, zero status if observed | Never classified PASS |
| Expected nonterminating error | Intended diagnostic/count and later marker checked, no unrelated failure |
| Timeout/crash/unrelated error | Not accepted as successful negative or normal case |

Record exact invocations, relevant error-limit/severity options, actual tool versions, output records, continuation behavior and exit status. Test default and any proposed explicit options. If a tool treats $error as fatal, first investigate a supported setting that preserves error severity while permitting continuation. Never globally suppress error reporting to achieve continuation. If portable nonfatal behavior cannot be established, explicitly document tool-specific limitations and choose a minimal fallback or defer nonfatal helpers; do not claim identical semantics without evidence. The fatal API and current negative regression must remain reliable.

Use actual native error records or a rigorously tested diagnostic parser rather than assuming that a substring or return code is universally reliable. Preserve the distinction between deliberate utility self-test errors and unexpected errors in ordinary DUT tests. No dependency on proprietary simulator error-count APIs in portable HDL unless justified and isolated.

### 7.2 Minimal test API

Candidate names:

| API | Behavior |
| --- | --- |
| FTL_TEST_EXPECT_TRUE | Definite true required; nonfatal failure |
| FTL_TEST_EXPECT_EQ | Known-value equality; nonfatal failure |
| FTL_TEST_ASSERT_TRUE | Definite true required; fatal failure |
| FTL_TEST_ASSERT_EQ | Known-value equality; fatal failure |
| FTL_TEST_EXPECT_EQ_4STATE / FTL_TEST_ASSERT_EQ_4STATE | Exact 0/1/X/Z comparison for diagnostics tests |
| Completion/reporting helper | Explicit end-of-test evidence, optional check count |
| Watchdog helper | Simulation-time timeout; retain runner wall-clock timeout |

Implement only useful helpers. Native severity tasks should remain visible in the failure path. A package is optional for genuinely shared typed reporting/state; avoid fixed int/longint data comparison arguments that truncate arbitrary-width RTL data or lose four-state values. Macros or equivalent type-preserving mechanisms should preserve operand width and avoid repeated side-effectful evaluation; document operand restrictions if necessary. Known-value comparison must reject unknown values rather than allowing an X condition to pass. Exact four-state equality may intentionally match X/Z and is for appropriate simulators. Document sizing/signedness expectations; comparisons must not add timing controls or change the TB sampling region. Include expected/actual values, message, time and source location when feasible.

Nonfatal checks are for independent observations where continued execution is useful; use fatal checks for invalid test state, corrupted reference model or errors that make subsequent checks meaningless. Do not turn all existing fatal checks into nonfatal ones simply to use a new helper.

### 7.3 Utility self-verification

Add small independent test cases under tests/integration/ (or another documented shared-utility test location). Exercise static legal/rejection mechanisms, dynamic enable/disable, expected unknown conditions, clocked/procedural checks, applicable concurrent/deferred checks, clean completion, native nonfatal continuation and fatal termination. Check data comparisons at 1, 32, 128 and 512 bits (including high-bit-only mismatch), four-state X/Z patterns and ordinary known-value comparisons. Verify failure results cannot masquerade as passes. Use the required applicable tool pairs and record unsupported forms. Test-only helpers must not enter design source lists. Avoid creating a general verification framework.

## 8. Reference migration and regression (P3.6)

Apply qualified common utilities to both Generic and Xilinx ftl_ram_sp and shared tests. Preserve the public declaration (apart from comments), functional contract, response timing, stable existing diagnostic IDs, strict Generic initialization checking, Generic X behavior, Xilinx native XPM mapping and unsupported configuration policy. Do not force both backends into identical internal validation structure if their tool requirements differ. Keep the refactor minimal; no new memory feature.

Run the complete P2 baseline again after semantic/structural changes: Generic VCS 28 and Verilator 23 runs; Xilinx VCS 32 and XSim 32 runs (115 applicable total), 13 legal synthesis cases and five expected synthesis rejections on the established part/tool version. Also run new workflow and utility self-tests. If a new static mechanism changes rejection stage, explicitly update expected stage and demonstrate equivalent rejection; do not silently drop a baseline case. Record actual results rather than relying on prior qualification. Compare BRAM/LUTRAM/FF/logic mapping, native output registers and timing reports with P2; explain any differences and reject unintended wrapper hardware growth or changed resource category. Record any unavailable tools as pending, not pass.

## 9. Documentation and skills (P3.7)

After implementation and experiments, update development/development.md and verification.md (and architecture.md only where clarification is needed) with the established module documentation requirement, common check/test mechanisms, native severity/result rules, case ownership and actual Make workflow. Update root README and module test plan with actual outcomes and limitations. Preserve P2 as a historical baseline; record P3 results and unresolved risks in this document or a clearly linked qualification record.

Refine design and verification SKILL.md with proven commands, utility usage, static-vs-runtime checks, tool-specific diagnostic behavior, case organization, resource and timing evidence, and known failure modes. Keep AGENTS.md concise; do not duplicate technical contracts in skills. Update it only if navigation or workflow selection changes.

## 10. Risks and acceptance

| Risk | Resolution evidence |
| --- | --- |
| R-P3-01 Static elaboration checks differ across tools or bypass synthesis | Positive/negative probes, named diagnostics, reliable stage and synthesis rejection |
| R-P3-02 Native $error terminates or returns misleading status/count | Cross-tool probes, explicit options/limitations, tested runner classification |
| R-P3-03 Shared check truncates wide operands or loses X/Z | Wide and four-state utility self-tests |
| R-P3-04 Macro changes sampling or disables required checks | Clock/enable/settling tests; static checks remain active; regression |
| R-P3-05 Shared headers or test package leak into consumer builds | Inspect resolved source/include lists and compile actual consumer design |
| R-P3-06 Refactoring alters native resource mapping or response semantics | Full P2 regression and netlist/resource comparison |
| R-P3-07 Case lists diverge or unsupported results appear successful | Single configuration source; explicit selection/bulk result tests |
| R-P3-08 Mixed tool installations or stale evidence undermine reproducibility | Actual tool path/version records; mismatch and repeated-run checks |
| R-P3-09 Over-generalized helpers increase maintenance | Minimal interfaces, real ram_sp migration, no speculative framework |

P3 acceptance checklist:

- Workflow correctness fixes are implemented and exercised.
- Negative static cases are directly parameterized; module-owned cases share applicable simulation/synthesis configurations.
- Module README and public interface comments are complete and consistent.
- Common static/dynamic checks and test helpers pass applicable self-tests; native severity compatibility and limitations are recorded.
- No false PASS on nonfatal error, fatal error, unsupported explicit selection or infrastructure failure.
- Actual tool paths/versions are consistent; synthesis/mapping/timing outcomes are distinct.
- All original 115 applicable simulation runs and 13 legal + 5 rejection synthesis cases are rerun successfully, with additional P3 tests recorded separately.
- No unexplained contract, diagnostic or physical mapping regression; retained evidence identifies source revisions and tool versions.
- Human-readable documentation and both skills describe implemented, verified workflows.

Partial implementation is allowed, but do not close P3 if a required acceptance item is unverified. Native nonfatal or optional assertion forms may be explicitly deferred if tool evidence warrants it and the core test/result contract is preserved.

## 11. Deferred scope

Do not implement Xilinx INIT_FILE or depth-one support, new primitives, general parameter sweep engines, interface extraction/generation, automated backend/dependency isolation, hosted CI, formal/coverage infrastructure, full deployment qualification or a UVM-like framework during P3. Operation-negative selector migration is optional if existing organization remains clear. Expand beyond the reference module in P4 after P3 acceptance.

## 12. Initial implementation handoff

The first source changes cover module documentation and public interface comments, direct parameter-negative overrides, a module-local shared case inventory, explicit non-success for selected unsupported cases, and consistent Vivado executable selection. The synthesis flow reports separate synthesis/mapping outcomes and setup/hold slack; positive slack is deliberately NOT_ASSESSED until constraint completeness and aggregate timing are reviewed. This is an interim implementation, not complete P3.1 qualification.

The local Agent shall first review the changes and execute shell syntax/selection checks, format/lint, parameter override tests in all applicable simulators and synthesis case verification. Confirm the five synthesis rejection cases, source path/version consistency and timing status for both positive and negative slack. Complete timing/constraint reporting and any remaining result/evidence classification requirements. Compare the new case inventory with P2; preserve all 115 simulation and 18 synthesis cases. No EDA execution is claimed for this handoff.

P3.4 and P3.5 remain experiment-first work. In particular, do not replace the existing qualified static rejection mechanism or implement nonfatal EXPECT semantics before testing native tool behavior. P3.6 migration and P3.7 skill refinement follow those experiments and implementation. The existing DUT functional logic and public signatures remain unchanged.

## 13. Follow-up RTL check refactoring

The 2026-12-03 follow-up removes the Xilinx CONFIG_ERROR conditional string chain. Both RAM implementations use independent FTL_PARAM_CHECK calls and named validity predicates shared with the structural generate guard. Native checks are gated by public legality, so a public parameter error does not also produce an unrelated native capability error. Multiple independent public failures may still report different first diagnostics. The Generic parser now uses FTL_PROC_CHECK for mandatory file checks; unlike optional FTL_ASSERT_PROC, this helper remains active when FTL_ASSERTION_DISABLE is defined. CHECK macros are mandatory; ASSERT macros may be disabled. No compatibility alias is needed for the interim name. The native macro mapping and public module declarations are unchanged.

The preceding repository commit f456707277d56fe5a1ed000043792799cac3b3d6 reports VCS, Verilator and XSim verification, but no synthesis in that commit. The follow-up source changes have not been executed with EDA tools. Rerun formatting/lint and the P3 regression, particularly all static rejection cases, Generic initialization negatives with assertions both enabled and disabled, and Xilinx synthesis rejections. Confirm that disabled optional runtime assertions do not disable required file diagnostics, and that illegal configurations do not elaborate the native macro. Record actual results and compare resource mapping with P2 before closing P3.

## References

- [P2 plan and qualification](ram-sp-xilinx-plan.md)
- [Memory specification](memory.md)
- [Development conventions](development/development.md)
- [Verification methodology](verification.md)
- [GoogleTest assertions](https://google.github.io/googletest/reference/assertions.html)
- [pytest assertions](https://docs.pytest.org/en/stable/how-to/assert.html)
- [OpenTitan assertion infrastructure](https://github.com/lowRISC/opentitan/blob/master/hw/ip/prim/rtl/prim_assert.sv)

Tool-specific severity behavior must be established from the installed simulator documentation and actual probes; reference-framework semantics do not establish SystemVerilog tool compatibility.
