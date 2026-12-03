---
description: "Use when: writing or reviewing SystemVerilog, UVM, or verification code for AISOC. Covers naming conventions, formatting, reusability, UVM best practices, assertion guidelines, and coding tips."
applyTo: "**/*.{sv,svh,svi,sva,inc,v}"
---

# AISOC Validation Coding Guideline

## 1. Naming Convention

### 1.1 Files & Directories

- Class-based SystemVerilog files: `*.svh`
- Modules/Interfaces: `*.sv` (use `<name>_intf.sv` for interfaces)
- SV packages: `<name>_pkg.sv` - must contain `package...endpackage`, not just includes
- Include files: `*.inc` (indicates it is not a compilation unit)
- Use proper prefix (SS name, die name) to identify purpose/category
- One class per file. Nested classes are acceptable only if not used outside the encapsulating class
- Do **not** use ``` `ifndef ```/``` `define ``` include guards on `.sv` package files or `.svh` class files - they are each compiled or included exactly once. Only use guards on shared define/macro files (`.inc`, `.svh` macro headers) that may be included multiple times

### 1.2 Structures & Variables

- Use **snake_case** for all names (e.g., `ras_err_cnt_fatal_memory`, not `rasErrCntFatalMemory`)
- Global structure types (packages, interfaces, classes, enums) must have representative names with proper prefix
- Enum names in packages must have proper prefix to avoid clashing across wildcard imports. When using legacy enums, qualify with `<pkg>::<enum>`
- Type suffixes:
  - `_t` - typedef
  - `_e` - enumerated type

### 1.3 Defines & Plusargs

- Use representative names to avoid clashing when composing multiple environments
- Beware of plusarg matching: `+ABC` on the command line will match `$test$plusargs("A")`

## 2. Formatting

### 2.1 Indentation

- **4-space indentation** is required. Configure your editor to replace tabs with 4 spaces
- Do not mix indentation styles

### 2.2 Comments

1. All major entities must have comments explaining their purpose. Same for important/tricky implementations
2. Remove obsolete commented-out code unless it serves as reference
3. Mark incomplete features with `FIXME` (not `TODO`) including author, e.g., `FIXME kxing`
4. Forces must include: author, date, reason (with HSD if available)
5. Separate temporary forces (workarounds) and permanent forces (bench manipulation) into distinct files with proper headers

### 2.3 Coding Structure

#### begin-end placements

- `begin` may be on the same line as the condition or on a dedicated line - but **do not mix styles**
- Code inside `begin/end` must be properly indented
- Name long or complicated blocks:

```systemverilog
if (a == b) begin : condition_A
    ...
end : condition_A
```

#### Lines

- One declaration or statement per line
- Use parentheses for Boolean conditions to avoid operator precedence mistakes:

```systemverilog
// Bad
if (A == B && B > C*2 || B > D**2+1) begin

// Good
if ((A == B && B > C*2) || (B > D**2+1)) begin
```

## 3. Reusability

- Reusable code belongs in `uvm_env` and below. No hierarchical paths allowed
- Hierarchical paths are allowed in `uvm_test`. Use a common file to define hierarchical paths
- For "Dynamic Test Loading", the test must be in a package (no hierarchical paths)

### 3.1 Classes

- Order members: **public** -> **protected** -> **local**
- Author must identify `local`/`protected` members instead of making everything public
- Protected/public APIs should be `virtual` for inheritance
- Use `extern` functions, especially for public/protected functions

### 3.2 UVM Phases

- **Test classes** (`uvm_test` derivatives) must use UVM run-time phases (`reset_phase`, `configure_phase`, `main_phase`) instead of `run_phase`. Use virtual task hooks for each phase that derived tests override:
  - `reset_phase` - assert/deassert resets, wait for clock stabilization
  - `configure_phase` - program straps, load initial register configuration
  - `main_phase` - run the primary test stimulus (virtual sequence)
  - Each phase raises/drops its own objection. Derived tests override the relevant phase task(s).
