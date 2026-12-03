---
description: 'SOC RTL coding guidelines for Verilog/SystemVerilog design - covers readability, parameters, constructs, instantiation, and assertion'
applyTo: '**/*.sv, **/*.v, **/*.svp, **/*.vh, **/*.svh'
---

# SOC RTL Coding Guidelines

Comprehensive coding guidelines for Verilog/SystemVerilog RTL design to ensure code quality, maintainability, and synthesis/simulation consistency.

## 1. Readability and Maintenance

### 1.1 Code Behaviorally
- Stay at the highest level of abstraction possible
- Trust synthesis tools - they are very efficient

```systemverilog
// Good - behavioral style, let synthesis optimize
always_comb begin
    for (int i = 0; i < NUM_BYTES; i++) begin
        merged_data[i] = byte_en[i] ? new_data[i] : old_data[i];
    end
end

// Bad - gate-level thinking, manual structure
assign merged_data[0] = (byte_en[0] & new_data[0]) | (~byte_en[0] & old_data[0]);
assign merged_data[1] = (byte_en[1] & new_data[1]) | (~byte_en[1] & old_data[1]);
// ... repeated for every byte - error prone and hard to maintain
```

### 1.2 Comments
- Use plenty of comments that describe **what** the code does, not repeat the code itself
- Document all assumptions before you forget them
- Use `//` inline comments only - **never use `/* */` block comments**
- Block comments cannot be nested
- Hard to see commented sections in large code blocks

```systemverilog
// Good - inline comments describing intent
//------------------------------------------------------------------
// Round-robin arbiter with configurable number of requestors.
// Grant is held until the winner deasserts its request.
//------------------------------------------------------------------
always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        priority_mask <= '1;  // All requestors start with equal priority
    end else if (grant_vld && grant_rdy) begin
        priority_mask <= rotate_left(priority_mask);  // Advance fairness pointer
    end
end

// Bad - block comments and restating the code
/* This always block implements a round robin arbiter.
   It uses a priority mask to determine the next grant.
   On reset, the mask is set to all ones.
   When grant is valid and ready, the mask rotates left. */
always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        priority_mask <= '1;  /* set mask to all ones */
    end else if (grant_vld && grant_rdy) begin
        priority_mask <= rotate_left(priority_mask);  /* rotate mask left */
    end
end
```

### 1.3 Code Cleanliness
- **Remove commented-out code** - it clutters the file and can be retrieved from version control
- Tag incomplete functionality with `FIXME` in comments for easy tracking and automation

```systemverilog
// Good - clean code with FIXME for pending work
always_comb begin
    next_state = curr_state;
    case (curr_state)
        IDLE:    if (req_vld) next_state = ACTIVE;
        ACTIVE:  if (done)    next_state = IDLE;
        default: next_state = IDLE;
    endcase
end
// FIXME: Add timeout watchdog for ACTIVE state

// Bad - commented-out dead code left in
always_comb begin
    next_state = curr_state;
    case (curr_state)
        IDLE:    if (req_vld) next_state = ACTIVE;
        ACTIVE:  if (done)    next_state = IDLE;
        //RETRY: if (retry_cnt == '0) next_state = IDLE;  // removed in v2
        //       else next_state = ACTIVE;
        default: next_state = IDLE;
    endcase
end
// TODO: this was taken care of in the write logic and may need revert - need to verify
```

### 1.4 Naming Conventions
- Use descriptive, self-explanatory names for nets, ports, parameters, and modules
- **Do NOT change net names across hierarchy** - maintain consistency to aid traceability

```systemverilog
// Good - descriptive, self-explanatory names
logic                           fifo_push_en;
logic                           fifo_almost_full;
logic [COUNTER_WIDTH-1:0]       transaction_counter;
logic                           arbiter_grant_valid;

// Bad - cryptic abbreviations
logic                           f_p;
logic                           flag1;
logic [COUNTER_WIDTH-1:0]       cnt;
logic                           sig_a;
```

### 1.5 Signal Declarations
- **Declare all signals and variables explicitly** - do not rely on Verilog default types

