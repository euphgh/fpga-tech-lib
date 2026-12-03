---
description: 'design lib guidelines for Verilog/SystemVerilog - covers design principles, structure, clocking, reset, CDC, and low power'
applyTo: '**/*.sv, **/*.v, **/*.svp, **/*.vh, **/*.svh'
---

# Design Lib Guidelines

Architectural and structural design guidelines for robust, scalable, and maintainable SOC RTL implementations.

Source of truth: <SoC Design Guidelines wiki> (AI Silicon Engineering). Rules marked **(FV)** are also required for formal verification friendliness.

Preferred cell order: ** module** (`lib.idl-design-lib`) first; a **CTECH** cell only when IDL has no module for the function; never a technology gate.

## 1. Design Principles

### 1.1 Keep Designs Simple (FV)
- The best solution to a complex problem is the **simplest one**
- Complex architectures tend to result in "bug farms" and longer convergence time
- Reduced verification space is more manageable
- Some PPA trade-offs may be acceptable to maintain simplicity

### 1.2 Minimize Assumptions (FV)
- Keep assumptions to a minimum for robust, general designs
- **Documenting assumptions** in specifications and with **design assertions is mandatory**
- Raise interrupts on broken assumptions or illegal cases to aid SW debug

### 1.3 Optimize What Matters
- **Optimize the common case**, not corner cases
- Be data-driven when designing optimizations
- Optimizing rare cases adds design and DV effort with little ROI

---

## 2. Exceptions Policy

### 2.1 No Design Exceptions Allowed
- Exceptions require extra review, sign-off, constraints, and waivers
- Prone to interpretation errors and review misses
- Complicate IP integration

### 2.2 Exception Approval Process (FV)
- When exceptions are inevitable, each must go through a **thorough review and approval process**
- Document the exception, justification, and all associated waivers
- Explore validating the exception with formal verification

---

## 3. Scalability and Reuse

### 3.1 Design for Scalability (FV)
- **Parameterize designs** where it makes sense; use `localparam`s derived from parameters
- Use ports for different configurations through straps/tie-offs

### 3.2 Partition Sensibly (FV)
- Partition based on functionality, verification strategy, and clock boundaries
- Clean boundaries make block-level FV practical
- Enables "divide and conquer" verification approach; smaller blocks can be verified more efficiently
- Use well-defined, documented interfaces - each interface becomes an assume/assert contract for FV assume/guarantee

### 3.3 RTL is the Golden Source
- **Never generate RTL on the fly**
- If RTL is generated (NOC, connectivity), it must be:
  - Checked into version control
  - Generator scripts included for reproducibility

### 3.4 No Copy-Paste Code (FV)
- If writing something more than once, generalize it through:
  - Modules
  - Functions
  - Generate statements
- Create simple functions, non-conditionally

### 3.5 No Hard-Coded Values (FV)
- Use `parameter` and `localparam` instead, especially for values used more than once
- Derived values must be computed from source parameters
- Make sure the design is functionally correct for the **smallest possible parameter values**, not only the production values
- Enables easy scaling with fewer errors

---

## 4. Structural Guidelines

### 4.1 No MCPs or False Paths
- Design to **close timing in a single cycle** (split long paths into pipeline stages)
- If functional MCPs are unavoidable (e.g., cache data memory), they must be **fully formally verified** and go through the exception approval process (2.2)

### 4.2 Connectivity Tool Usage
- **Do NOT use connectivity tools** (Defacto/Ironchef, etc.) below partition -1 hierarchy
- Excessive use prevents quick bug fix testing (hours for RTL regeneration)

### 4.3 No Latches Allowed (FV)
- RTL code must **NOT contain latches** (no `always_latch`, no incomplete `always_comb` assignments)
- Only latches inside approved library components are allowed:
  -  latch-based modules: `idl_latch_array`, `idl_fifo_latch`, `idl_async_fifo_latch`, `idl_split_async_fifo_latch_*`, `idl_scan_isol`
  - Other approved libraries: GAW memory wrappers, CTECH hold latches (e.g. `ctech_lib_latch_p`) around hard IPs or memories
- Library components that use latches must have FV models
- **Critical requirements when using hold latches:**
  - Instantiate at the source to solve hold time issues
  - When driven by rising-edge flops, use an active-low latch
  - If setup is also critical, latches may go at the destination
  - Hold latch clock must be the same functional clock (buffer output of the clock gater) as the source/destination flops