- Run-time phases should be used **only** in tests - not in UVCs
- UVCs (drivers/monitors) must use `run_phase` only

### 3.3 Constraints

- Split absolute constraints and overwritable constraints into separate constraint blocks
- Fine-grain constraint blocks so they can be individually disabled/overwritten
- Avoid unnecessary soft constraints - review them to prevent over-constraining
- Manage complexity with:
  - `pre_randomize()` to preset variables
  - `post_randomize()` for heavy arithmetic
  - Multi-step randomization

```systemverilog
constraint c_valid {
    pkt_len == data.size;
    pkt_len <= 256;
}
constraint c_reasonable_pkt_len {
    pkt_len <= 128;
}
```

### 3.4 Sequence

- Define random variables to guide `body()` behavior; inheriting sequences add constraints
- Split `body()` into multiple virtual sub-tasks for override

### 3.5 Macros

- No hardcoded values; use macros, especially for values used in multiple places
- Naming convention: `SOC_<DOMAIN>_<FUNCTION_DESCRIPTOR>` (e.g., `SOC_HBMSS_NUMCHANNELS`)
- All macros in **UPPERCASE**
- Macro files must have header guards:

```systemverilog
`ifndef __YOUR_FILE_NAME_IN_UPPER_CASE__
`define __YOUR_FILE_NAME_IN_UPPER_CASE__

...

`endif // `ifndef __YOUR_FILE_NAME_IN_UPPER_CASE__
```

- Macro files should only contain defines. Use packages for enums/structures

## 4. Packages

- Don't create too many packages - typically one or two per VIP
- Split a package only if inter-dependency requires it
- Package files must be named `<name>_pkg.sv` and contain `package...endpackage`

## 5. Modules & Interfaces

### 5.1 Package Importing

- Import packages **inside** the module/interface to avoid cross-file naming conflicts
- For port list references, use inline import syntax:

```systemverilog
module test import param_pkg::*; #(parameter DW = DATA_WIDTH) (
    input logic [DW-1:0] data
);
```

### 5.2 Modports

- **Not recommended** in practice - adds complexity that usually outweighs the benefits

### 5.3 Parameterizing Interfaces

- Use the "Upper Hierarchy Reference" pattern instead of direct parameterization:

```systemverilog
interface param_intf #(parameter DATA_WIDTH = 32);
endinterface

interface prot_intf();

    localparam DW = param.DATA_WIDTH; // Upper Hierarchy Reference
endinterface

module intf_wrapper #(parameter DATA_WIDTH = 64);
    param_intf #(DATA_WIDTH) param();
    prot_intf prot();
endmodule
```

### 5.4 UVC Code Partition

- Signal-level handling should be coded inside interfaces (traditional Verilog style) for waveform-based debugging
- Group into smaller Verilog tasks; control their invocation from the UVM side

## 6. Message Reporting

### 6.1 UVM vs Non-UVM

- In UVM context: use ``` `uvm_* ``` macros (not `$display()` or `$monitor()`)
- In non-UVM reusable modules/interfaces: use `$info()`, `$error()`, `$fatal()`
- **Only** use ``` `uvm_error() ``` or `$error()` for error messages (for log scanner compatibility)

### 6.2 Verbosity

| Level | Usage |
|-------|-------|
| ``` `UVM_MEDIUM ``` | Default for most messages |
| ``` `UVM_LOW ``` | Important states (not in loops) |
| ``` `UVM_HIGH ``` | Debug detail |
| ``` `UVM_NONE ``` / ``` `UVM_DEBUG ``` | Rarely needed; use with care |

- Do **not** put `+UVM_VERBOSITY=<>` in listfiles - users specify it in regression commands

### 6.3 Message ID

- Use `get_type_name()` for ID in ``` `uvm_info ``` (not `get_name()`) to identify the exact class
- Use a **unique ID** per ``` `uvm_error ``` for easy demotion in negative tests:

```systemverilog
<report_obj>.set_report_severity_id_override(UVM_ERROR, <ID>, UVM_WARNING);
```

### 6.4 Stack Trace

- Call `$stack()` when a message is wrapped in a function called from multiple places

## 7. Timescale

- Explicitly specify timescale in every Verilog/Interface file or package - do not assume defaults
- Use time units with delays for timescale-agnostic code:

```systemverilog
#1us;
#(delay_us * 1us);
```

- Beware: if time precision is larger than 1ns, `always #1ns clk = ~clk;` becomes a zero-time loop
- **Passing `time` across compilation units**: `time` is just a 64-bit integer. Values are interpreted in the callee's timescale, not the caller's. This can cause subtle bugs

## 8. Misc Coding Tips

### 8.1 fork/join

- Always wrap `fork...join_any` + `disable fork` in a **guarding fork...join block**:

```systemverilog
task taskA();
    fork begin
        fork
            task1();
            task2();
        join_any
        disable fork;
    end join // guarding fork
endtask : taskA
```

### 8.2 Forces

Forces are generally temporary workarounds. Acceptable uses only:

- Corner-case RTL conditions for negative testing
- Speeding up sims (analog modeling bypass, counter rollover)
- Triggering TB conditions not yet supported by normal controls

All forces require sufficient comments and review.

- Avoid string-based force (`uvm_hdl_force`) when Verilog `force` works - facilitates signal tracing
- Use proper TB deposit/assignment for normal signal driving (not force)

### 8.3 Sanity Fatal Messages

#### randomize()

```systemverilog
if (!obj.randomize()) `uvm_fatal("RND", "Randomization failed")
```

#### $cast()

```systemverilog
$cast(objA, objB.clone());
if (objA == null) `uvm_fatal("CAST", "$cast() ends up with NULL pointer")
```

#### uvm_config_db

```systemverilog
uvm_config_db#(virtual my_intf)::get(this, "driver", "vif", vif);
if (vif == null) `uvm_fatal(get_type_name(), "vif ends up with NULL pointer")
```

- Always specify comprehensive `cntxt`/`inst_name` in `set`/`get` to avoid catching undesired paths

## 9. Save/Restore

- Process plusargs close to when they are actually needed (not in `new()` at time 0)
- Alternatively, wrap plusarg handling in a task and call it again upon restore to refresh results

## 10. Assertions

### 10.1 File/Directory Structure

- Keep assertions in **separate files** from RTL (e.g., `<DUT>.sva`)
- Include them from RTL guarded by ``` `SVA_OFF ```:

```systemverilog
// DUT.sv
module DUT();
`ifndef SVA_OFF
`include "DUT_assert.sva"
`endif
endmodule
```

### 10.2 Writing Assertions

- Use **standard SystemVerilog SVA syntax** - no custom assertion libraries or defines needed
- Keep assertions **simple**. Add assistant Verilog code if needed instead of complex SVA
- Do **not** call `$fatal()` or `$finish` inside assertions
- Handle odd conditions robustly (reset, clock gating, low power)
- Call `$assert()` with **precise scope**
- Group assertion control tasks in **one file** to avoid unintended overwriting

### 10.3 Formal Verification Ready

- Use synthesizable code as much as possible
- Separate `assume property` (external stimuli assumptions) from `assert property` (RTL behavior checks)

## 11. Using Hierarchical Paths

- Use a **central `.inc` file** to define paths instead of hardcoding
- Avoid string-based path access (errors only flagged at runtime)
- Use `virtual interface` in UVM context so path errors are caught at compile time

## 12. Using Force

- Document purpose, author, date, and HSD for every force
- Remove workaround forces promptly once RTL fix is available
- Do not use `force` for normal signal driving - use proper TB deposit/assignment
- Prefer Verilog `force` over string-based `uvm_hdl_force`