```systemverilog
// Good - all signals explicitly declared with types and widths
logic                   req_valid;
logic [DATA_WIDTH-1:0]  req_data;
logic [ADDR_WIDTH-1:0]  req_addr;
req_opcode_t            req_opcode;

// Bad - relying on implicit 1-bit wire default
module my_mod (
    input  clk,       // implicit wire, no explicit type
    input  data,      // implicit wire, no explicit type
    output result     // implicit wire - could cause issues
);
```

### 1.6 Constants and Parameters
- **Do NOT use hard-coded values** in your code
- Use `parameter` or `localparam` for all constants
- Derived values must be computed from their source parameters

```systemverilog
// Good - parameterized with derived constants
parameter DATA_WIDTH = 1024;
parameter NUM_BANKS  = 2;
localparam BANK_WIDTH = DATA_WIDTH / NUM_BANKS;
localparam STRB_WIDTH = DATA_WIDTH / 8;

logic [BANK_WIDTH-1:0] bank_data [NUM_BANKS-1:0];
logic [STRB_WIDTH-1:0] byte_enable;

// Bad - hard-coded magic numbers
logic [511:0] bank_data_0;
logic [511:0] bank_data_1;
logic [127:0] byte_enable;  // Why 128? Where does this come from?
```

### 1.7 Formatting
- **Use only spaces for indentation** - never tabs
- This ensures consistent formatting across all editors

```systemverilog
// Good - consistent space indentation (4 spaces)
always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        counter <= '0;
    end else if (count_en) begin
        counter <= counter + 1'b1;
    end
end

// Bad - mixed tabs and spaces (looks aligned in one editor, misaligned in another)
always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        counter <= '0;      // tab + spaces = inconsistent
    end else if (count_en) begin
        counter <= counter + 1'b1;
    end
end
```

### 1.8 File Organization
- **One module per file**
- File name must match module name with proper extension
- Use proper file extensions:
    - `.sv` for logic and behavioral modules
    - `.svp` for packages

```
// Good
fifo_ctrl.sv        -> contains: module fifo_ctrl
round_robin.sv      -> contains: module round_robin
axi_types_pkg.svp   -> contains: package axi_types_pkg

// Bad
utils.sv            -> contains: module fifo_ctrl AND module round_robin  // two modules in one file
my_fifo.sv          -> contains: module fifo_controller                  // name mismatch
axi_pkg.sv          -> contains: package axi_types_pkg                   // wrong extension for package
```

### 1.9 Port Declarations
- Use **ANSI C style** port definitions - no need to repeat signal definitions
- **One port declaration per line** for cleaner code and easier commenting

```systemverilog
// Good - ANSI style, one port per line
module my_module #(
    parameter int DATA_WIDTH = 32
) (
    input  logic                  clk,       // System clock
    input  logic                  rst_n,     // Active-low reset
    input  logic [DATA_WIDTH-1:0] data_in,   // Input data bus
    output logic [DATA_WIDTH-1:0] data_out   // Output data bus
);

// Bad - old Verilog style, ports repeated in body
module my_module (clk, rst_n, data_in, data_out);
    parameter DATA_WIDTH = 32;
    input                   clk;
    input                   rst_n;
    input  [DATA_WIDTH-1:0] data_in;
    output [DATA_WIDTH-1:0] data_out;
    reg    [DATA_WIDTH-1:0] data_out;   // signal declared again as reg
```

## 2. Parameters and Macros

### 2.1 Avoid Macros
- **Do NOT use macros in synthesizable RTL**
- Macro scope depends on compilation order and can be redefined unpredictably
- Use `parameter` or `localparam` instead
- **Exception**: The following macros are allowed for specific purposes:
    - `IL_ASSERT_OFF` - Disable assertions globally
    - `IL_FPGA` - FPGA-specific code
    - `IL_EMUL` - Emulation-only code
    - `IL_DV_ONLY` - DV-specific use cases