### 4.4 No Direct Library Gate Instantiation
- **Do NOT instantiate technology library gates directly** - designs become hard to port
- Use ** components**, or cells from the **CTECH** standard cell library if no IDL component is available
- Do **NOT** assemble CTECH cells into a function  already provides (e.g. `ctech_lib_doublesync_rstb` + `ctech_lib_mux_2t0l` as a reset synchronizer → use `idl_reset_sync`)
- Technology migration requires only one file update

### 4.5 Use  or CTECH Cells to Avoid Hazards
- Behavioral code (MCP muxes, CDC muxes) may have hazards in the final netlist, even if logically correct
- Use a **structural approach** - don't let synthesis choose the implementation
- Example: qualify an asynchronous signal with a synchronized qualifier using `idl_clamp`, not a behavioral AND

systemverilog
// Good: structural async qualification
idl_clamp #(
  .WIDTH       (DATA_W),
  .CLAMP_LEVEL (1'b0)
) u_qual (
  .clamp_en (~qual_sync),   // 1 = clamp to 0
  .in_bus   (async_data),
  .out_bus  (qual_data)
);

// Bad: behavioral qualification, may glitch after synthesis
assign qual_data = async_data & {DATA_W{qual_sync}};

### 4.6 Special  and CTECH Cells
- Special  cells **must be used directly in RTL** so synthesis cannot remap the logic (hazards, glitches); IDL components use the proper CTECH cells underneath with additional features
- If  does not provide the needed cell, CTECH cells must be used; they are mapped to the standard cell library during synthesis
- Every /CTECH cell used (synchronizers, clock gaters, clamps, async FIFOs, latches) must have an FV-friendly model or a black-box plus assumptions

| Cell | Purpose |
|------|---------|
| `idl_glitch_free_clock_mux` | Clock mux - avoids glitches when switching between input clocks |
| `ctech_lib_mux_2t0l` | Glitch-free reset mux - no glitch when switching the select while inputs are identical |
| `idl_clamp` | Structural AND/OR for async qualification and reset-domain isolation |
| `idl_sync` | Synchronizer cells (for CDC use the `cdc/` modules - see 7.4) |
| `idl_clock_gater` | Generic clock gater |
| `idl_power_clock_gate` | Non-functional (power) clock gater with disable port - see 8.1 |

### 4.7 No Internal Tri-State Wires (FV)
- Internal tri-state buses are **not allowed**

### 4.8 No Memory Write-Through (FV)
- Write-through timing is worst-case and limits performance
- Creates additional STA constraints

### 4.9 Use Logical Memory Wrappers (FV)
- **Do NOT instantiate memories directly**
- Use logical memory wrappers from the **GAW library** (`lib.gaw-design-lib`) per the Memory Wrapper guidelines; FV can black-box them or replace them with a small abstract model
- Available wrappers:
  - `mem_rom_ebb` - ROM with 1R port
  - `mem_ram_ebb_rf_dual_clk` - register file, 1R/1W ports, separate read and write clocks
  - `mem_ram_ebb_rf` - register file, 1R/1W ports
  - `mem_ram_ebb_sram` - SRAM with combined 1RW port
- Easier configuration swaps without changing all RTL files
- Keep memory read/write interface timing simple and documented
- **Parameterize the depth** so FV can use small sizes

### 4.10 Avoid Timing Dependencies/Races (FV)
- **Avoid designs relying on combinational/wire delays**
- May work in one SoC but fail in another implementation
- If unavoidable:
  - Document timing requirements clearly
  - Add STA constraints to verify implementation

### 4.11 No Synopsys DesignWare Components
- DesignWare components do not port well outside Synopsys ecosystem

---

## 5. Clock Guidelines

### 5.1 Limit Clock Path Logic
- Clock timing is critical
- Fewer cells on clock path = better jitter

### 5.2 Use Special Clock Cells
- All clock cells must come from **CTECH library custom clock cells**
- Guarantees best signal integrity and minimal duty cycle deterioration

### 5.3 No Negative-Edge Flops (FV)
- **Avoid negative-edge flops**
- Complicate scan insertion and create half-cycle dependencies; complicate formal verification
- Only acceptable for special clock logic or PHYs

