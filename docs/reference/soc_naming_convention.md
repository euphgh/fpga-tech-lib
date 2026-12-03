---
description: 'SOC naming conventions for Verilog/SystemVerilog - covers modules, files, signals, IOs, and identifiers'
applyTo: '**/*.sv, **/*.v, **/*.svp, **/*.vh, **/*.svh'
---

# SOC Naming Conventions

Standardized naming conventions for Verilog/SystemVerilog RTL design to ensure consistency, readability, and maintainability across the project.

## 1. General Rules

### 1.1 No Double Underscores
- Use of `__` (double underscore) is **NOT allowed** anywhere
- Use single underscore `_` for word separation

```systemverilog
// Good
logic data_valid;
logic fifo_push_en;

// Bad
logic data__valid;
logic fifo__push__en;
```

### 1.2 Case Conventions

| Item | Case | Example |
|------|------|---------|
| Parameters | UPPERCASE | `parameter int DATA_WIDTH = 32;` |
| Macros | UPPERCASE | `` `define MAX_DEPTH 16 `` |
| Chip/Die IOs | UPPERCASE | `input XX_CLK_IN` |
| Everything else | lowercase | `logic data_valid;` |

- **Uppercase is reserved for**: Chip IOs, parameters, and macros only
- **Inverse rule**: Parameters, macros, and IOs **must** use uppercase

```systemverilog
// Good
parameter int FIFO_DEPTH = 32;
localparam logic [7:0] TAG_VALUE = 8'hAB;
input  XX_DATA_IN,
output YY_DATA_OUT,
logic  internal_signal;

// Bad
parameter int fifo_depth = 32;  // Should be uppercase
logic  INTERNAL_SIGNAL;         // Should be lowercase
```

### 1.3 Descriptive Names
- Use **descriptive names** for everything: modules, signals, parameters, ports
- Names should be self-explanatory and convey purpose

```systemverilog
// Good
logic fifo_almost_full;
logic arbiter_grant_valid;
logic [31:0] transaction_counter;

// Bad
logic flag1;
logic sig_a;
logic [31:0] cnt;
```

---

## 2. Modules and Files

### 2.1 File Extensions

| Extension | Purpose |
|-----------|---------|
| `.sv` | Logic and behavioral modules |
| `.svp` | Packages |

### 2.2 Filename Must Match Module Name
- If module is `arbiter`, filename must be `arbiter.sv`
- One module per file

```text
arbiter.sv        → contains module arbiter
round_robin.sv    → contains module round_robin
my_pkg.svp        → contains package my_pkg
```

### 2.3 Module Name Rules
- Module names must be **unique** across the project
- Module names must **start with alphabetical character** `[a-z]`

```systemverilog
// Good
module data_arbiter (...);
module fifo_ctrl (...);

// Bad
module 2to1_mux (...);      // Cannot start with number
module _internal_mod (...); // Cannot start with underscore
```

### 2.4 Instance Naming Convention
- Instance names should match module name with `_inst` suffix
- For multiple instances, add `_<num>` suffix

```systemverilog
// Single instance
arbiter arbiter_inst (
    .clk    (clk),
    .rst_n  (rst_n),
    ...
);

// Multiple instances
fifo fifo_inst_0 (
    .clk    (clk),
    ...
);

fifo fifo_inst_1 (
    .clk    (clk),
    ...
);

fifo fifo_inst_2 (
    .clk    (clk),
    ...
);
```

### 2.5 Generated Files
- Generated SystemVerilog files should start with a defined prefix
- **FIXME**: Convention TBD - check with team lead

### 2.6 SoC Top-Level Module Naming
- Format: `<project_name><die_name>.sv`
- Project name: 3-letter acronym
- Die name: descriptive suffix

| File | Description |
|------|-------------|
| `jgsiod.sv` | Jaguar Shores IO die |
| `jgscd.sv` | Jaguar Shores compute die |

---

## 3. Chip/Die I/O Naming

### 3.1 Use Uppercase for All Die IOs
- All chip-level I/O signals must use **UPPERCASE**

### 3.2 I/O Prefix Based on Connectivity

| Prefix | Connectivity Type |
|--------|-------------------|
| `XX_` | Die IO connecting to package pin directly |
| `YY_` | Die IO connecting to package pin through TSV (via base die or interposer) |
| `ZZ_` | Die IO connecting to another die (compute die to base die) |

```systemverilog
module top_die (
    // Direct package pins
    input      XX_CLK_IN,
    input      XX_RST_N,
    output     XX_DATA_OUT,

    // Through TSV to package
    input      YY_PCIE_CLK,
    output [3:0] YY_PCIE_TX,

    // Die-to-die connections
    input  [63:0] ZZ_D2D_DATA_IN,
    output [63:0] ZZ_D2D_DATA_OUT
);
```

---

## 4. Signal Naming Conventions

### 4.1 Group Signals by Prefix
- Use the **same prefix** for signals from the same group or interface
- Makes related signals easy to identify and search

```systemverilog
// Counter signals - use cnt_ prefix
logic [31:0] cnt_value;
logic        cnt_en;
logic        cnt_reset;
logic        cnt_overflow;

