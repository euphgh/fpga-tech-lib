---
description: 'SOC design guidelines for Verilog/SystemVerilog - covers design principles, structure, clocking, reset, CDC, and low power'
applyTo: '**/*.sv, **/*.v, **/*.svp, **/*.vh, **/*.svh'
---

# SOC Design Guidelines

Architectural and structural design guidelines for robust, scalable, and maintainable SOC RTL implementations.

## 1. Design Principles

### 1.1 Keep Designs Simple
- The best solution to a complex problem is the **simplest one**
- Complex architectures tend to result in "bug farms" and longer convergence time
- Reduced verification space is more manageable
- Some PPA trade-offs may be acceptable to maintain simplicity

### 1.2 Minimize Assumptions
- Keep assumptions to a minimum for robust, general designs
- **Document all assumptions** in specifications and with assertions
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

### 2.2 Exception Approval Process
- When exceptions are inevitable, each must go through a **thorough review and approval process**
- Document the exception, justification, and all associated waivers

---

## 3. Scalability and Reuse

### 3.1 Design for Scalability
- **Parameterize designs** where it makes sense
- Use ports for different configurations through straps/tie-offs

### 3.2 Partition Sensibly
- Partition based on functionality, verification strategy, and clock boundaries
- Enables "divide and conquer" verification approach
- Smaller blocks can be verified more efficiently

### 3.3 RTL is the Golden Source
- **Never generate RTL on the fly**
- If RTL is generated (NOC, connectivity), it must be:
  - Checked into version control
  - Generator scripts included for reproducibility

### 3.4 No Copy-Paste Code
- If writing something more than once, generalize it through:
  - Modules
  - Functions
  - Generate statements

### 3.5 No Hard-Coded Values
- Use `parameter` and `localparam` instead
- Derived values must be computed from source parameters
- Enables easy scaling with fewer errors

---

## 4. Structural Guidelines

### 4.1 No MCPs or False Paths
- Design to **close timing in a single cycle**
- If MCPs are unavoidable (e.g., cache data memory), use foundation library MCP buffers:
  - `hl_cdc_multicycle_path_start`
  - `hl_cdc_multicycle_path_end`

### 4.2 Connectivity Tool Usage
- **Do NOT use connectivity tools** (Defacto/Ironchef, etc.) below partition -1 hierarchy
- Excessive use prevents quick bug fix testing (hours for RTL regeneration)

### 4.3 No Latches Allowed
- RTL code must **NOT contain latches**
- Only approved library component latches allowed (latch arrays, hold latches around hard IPs)
- **Critical requirements when using hold latches:**
  - Instantiate at the source to solve hold time issues
  - When driven by rising-edge flops, use active-low latch
  - If setup is also critical, latches may go at destination
  - Hold latch clock must be same functional clock as source/destination flops

### 4.4 No Direct Library Gate Instantiation
- **Do NOT instantiate technology library gates directly**
- Use cells from RAI standard cell library: `common_rtl/stdcell/rtl/`
- Technology migration requires only one file update

### 4.5 Use Stdcell/CDL Cells for Hazard Protection
- Behavioral code (MCP muxes, CDC muxes) may have hazards in final netlist
- Use **structural approach** - don't let synthesis choose implementation

### 4.6 Special CTECH Cells
Use foundation library cells from `common_rtl/stdcell/rtl/` for:

| Cell | Purpose |
|------|---------|
| `stdcell_clk_mux2.v` | Clock mux - avoids noise coupling between clocks |
| `stdcell_mux2.v` | Glitch-free reset mux - no glitches when switching |
| `stdcell_and.v` | AND gates for async signal qualification |
| `stdcell_meta_ff.v` | Synchronizer cells for CDC |
| `stdcell_clk_gate.v` | Generic clock gater |

### 4.7 No Internal Tri-State Wires
- Internal tri-state buses are **not allowed**

### 4.8 No Memory Write-Through
- Write-through timing is worst-case and limits performance
- Creates additional STA constraints

### 4.9 Use Logical Memory Wrappers
- **Do NOT instantiate memories directly**
- Use logical memory wrappers from `mem_wrap/` directory
- Easier configuration swaps without changing all RTL files

### 4.10 Avoid Timing Dependencies/Races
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

### 5.3 No Negative-Edge Flops
- **Avoid negative-edge flops**
- Complicate scan insertion and create half-cycle dependencies
- Only acceptable for special clock logic or PHYs