### 5.4 Separate Clock and Data (FV)
- **Do NOT use data as clock**
- **Do NOT use clock as data**
- Clock nets require special treatment

### 5.5 Single Clock Domain per FV Block (FV)
- For multiple clocks, isolate CDC logic into dedicated synchronizer modules ( `cdc/` modules - see 7.4)

### 5.6 Avoid Gated or Derived Clocks in RTL (FV)
- Use a clock enable instead, or standard clock-gate cells that can be black-boxed or modeled (`idl_clock_gater`, `idl_power_clock_gate`)
- No behavioral gated clocks (`assign gclk = clk & en`)

### 5.7 Avoid Using Both Clock Edges (FV)
- Use both clock edges only when absolutely required - severe impact on formal verification engine performance

---

## 6. Reset Guidelines

### 6.1 Use Asynchronous Resets (FV)
- Global (SoC/IP) and local resets must connect to **async set/reset ports**
- Clock should NOT be required to reset design state

### 6.2 Reset All Control State Explicitly (FV)
- Reset all FSMs, valid bits, counters, pointers and credits

### 6.3 Reset Shall Be Active Low (FV)
- For consistency, asynchronous resets must be **active low** in the entire design

### 6.4 No Combinational Logic on Async Reset (FV)
- **Glitches must be avoided**
- Potential exceptions:
  - DFT control
  - Merging of async resets (with proper CTECH cells)

### 6.5 Reset State Without Clocks (FV)
- The reset state must be reached within a combinational delay after reset assertion
- Do **NOT** rely on a clocked pipeline to reset some of the state; use only **flops with async reset**
- Reach a deterministic state within a known number of cycles after reset, so the FV reset sequence is simple

### 6.6 Reset Synchronizers
- The idl library `idl_reset_sync` module (`reset/idl_reset_sync`) **must** be used to synchronize async reset de-assertion. Do **NOT** hand-code reset synchronizers, assemble them from CTECH cells (e.g. `ctech_lib_doublesync_rstb` + `ctech_lib_mux_2tol`), or use other libraries/macros.
- Provides:
  - **Asynchronous assertion** of reset
  - **Synchronous de-assertion** of reset
- Reset stays asserted until the first few destination clock cycles after release.
- **Instantiate one `idl_reset_sync` per reset per destination clock domain.**
- Supports both reset polarities via `ACTIVE_LEVEL`:
  - `'1'b0'` - active-low reset (RSTB-type synchronizer; `src_rst_ctrl` AND-reduced)
  - `'1'b1'` - active-high reset (SET-type synchronizer; `src_rst_ctrl` OR-reduced)
- A multi-bit source reset bus (`WIDTH`) is reduced to a single control before synchronization.
- Synchronizer depth is configurable via `SYNC_DEPTH` (2 or 3). The module is built on `idl_sync` (ctech meta-flops); do not substitute hand-written flops.
- DFX test override is available via `dfx_test_mode` / `dfx_test_rst_ctrl`.
- If de-assertion timing is critical, the synchronizer may be removed only IF the clock is disabled at the destination - requires assertions, checks, and approval.

systemverilog
idl_reset_sync #(
  .WIDTH        (1),
  .SYNC_DEPTH   (2),
  .ACTIVE_LEVEL (1'b0)    // active-low reset
) u_rst_sync (
  .dfx_test_mode     (dfx_test_mode),
  .dfx_test_rst_ctrl (dfx_test_rst_ctrl),
  .src_rst_ctrl      (src_rst_n),
  .dst_clk           (dst_clk),
  .dst_rst_ctrl      (dst_rst_n)
);

### 6.7 Reset Domain Isolation
- Use **reset clamps** to isolate reset domain outputs.
- Prevents async events propagating to active reset domains.
- Reset isolation **must** use the idl library `idl_clamp` module (`basics/idl_clamp`) to document the intent and help automation. Do **NOT** hand-code gates or use other libraries/macros for this purpose.
- `idl_clamp` uses structural ctech AND/OR gates internally to avoid combinational hazards in the netlist.
- Select clamp polarity via `CLAMP_LEVEL`:
  - `'1'b0'` - clamp output **low** (isolate to zero; AND-based)
  - `'1'b1'` - clamp output **high** (isolate to one; OR-based)