```systemverilog
// Good - use localparam for constants
localparam int FIFO_DEPTH = 16;
localparam int ADDR_WIDTH = $clog2(FIFO_DEPTH);

logic [ADDR_WIDTH-1:0] wr_ptr;
logic [ADDR_WIDTH-1:0] rd_ptr;

// Bad - macros for constants in RTL
`define FIFO_DEPTH 16
`define ADDR_WIDTH 4

logic [`ADDR_WIDTH-1:0] wr_ptr;  // fragile: macro can be redefined elsewhere
logic [`ADDR_WIDTH-1:0] rd_ptr;
```

### 2.2 Constants Definition
- Use `parameter` for values that can change per instance
- Use `localparam` for values not intended to be changed
- **Be explicit with constant types:**

```systemverilog
// Good - explicit type
localparam logic [31:0] TAG = 32'hDEADBEEF;
localparam int unsigned DEPTH = 16;

// Bad - implicit type
localparam TAG = 32'hDEADBEEF;
```

### 2.3 Packages vs Include Files
- Use **packages** for shared items (types, functions, parameters)
- Packages must be included before modules, other packages, and interfaces
- Package files use `.svp` extension

```systemverilog
// Good - use a package for shared types and parameters
// File: axi_types_pkg.svp
package axi_types_pkg;
    localparam int unsigned AXI_ID_WIDTH   = 16;
    localparam int unsigned AXI_ADDR_WIDTH = 40;
    localparam int unsigned AXI_LEN_WIDTH  = 8;

    typedef struct packed {
        logic [AXI_ID_WIDTH-1:0]   id;
        logic [AXI_ADDR_WIDTH-1:0] addr;
        logic [AXI_LEN_WIDTH-1:0]  len;
    } axi_ar_t;
endpackage

// File: my_module.sv
module my_module
import axi_types_pkg::*;
(
    input axi_ar_t ar_req,
    // ...
);

// Bad - use `include for shared definitions
// File: axi_types.vh
// typedef struct packed { ... } axi_ar_t;  // no package scope

// File: my_module.sv
`include "axi_types.vh"  // fragile: compilation order dependent, no namespace
module my_module (
    input axi_ar_t ar_req,
    // ...
);
```

### 2.4 Package Include Guards
Always guard packages to prevent multi-inclusion:

```systemverilog
// Good - include guard prevents double-definition errors
`ifndef _AXI_TYPES_PKG_
`define _AXI_TYPES_PKG_
package axi_types_pkg;
    // Package contents
endpackage
`endif

// Bad - no include guard, will error on multiple inclusions
package axi_types_pkg;
    // Package contents
endpackage
// If this file is compiled twice, you get a redefinition error
```

### 2.5 Timescale Directive
- **Do NOT use `` `timescale ``** compiler directive
- Use `timeunit` and `timeprecision` instead - they are local to the module

```systemverilog
// Good
module my_module;
    timeunit 1ns;
    timeprecision 1ps;
    // ...
endmodule

// Bad
`timescale 1ns/1ps
module my_module;
```

### 2.6 Synthesizable Functions
Use these synthesizable SV functions for parameterization:
- `$clog2()` - ceiling log base 2
- `$bits()` - bit width
- Array functions: `$size`, `$left`, `$low`, etc.

```systemverilog
// Good - use synthesizable system functions
parameter int NUM_ENTRIES = 16;
localparam int ADDR_WIDTH = $clog2(NUM_ENTRIES);  // 4
localparam int DATA_BITS  = $bits(axi_ar_t);      // auto-computed from type

logic [ADDR_WIDTH-1:0] index;

// Bad - manually computing derived values
parameter int NUM_ENTRIES = 16;
localparam int ADDR_WIDTH = 4;    // manually computed - breaks if NUM_ENTRIES changes
localparam int DATA_BITS  = 64;   // manually counted struct bits - fragile
```

### 2.7 Generate Constructs
Use generate for elaboration-time constants:

```systemverilog
// Good - generate construct
if (RESET_EN) begin : gen_reset
    assign rst_n = rst_in_n;
end else begin : gen_no_reset
    assign rst_n = 1'b1;
end

// Bad - ternary operator for elaboration constants
assign rst_n = RESET_EN ? rst_in_n : 1'b1;
```

### 2.8 Generate Block Labels
- **Always label generate blocks** with unique names within the module
- Enables predictable elaboration names

```systemverilog
// Good - labeled generate blocks
generate
    if (ECC_EN) begin : gen_ecc
        ecc_encoder ecc_encoder_inst (.data_in(data), .ecc_out(ecc_bits));
    end else begin : gen_no_ecc
        assign ecc_bits = '0;
    end
endgenerate

// Bad - unlabeled generate blocks
generate
    if (ECC_EN) begin  // no label - unpredictable elaboration name
        ecc_encoder ecc_encoder_inst (.data_in(data), .ecc_out(ecc_bits));
    end else begin     // no label - hard to reference in constraints or debug
        assign ecc_bits = '0;
    end
endgenerate
```

### 2.9 Generate Loop Syntax (Verilog LRM 2005)
Follow proper syntax to avoid DFT shell errors:

```systemverilog
// Good
genvar level;
generate
    for (level = 1; level < (NUM_CLKS-1); level++) begin : gen_level
        rai_std_clk_or u_clk_or (
            .A(or_out[level-1]),
            .B(clks_out[level+1]),
            .Y(or_out[level])
        );
    end
endgenerate

// Bad - extra begin/end causes DFT errors
generate
    raigen_or  // <-- DO NOT USE
    begin : raigen_level
        for (level = 1; level < (NUM_CLKS-1); level++) begin : raigen_level
            // ...
        end
    end  // <-- REMOVE THIS
endgenerate
```

---

## 3. Verilog Constructs

### 3.1 4-State Types Only
- Use **4-state types only** for synthesizable RTL
- 2-state variables are too optimistic during X-prop simulations
- Be explicit when declaring enum types to ensure 4-state behavior

```systemverilog
// Good - 4-state types, X propagation works correctly
logic [DATA_WIDTH-1:0] data_reg;
typedef enum logic [STATE_WIDTH-1:0] {IDLE, ACTIVE, DONE, ERROR} state_t;  // explicit 4-state base
state_t curr_state;

// Bad - 2-state types hide X propagation bugs
bit [DATA_WIDTH-1:0] data_reg;                  // 2-state: X becomes 0, masking bugs
typedef enum {IDLE, ACTIVE, DONE, ERROR} state_t; // implicit int (2-state)
state_t curr_state;
```

### 3.2 Use `logic` Type
- Use `logic` instead of `wire` and `reg`

```systemverilog
// Good - use logic for all signals
logic                   valid;
logic [DATA_WIDTH-1:0]  data;
logic [DEPTH-1:0]       occupancy;

// Bad - old Verilog wire/reg style
wire                    valid;
reg   [DATA_WIDTH-1:0]  data;           // reg doesn't mean register
wire  [DEPTH-1:0]       occupancy;
```

### 3.3 No Delays
- **Do NOT use `#` delays** in synthesizable code

```systemverilog
// Good - no delays, clean synthesizable logic
always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        data_out <= '0;
    end else begin
        data_out <= data_in;
    end
end

// Bad - delays in synthesizable code (simulation only, ignored by synthesis)
always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        data_out <= #1 '0;
    end else begin
        data_out <= #1 data_in;   // causes sim/synth mismatch
    end
end
```

### 3.4 Equality Operators
- Only use `==` and `!=` equality operators
- **Never use `===` and `!==`** - they can cause simulation/synthesis mismatches

```systemverilog
// Good - standard equality (X propagates correctly)
always_comb begin
    if (opcode == OP_ADD) begin
        result = operand_a + operand_b;
    end
end

// Bad - 4-value identity operator (hides X bugs)
always_comb begin
    if (opcode === OP_ADD) begin  // matches even when opcode has X/Z bits
        result = operand_a + operand_b;
    end
end
```

### 3.5 Packed Data Types
- **Only use packed data types**
- Avoid unpacked types, especially across module interfaces/ports
- Packed types can be assigned and initialized in one statement

```systemverilog
// Good - packed multi-dimensional arrays
logic [NUM_BANKS-1:0][DATA_WIDTH-1:0] bank_data;      // packed: can assign as single vector
logic [NUM_BANKS-1:0][STRB_WIDTH-1:0] bank_strobe;

typedef struct packed {
    logic [AXI_ID_WIDTH-1:0]   id;
    logic [AXI_ADDR_WIDTH-1:0] addr;
    logic [AXI_LEN_WIDTH-1:0]  len;
} axi_req_t;

// Bad - unpacked arrays across interfaces
logic [DATA_WIDTH-1:0] bank_data [NUM_BANKS-1:0];      // unpacked: cannot pass across ports easily
logic [STRB_WIDTH-1:0] bank_strobe [NUM_BANKS];        // unpacked: no single-vector assignment
```

### 3.6 Automatic Functions
- Declare synthesizable functions as `automatic`
- Prevents simulation/synthesis mismatches

```systemverilog
// Good - automatic function, proper variable scoping
function automatic logic [PARITY_WIDTH-1:0] compute_parity(input logic [DATA_WIDTH-1:0] data);
    logic [PARITY_WIDTH-1:0] parity;
    for (int i = 0; i < PARITY_WIDTH; i++) begin
        parity[i] = ^data[i*8 +: 8];
    end
    return parity;
endfunction

// Bad - non-automatic function, shared static variables cause race conditions
function logic [PARITY_WIDTH-1:0] compute_parity(input logic [DATA_WIDTH-1:0] data);
    logic [PARITY_WIDTH-1:0] parity;  // static by default - shared across concurrent calls
    for (int i = 0; i < PARITY_WIDTH; i++) begin
        parity[i] = ^data[i*8 +: 8];
    end
    return parity;
endfunction
```

### 3.7 Explicit Function Inputs
- Always declare function inputs explicitly to avoid simulation/synthesis mismatch

```systemverilog
// Good - explicit input declarations
function automatic logic [DATA_WIDTH-1:0] swap_bytes(input logic [DATA_WIDTH-1:0] data);
    logic [DATA_WIDTH-1:0] swapped;
    for (int i = 0; i < NUM_BYTES; i++) begin
        swapped[i*BYTE_WIDTH +: BYTE_WIDTH] = data[(NUM_BYTES-1-i)*BYTE_WIDTH +: BYTE_WIDTH];
    end
    return swapped;
endfunction

// Bad - implicit input (inherits type from context, fragile)
function automatic logic [DATA_WIDTH-1:0] swap_bytes(data);
    logic [DATA_WIDTH-1:0] swapped;
    for (int i = 0; i < NUM_BYTES; i++) begin
        swapped[i*BYTE_WIDTH +: BYTE_WIDTH] = data[(NUM_BYTES-1-i)*BYTE_WIDTH +: BYTE_WIDTH];
    end
    return swapped;
endfunction
```

### 3.8 Always Blocks
- Use `always_ff` for sequential logic
- Use `always_comb` for combinational logic
- **Never use `always` or `always_latch`**

```systemverilog
// Good
always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        q <= '0;
    end else begin
        q <= d;
    end
end

always_comb begin
    result = a + b;
end

// Bad
always @(posedge clk or negedge rst_n) begin
    // ...
end
```

### 3.9 No Synthesis Pragmas
- **Do NOT use synthesis pragmas** (e.g., `// synopsys full_case`)
- They cause simulation/synthesis mismatches

```systemverilog
// Good - explicit default case, no pragmas
always_comb begin
    case (state)
        IDLE:    next_state = ACTIVE;
        ACTIVE:  next_state = DONE;
        DONE:    next_state = IDLE;
        default: next_state = IDLE;   // safe default for unmapped states
    endcase
end

// Bad - synthesis pragma hides incomplete case
always_comb begin
    case (state) // synopsys full_case parallel_case
        IDLE:    next_state = ACTIVE;
        ACTIVE:  next_state = DONE;
        DONE:    next_state = IDLE;
        // no default: simulation sees X, synthesis assumes "don't care"
    endcase
end
```

### 3.10 Default Case
- Include `default` case for all non-fully-specified case statements
- Guarantees simulation/synthesis/LEC consistency
- Note: Using `X` as default may increase LEC runtime

```systemverilog
// Good - always include default
always_comb begin
    case (sel)
        SEL_A:   out = a;
        SEL_B:   out = b;
        SEL_C:   out = c;
        default: out = '0;   // Always include default
    endcase
end

// Bad - missing default, out retains old value for unmapped sel
always_comb begin
    case (sel)
        SEL_A:   out = a;
        SEL_B:   out = b;
        SEL_C:   out = c;
        // no default: infers latch for unmapped values
    endcase
end
```

### 3.11 Case Statement Keywords
- **Do NOT use `unique`, `unique0`, or `priority`** keywords for case statements
- They can create simulation/synthesis mismatches

```systemverilog
// Good - plain case with explicit default
always_comb begin
    case (opcode)
        OP_ADD:  result = a + b;
        OP_SUB:  result = a - b;
        OP_AND:  result = a & b;
        default: result = '0;
    endcase
end

// Bad - unique/priority case creates sim/synth mismatch
always_comb begin
    unique case (opcode)          // simulator checks for overlap/completeness at runtime
        OP_ADD:  result = a + b;  // synthesis ignores the hint or interprets differently
        OP_SUB:  result = a - b;
        OP_AND:  result = a & b;
        default: result = '0;
    endcase
end
```

### 3.12 Wildcard Cases
- Use `case inside` for cases with wildcards
- **Never use `casez` or `casex`** - X and Z won't match 0 or 1 properly

```systemverilog
// Good
case (opcode) inside
    4'b1???: out = high_op;
    4'b0???: out = low_op;
    default: out = '0;
endcase

// Bad
casez (opcode)
    4'b1???: out = high_op;
endcase
```

### 3.13 Parentheses in Expressions
- Use parentheses to clarify intent instead of relying on operator precedence

```systemverilog
// Good - clear intent
assign a = (b & c) | d;

// Bad - relies on precedence knowledge
assign a = b & c | d;
```

### 3.14 Bitwise vs Logical Operators
- **Bitwise operators** for bitwise operations: `&`, `|`, `~`, `^`
- **Logical operators** for logical operations: `&&`, `||`, `!`

```systemverilog
// Good - correct operator usage
logic [MASK_WIDTH-1:0] mask;
logic                  enable;
logic                  valid;

assign masked_data = data & mask;            // bitwise AND on multi-bit
assign any_bit_set = |mask;                  // reduction OR
assign both_active = enable && valid;        // logical AND on single-bit conditions

// Bad - operators mixed up
assign masked_data = data && mask;           // logical AND on multi-bit: truncates to 1-bit!
assign both_active = enable & valid;         // works but misleading: suggests bitwise intent
```

### 3.15 SystemVerilog Literals
- Use SV literals `'0`, `'1`, `'x` instead of specifying width
- Prevents bugs when changing bus widths

```systemverilog
// Good
logic [WIDTH-1:0] data;
assign data = '0;       // All zeros
assign data = '1;       // All ones

// Avoid
assign data = {WIDTH{1'b0}};
```

### 3.16 Explicitly Size Constants
- Always size constants explicitly to show intent

```systemverilog
// Good
assign result = data + WIDTH'(1);

// Bad
assign result = data + 1;
```

---

## 4. Instantiation

### 4.1 Explicit Port Connections
- Use **explicit port references** - easier to trace and debug
- **Do NOT use `.*` implicit connections**
- SV shorthand `.portname` is acceptable when signal names match

```systemverilog
// Good - explicit connections
sync u_sync (
    .clk    (clk),
    .rst_n  (rst_n),
    .d      (data_in),
    .temp   (),                // Unused output - explicitly shown
    .q      (data_out)
);

// Good - shorthand when names match
sync u_sync (
    .clk,                      // Same as .clk(clk)
    .rst_n,                    // Same as .rst_n(rst_n)
    .d      (data_in),
    .temp   (),
    .q      (data_out)
);

// Bad - implicit connections
sync u_sync (.*);
```

### 4.2 List All Ports
- **List all ports** in instantiations, even unused ones
- Shows intent clearly and aids code understanding

```systemverilog
// Good - all ports listed, unused outputs explicitly empty
hl_arb_rr #(
    .A     (NUM_REQ),
    .WDT   (PAYLOAD_W)
) arbiter_inst (
    .clk                  (clk),
    .rst_n                (rst_n),
    .req_vld              (req_valid),
    .req_rdy              (req_ready),
    .req_data             (req_data),
    .req_rdy_speculative  (),            // unused - explicitly shown
    .grant_vld            (grant_valid),
    .grant_rdy            (grant_ready),
    .grant_data           (grant_data),
    .grant_id             (grant_id)
);

// Bad - unused ports omitted, unclear if intentional or forgotten
hl_arb_rr #(
    .A   (NUM_REQ),
    .WDT (PAYLOAD_W)
) arbiter_inst (
    .clk       (clk),
    .rst_n     (rst_n),
    .req_vld   (req_valid),
    .req_rdy   (req_ready),
    .req_data  (req_data),
    // req_rdy_speculative missing - omission or bug?
    .grant_vld (grant_valid),
    .grant_rdy (grant_ready),
    .grant_data(grant_data),
    .grant_id  (grant_id)
);
```

### 4.3 No Combinational Logic in Ports
- **Do NOT use combinational logic in port connections**
- Keep instantiations clean and simple
- Helps automation tools and prevents width mismatches

```systemverilog
// Good
assign masked_data = data & mask;
my_module u_mod (
    .data_in (masked_data)
);

// Bad
my_module u_mod (
    .data_in (data & mask)
);
```

---

## 5. Assertions

### 5.1 Use Assertions Liberally
- Use assertions to document all assumptions
- Assertions help debug problems faster
- Enable formal verification on key assumptions

```systemverilog
// Good - assertions document design assumptions
// FIFO should never overflow: push when full is a protocol violation
`HL_ASSERT_NEVER(fifo_overflow, clk, rst_n, (push_vld && full), "FIFO push while full")

// One-hot grant must have exactly 0 or 1 bit set
`HL_ASSERT_ZERO_ONE_HOT(grant_check, clk, rst_n, grant_vec, "Grant must be one-hot")

// Bad - no assertions, assumptions exist only in the designer's head
// "FIFO should never overflow" - but nothing checks this at runtime
// "Grant is always one-hot" - but if it isn't, silent data corruption ensues
```

### 5.2 Assertion Macro
- Use the project assertion macro for all assertions
- Enables global control (enable/disable, naming conventions)
- Refer to `HL_ASSERT_*` macros in `inc/hl_macro_pkg.v`

```systemverilog
// Good - use project assertion macro (globally controllable)
`HL_ASSERT_ERROR(handshake_check, clk, rst_n,
    (req_vld && !req_rdy) |=> req_vld,
    "Request must stay asserted until accepted")

// Bad - raw SVA assertion (no global control, inconsistent naming)
assert property (@(posedge clk) disable iff (!rst_n)
    (req_vld && !req_rdy) |=> req_vld
) else $error("Request must stay asserted until accepted");
```

### 5.3 Code Assertions During Implementation
- Write assertions while implementing RTL - it's easier than remembering later
- If assertion cannot be coded immediately, leave a `FIXME` comment describing the assumption

```systemverilog
// Good - assertion coded with logic
`HL_ASSERT_ERROR(valid_ready_check, clk, rst_n,
    valid && ready, "Handshake protocol violation")

// Good - placeholder for later
// FIXME: Add assertion to verify FIFO never overflows

// Bad - no assertion and no FIXME, assumption is invisible
// (designer knows push-when-full shouldn't happen, but nothing documents it)
```

### 5.4 Cover Properties
- Use **cover properties** for implementation-specific corner cases
- Useful for cases not described in the spec
- Enables formal analysis and coverage collection

```systemverilog
// Good - cover property documents important corner cases
cover property (@(posedge clk) disable iff (!rst_n)
    fifo_almost_full && push_valid && !pop_valid
);

// Good - cover for rare but valid scenario
cover property (@(posedge clk) disable iff (!rst_n)
    (state == IDLE) ##1 (state == ACTIVE) ##[1:$] (state == ERROR)
);

// Bad - no cover properties for corner cases
// (designer knows about the almost-full + push scenario,
//  but coverage tools have no way to track if it was ever exercised)
```

---

## Quick Reference Table

| Category | Do | Don't |
|----------|----|-------|
| Comments | `// inline comment` | `/* block comment */` |
| Types | `logic` | `wire`, `reg` |
| Always | `always_ff`, `always_comb` | `always`, `always_latch` |
| Equality | `==`, `!=` | `===`, `!==` |
| Case wildcards | `case inside` | `casez`, `casex` |
| Case keywords | (none) | `unique`, `priority` |
| Constants | `parameter`, `localparam` | Hard-coded values, macros |
| Packages | `.svp` files with guards | `include` files |
| Timescale | `timeunit`/`timeprecision` | `` `timescale `` |
| Ports | Explicit `.name(signal)` | `.*` implicit |
| File organization | One module per file | Multiple modules |
| Indentation | Spaces | Tabs |

---

## Validation

Before committing RTL code, verify:

1. **Lint clean**: Run project lint rules with no errors
2. **No FIXME remaining**: All FIXME items addressed or documented
3. **Assertions present**: Key assumptions have corresponding assertions
4. **Naming consistent**: Signal names match across hierarchy
5. **No hard-coded values**: All constants use parameters