// JTAG interface - use jtag_ prefix
logic jtag_tdo;
logic jtag_tdi;
logic jtag_clk;
logic jtag_tms;

// AXI write channel - use axi_aw_ prefix
logic        axi_aw_valid;
logic        axi_aw_ready;
logic [31:0] axi_aw_addr;
logic [7:0]  axi_aw_len;
```

### 4.2 Clock Signal Suffix
- All clock signals must use `_clk` suffix

```systemverilog
// Good
logic core_clk;
logic pcie_clk;
logic ddr_clk;

// Bad
logic core_clock;
logic pcie_ck;
logic ddr;
```

### 4.3 Reset Signal Suffix
- All async reset signals must use `_rst` or `_rst_n` suffix
- `_n` suffix indicates **active-low** reset

```systemverilog
// Active-low resets (preferred)
logic core_rst_n;     // Assert low to reset
logic pcie_rst_n;

// Active-high resets
logic phy_rst;        // Assert high to reset
logic soft_rst;
```

### 4.4 Test/DFX Signal Prefix
- All test-related signals must use `dfx_` prefix

```systemverilog
logic dfx_scan_en;
logic dfx_scan_mode;
logic dfx_bist_en;
logic dfx_jtag_sel;
logic [7:0] dfx_test_ctrl;
```

### 4.5 Cluster Port Naming
- Use `<src>2<dst>_` prefix for all cluster ports
- `<src>` and `<dst>` are 2-3 letter acronyms for each cluster
- Makes connection easier at integration level

```systemverilog
// CPU to Memory Controller
logic        cpu2mc_req_valid;
logic [31:0] cpu2mc_req_addr;
logic        mc2cpu_resp_valid;
logic [63:0] mc2cpu_resp_data;

// DMA to Network-on-Chip
logic        dma2noc_wr_valid;
logic [63:0] dma2noc_wr_data;
logic        noc2dma_wr_ready;

// PCIe to Host Interface
logic        pci2hif_cmd_valid;
logic        hif2pci_cmd_ready;
```

---

## 5. Common Suffixes Reference

| Suffix | Meaning | Example |
|--------|---------|---------|
| `_clk` | Clock signal | `core_clk` |
| `_rst_n` | Active-low async reset | `sys_rst_n` |
| `_rst` | Active-high async reset | `phy_rst` |
| `_en` | Enable signal | `fifo_push_en` |
| `_vld` / `_valid` | Valid signal | `data_vld` |
| `_rdy` / `_ready` | Ready signal | `fifo_rdy` |
| `_req` | Request signal | `mem_req` |
| `_ack` | Acknowledge signal | `mem_ack` |
| `_gnt` | Grant signal | `arb_gnt` |
| `_done` | Operation complete | `dma_done` |
| `_err` | Error indicator | `parity_err` |
| `_inst` | Instance name | `arbiter_inst` |
| `_q` | Registered/flopped version | `data_q` |
| `_d` | Input to flop (next value) | `data_d` |
| `_n` | Active-low signal | `chip_sel_n` |

---

## 6. Common Prefixes Reference

| Prefix | Meaning | Example |
|--------|---------|---------|
| `dfx_` | Test/DFX signals | `dfx_scan_en` |
| `cfg_` | Configuration signals | `cfg_mode_sel` |
| `sts_` | Status signals | `sts_fifo_full` |
| `int_` / `irq_` | Interrupt signals | `int_overflow` |
| `dbg_` | Debug signals | `dbg_state` |
| `gen_` | Generate block label | `gen_fifo` |
| `u_` | Unit/instance (alternative) | `u_arbiter` |

---

## Quick Reference Card

```text
+-----------------------------------------------------------------------+
|                          NAMING CONVENTIONS                           |
+-----------------------------------------------------------------------+
| UPPERCASE: Parameters, Macros, Chip IOs                               |
| lowercase: Everything else (modules, signals, ports)                  |
+-----------------------------------------------------------------------+
| File: <module_name>.sv or <package_name>.svp                          |
| Instance: <module_name>_inst or <module_name>_inst_<N>                |
| Top-level: <3-letter project><die_name>.sv                            |
+-----------------------------------------------------------------------+
| Clocks: *_clk              Resets: *_rst_n (active-low)               |
| Test:   dfx_*              Cluster: <src>2<dst>_*                     |
+-----------------------------------------------------------------------+
| Die IOs: XX_ (direct), YY_ (TSV), ZZ_ (die-to-die)                    |
+-----------------------------------------------------------------------+
| FORBIDDEN: Double underscore (__), Numbers at start                   |
+-----------------------------------------------------------------------+
```

---

## Validation

Before code review, verify:

- [ ] No double underscores `__` in any identifier
- [ ] Parameters and macros use UPPERCASE
- [ ] Internal signals use lowercase
- [ ] Chip IOs use UPPERCASE with proper prefix (XX_, YY_, ZZ_)
- [ ] Clock signals end with `_clk`
- [ ] Reset signals end with `_rst` or `_rst_n`
- [ ] Test signals start with `dfx_`
- [ ] Filenames match module names
- [ ] Instance names follow `<module>_inst[_N]` pattern