- When `clamp_en` is deasserted the module is pass-through (`out_bus = in_bus`).
- **Isolation controls (`clamp_en`) must be synchronous and glitch-free** - `idl_clamp` is purely combinational with no built-in synchronization, so the caller must synchronize `clamp_en` to the downstream domain before driving it.

systemverilog
idl_clamp #(
  .WIDTH       (DATA_W),
  .CLAMP_LEVEL (1'b0)     // isolate to zero
) u_reset_clamp (
  .clamp_en (iso_en_sync),   // synchronous, glitch-free
  .in_bus   (src_data),
  .out_bus  (iso_data)
);

---

## 7. CDC (Clock Domain Crossing) Guidelines

### 7.1 Minimize CDC Signals
- Fewer crossings = better MTBF
- **Merge logic in source clock domain** before synchronizing

### 7.2 No Clock Ratio Assumptions (FV)
- Make CDC designs robust and avoid surprises; reduces formal verification complexity
- **Do NOT assume clock relationships** (e.g. a 1-cycle pulse through `idl_sync` only works while the destination is fast enough - use `idl_pulse_sync` / `idl_pulse_sync_cnt`)

### 7.3 No Combo Logic Before Synchronizers
- Glitches may be captured in destination domain
- **Register signals at source** before synchronization
- Fan-in to synchronizer input must be **1**

systemverilog
// Good
always_ff @(posedge src_clk) begin
  src_signal_q <= combo_logic_result;
end
// src_signal_q goes to synchronizer

// Bad
// combo_logic_result goes directly to synchronizer

### 7.4 Use idl Library for CDC
- **Data synchronization must be done within a library component.** All clock domain crossings **must** use idl library CDC components from the `cdc/` directory (or `idl_cdc_apb4` / `idl_cdc_axi4` for APB/AXI interfaces).
- Hand-written CDC RTL, ad-hoc synchronizer flops, raw CTECH sync cells, or CDC macros are **NOT allowed**.
- These modules are robust and fully verified; data qualification is done with structured ANDs/MUXes to avoid hazards. **Data qualification outside library components is not allowed.**

Use modules from `cdc/`:

| Module | Path | Purpose |
|--------|------|---------|
| `idl_sync` | `cdc/idl_sync` | Parameterized multi-stage (2/3) CDC synchronizer; optional async reset/set (`'NONE'/'RST'/'RSTB'/'SET'/'SETB'`) |
| `idl_pulse_sync` | `cdc/idl_pulse_sync` | Single-cycle pulse synchronization across any clock ratio (sparse events) |
| `idl_pulse_sync_cnt` | `cdc/idl_pulse_sync_cnt` | Lossless (count-safe) pulse crossing for back-to-back events |
| `idl_async_edge_detect` | `cdc/idl_async_edge_detect` | Synchronize async level + edge detect (rising/falling/both) |
| `idl_data_sync_with_handshake` | `cdc/idl_data_sync_with_handshake` | Valid/ready multi-bit data CDC, one data at a time (low performance) |
| `idl_async_fifo_flop` | `cdc/idl_async_fifo` | Regular async FIFO with flops |
| `idl_async_fifo_latch` | `cdc/idl_async_fifo` | Async FIFO with latches |
| `idl_async_fifo_ram` | `cdc/idl_async_fifo` | Async FIFO with SRAM (internal GAW or external memory) |
| `idl_split_async_fifo_*` | `cdc/idl_split_async_fifo` | Power-domain-split async FIFO (independent write/read resets) |
| `idl_bin2gray` / `idl_gray2bin` | `cdc/idl_bin2gray`, `cdc/idl_gray2bin` | Binary↔Gray conversion for pointer/counter CDC |
| `idl_cdc_apb4` / `idl_cdc_axi4` | `protocols/idl_cdc_apb4`, `protocols/idl_cdc_axi4` | APB4 / AXI4 interface CDC |

### 7.5 Single Synchronization Per Domain
- Synchronize a signal **only once** per destination clock domain
- Prevents synchronizer outputs from getting out of sync (coherency issues)
- Reduces CDC analysis tool warnings

### 7.6 Fix Problems at the Source
- **Fix RTL** instead of adding dangerous constraints or waivers
- Constraints and waivers can cause issues in other chips
- Even if design is functional, clean tool reports are required

---

## 8. Low Power Guidelines