### 5.4 Separate Clock and Data
- **Do NOT use data as clock**
- **Do NOT use clock as data**
- Clock nets require special treatment

---

## 6. Reset Guidelines

### 6.1 Use Asynchronous Resets
- Global (SoC/IP) and local resets must connect to **async set/reset ports**
- Clock should NOT be required to reset design state

### 6.2 No Combinational Logic on Async Reset
- **Glitches must be avoided**
- Potential exceptions:
  - DFT control
  - Merging of async resets (with proper cells)

### 6.3 Reset State Without Clocks
- Use only **flops with async reset** to achieve clock-independent reset state

### 6.4 CDC Reset Synchronizers
- Special synchronizers provide:
  - **Asynchronous assertion** of reset
  - **Synchronous de-assertion** of reset
- Reset stays asserted until first few clock cycles
- **One synchronizer per reset per clock domain**
- Use `stdcell_meta_ff.v` foundation library component
- If de-assertion timing is critical:
  - Synchronizer may be removed IF clock is disabled at destination
  - Requires assertions, checks, and approval

### 6.5 Reset Domain Isolation
- Use **reset clamps** to isolate reset domain outputs
- Prevents async events propagating to active reset domains
- Use foundation library components:
  - `stdcell_and.v` - isolate to zero
  - `stdcell_or.v` - isolate to one
- **Isolation controls must be synchronous** to avoid glitches

---

## 7. CDC (Clock Domain Crossing) Guidelines

### 7.1 Minimize CDC Signals
- Fewer crossings = better MTBF
- **Merge logic in source clock domain** before synchronizing

### 7.2 No Clock Ratio Assumptions
- Make CDC designs robust
- **Do NOT assume clock relationships**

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

### 7.4 Use Foundation Library for CDC
- Data synchronization must use **library components**
- These modules are robust and fully verified
- Data qualification uses structured AND/MUX to avoid hazards
- **Data qualification outside library components is NOT allowed**

Use modules from `cdl/rtl/`:
- `hl_cdc_sync` - Basic multi-stage synchronizer
- `hl_cdc_full_handshake` - Full handshake for multi-bit data
- `hl_cdc_pulse` - Pulse synchronization
- `hl_cdc_gray` - Gray code CDC for counters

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
- Use **foundation library clock gaters** for power savings
- Include input port to disable clock gating (for debug/bugs)
- Connect disable port to a register bit

systemverilog
// Clock gater with bypass for debug
stdcell_clk_gate u_cg (
    .clk_in    (clk),
    .enable    (clk_enable),
    .test_en   (cfg_clk_gate_bypass),  // Connected to CSR bit
    .clk_out   (gated_clk)
);

### 8.2 Self-Gating Pipeline Stages
- Top-level pipeline stages must be **self-gating**
- Large chips use substantial power moving data across die
- Always have gating conditions for pipelines

### 8.3 Fine-Grained Clock Gating
- A single clock gater at top level is **not enough**
- Implement **fine-grained** hardware clock gating
- Better to have margin than de-feature gaters later

### 8.4 Retention Implementation
- Retention flops must have their **own specific clocks and resets**
- Preserves retention register states during warm reset cycles

---

## Quick Reference Table

| Category | Requirement | Foundation Cell |
|----------|-------------|-----------------|
| Clock mux | Use special cell | `stdcell_clk_mux2.v` |
| Reset mux | Glitch-free switching | `stdcell_mux2.v` |
| Async qualification | Structural AND | `stdcell_and.v` |
| Reset isolation (to 0) | Clamp output | `stdcell_and.v` |
| Reset isolation (to 1) | Clamp output | `stdcell_or.v` |
| CDC synchronizer | Multi-stage sync | `stdcell_meta_ff.v`, `hl_cdc_sync` |
| Clock gating | Power management | `stdcell_clk_gate.v` |
| MCP start | Multicycle path | `hl_cdc_multicycle_path_start` |
| MCP end | Multicycle path | `hl_cdc_multicycle_path_end` |

---

## Validation Checklist

Before design review, verify:

- [ ] **No latches** in RTL (except approved library components)
- [ ] **No MCPs/false paths** (or approved with proper cells)
- [ ] **All CDC crossings** use foundation library components
- [ ] **Async resets** have no combinational logic
- [ ] **Reset synchronizers** present for each clock domain
- [ ] **Clock gating** is fine-grained with bypass capability
- [ ] **No hard-coded values** - all constants parameterized
- [ ] **No timing races** - design is implementation-independent
- [ ] **All assumptions** documented with assertions