### 8.1 Non-Functional Clock Gaters
- Non-inferred, non-functional clock gaters used to save power **must** use the idl library `idl_power_clock_gate` (`clock/idl_power_clock_gate`)
- It comes with a `power_dis` input to disable the clock gating in case of bugs; this port **must be connected to a register bit** (not tied to a constant)
- When defining the enable condition, it's better to have a bit of margin than to be too accurate and de-feature the gater later

systemverilog
idl_power_clock_gate #(
  .ASYNC_POWER_DIS (1'b0),
  .ASYNC_EN        (1'b0),
  .SYNC_DEPTH      (2)
) u_pwr_cg (
  .in_clk    (clk),
  .rst_n     (rst_n),
  .en        (blk_cg_en),        // generous enable
  .power_dis (csr_cg_disable),   // connected to a CSR bit
  .dfx_te    (dfx_te),
  .out_clk   (gclk)
);

### 8.2 Self-Gating Pipeline Stages
- Top-level pipeline stages must be **self-gating**
- Large chips use substantial power moving data across die
- Always have gating conditions for pipelines

### 8.3 Fine-Grained Clock Gating
- A single clock gater at top level is **not enough**
- Implement **fine-grained** hardware clock gating

### 8.4 Retention Implementation
- Retention flops must have their **own specific clocks and resets**
- Preserves retention register states during warm reset cycles

---

## Quick Reference Table

| Category | Requirement | Cell |
|----------|-------------|------|
| Clock mux | Glitch-free clock switching | `idl_glitch_free_clock_mux` (`clock/idl_glitch_free_clock_mux`) |
| Reset mux | Glitch-free, identical inputs | `ctech_lib_mux_2tol` |
| Async qualification | Structural AND | `idl_clamp` (`basics/idl_clamp`) |
| Reset isolation (to 0) | Clamp output low | `idl_clamp` (`basics/idl_clamp`, `CLAMP_LEVEL=1'b0`) |
| Reset isolation (to 1) | Clamp output high | `idl_clamp` (`basics/idl_clamp`, `CLAMP_LEVEL=1'b1`) |
| Reset synchronizer | Async assert, sync deassert | `idl_reset_sync` (`reset/idl_reset_sync`) |
| CDC synchronizer | Multi-stage sync | `idl_sync` (`cdc/idl_sync`) |
| CDC data (handshake) | Multi-bit data CDC | `idl_data_sync_with_handshake` |
| CDC pulse | Pulse crossing | `idl_pulse_sync`, `idl_pulse_sync_cnt` |
| CDC FIFO | Async data FIFO | `idl_async_fifo_flop` / `_latch` / `_ram`, `idl_split_async_fifo_*` |
| Protocol CDC | APB4 / AXI4 crossing | `idl_cdc_apb4`, `idl_cdc_axi4` |
| Clock gating (functional) | Generic clock gater | `idl_clock_gater` (`clock/idl_clock_gater`) |
| Clock gating (power) | Gater with `power_dis` on a CSR bit | `idl_power_clock_gate` (`clock/idl_power_clock_gate`) |
| Clock path cells | Clock buffers / inverters | `ctech_lib_clk_buf`, `ctech_lib_clk_inv` |
| Memory | Logical memory wrapper | `mem_rom_ebb`, `mem_ram_ebb_rf`, `mem_ram_ebb_rf_dual_clk`, `mem_ram_ebb_sram` (GAW) |

---

## Validation Checklist

Before design review, verify:

- [ ] **No latches** in RTL (except approved library components)
- [ ] **No MCPs/false paths** (or approved and fully formally verified)
- [ ] **All CDC crossings** use idl library `cdc/` components (no hand-written CDC)
- [ ] **No technology gates**, and no CTECH cells assembled into a function  provides
- [ ] **Async resets** are active low and have no combinational logic
- [ ] **All control state** (FSMs, valids, counters, pointers, credits) is reset
- [ ] **Reset synchronizers** (`idl_reset_sync`) present for each reset per clock domain
- [ ] **Reset-domain outputs** isolated with `idl_clamp` and a synchronous isolation control
- [ ] **Clock gating** is fine-grained; power gaters use `idl_power_clock_gate` with `power_dis` on a register bit
- [ ] **Memories** instantiated through GAW logical memory wrappers
- [ ] **No hard-coded values** - all constants parameterized; works at the smallest parameter values
- [ ] **No timing races** - design is implementation-independent
- [ ] **All assumptions** documented with assertions