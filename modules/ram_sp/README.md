# ftl_ram_sp — Single-port synchronous RAM

A single-clock, single-port memory with one read or masked write per rising edge. Generic is a functional reference model; Xilinx uses native XPM storage. See [memory contract](../../docs/memory.md) for normative semantics and [test plan](tests/README.md) for actual qualification.

## Parameters

| Name | Type | Default | Meaning / legal values |
| --- | --- | --- | --- |
| DATA_WIDTH | int unsigned | 32 | Bits per word; positive. |
| DEPTH | int unsigned | 1024 | Number of words; positive, not necessarily a power of two. |
| WRITE_GRANULARITY | int unsigned | DATA_WIDTH | Bits per write-enable lane; a positive divisor of DATA_WIDTH. |
| READ_LATENCY | int unsigned | 1 | Synchronous read latency in cycles: 1 or 2. |
| INIT_MODE | ftl_mem_pkg::mem_init_mode_e | INIT_NONE | INIT_NONE: unspecified initial contents; INIT_ZERO: all zeros; INIT_FILE: load file where supported. |
| INIT_FILE | string | "" | Nonempty only with INIT_FILE mode. See initialization below. |
| RESOURCE | ftl_mem_pkg::mem_resource_e | MEM_AUTO | MEM_AUTO delegates mapping; MEM_BLOCK requires block storage; MEM_DISTRIBUTED requires distributed storage. |
| ADDR_WIDTH | derived localparam | max(1, clog2(DEPTH)) | Word-address width; not overridable. |
| WE_WIDTH | derived localparam | DATA_WIDTH / WRITE_GRANULARITY | Number of write-enable lanes; not overridable. |

Invalid zero dimensions are guarded for diagnostics, not supported configurations. Backend restrictions apply in addition to public mathematical legality.

## Ports

| Port | Direction | Width | Meaning |
| --- | --- | --- | --- |
| clk | Input | 1 | Rising-edge operation clock |
| en | Input | 1 | Enables one operation |
| we | Input | WE_WIDTH | Write-lane enables; all zero with en=1 requests a read |
| addr | Input | ADDR_WIDTH | Word index, 0 through DEPTH-1 for active operations |
| wdata | Input | DATA_WIDTH | Write data; disabled lanes are ignored |
| rdata | Output | DATA_WIDTH | Synchronous read response; valid only in the corresponding read slot |

## Operations and timing

| en | we | Operation | Storage effect |
| --- | --- | --- | --- |
| 0 | any | Idle | None |
| 1 | all zero | Read | None |
| 1 | nonzero | Masked write | Enabled lanes updated; others retained |

A write with no enabled lanes is a read if en=1. Use en=0 to idle. Active requests require known control/address and an in-range address. No reset, ready/valid, public write mode or output enable is provided.

For latency L, a read accepted at edge E0 produces data after E(L-1), available for downstream synchronous sampling at EL. The caller tracks validity. For example:

| Request at edge | E0: read A | E1: write A | E2: idle | E3: read B | E4: idle |
| --- | --- | --- | --- | --- | --- |
| Latency 1, output after edge | A (old data) | Unspecified | Unspecified | B | Unspecified |
| Latency 2, output after edge | Unspecified* | A (old data) | Unspecified | Unspecified | B |

*Assumes no earlier pending read. A later write or idle cannot cancel or corrupt a pending read. Generic four-state simulation exposes invalid slots as X; hardware may hold or change data in those slots. Do not rely on either behavior. Unwritten data is unspecified unless initialized.

## Write lanes

Lane i controls bits i*WRITE_GRANULARITY +: WRITE_GRANULARITY. For DATA_WIDTH=32:

| WRITE_GRANULARITY | WE_WIDTH | Generic legality | Xilinx candidate legality |
| --- | --- | --- | --- |
| 32 | 1 | Legal | Full-word supported subject to native limits |
| 16 | 2 | Legal | Unsupported |
| 8 | 4 | Legal | Supported subject to native limits |
| 4 | 8 | Legal | Unsupported |
| 1 | 32 | Legal | Unsupported |
| 9 | — | Illegal (not a divisor) | Illegal |

With 8-bit lanes, we=4'b0101 updates wdata[7:0] and wdata[23:16], retaining the other bytes. A 36-bit word with 9-bit lanes is also a tested Xilinx configuration.

## Backend capabilities

| Capability | Generic | Xilinx |
| --- | --- | --- |
| Word width / depth | Positive; simulator capacity applies | Wrapper accepts widths 1–4608, depths 2–2^20, total bits <= 150994944 |
| Write lanes | Any positive divisor | Full word, 8 or 9 bits, dividing word width |
| Read latency | 1 or 2 | 1 or 2 |
| Non-power-of-two depth | Supported | Representative cases tested |
| Depth one | Supported | Explicitly rejected |
| INIT_NONE / INIT_ZERO | Supported | Representative cases tested |
| INIT_FILE | Strict hex file | Explicitly rejected |
| RESOURCE | Functional enum check only | AUTO/BLOCK/DISTRIBUTED native mapping |
| Physical qualification | None | Tested configurations only |

The Xilinx envelope is a preliminary parameter-validation boundary, not a claim that every combination fits or is supported on every device. Qualification is limited to the explicit configurations documented in the [P2 record](../../docs/ram-sp-xilinx-plan.md), Vivado 2024.2 and xcku040-ffva1156-2-e. No routed or board qualification. Explicit resource requests must not silently fall back to another resource class.

## Initialization

INIT_NONE does not promise any initial contents (the Xilinx implementation may initialize to zero). INIT_ZERO guarantees zeros. Generic INIT_FILE requires exactly DEPTH hexadecimal words in ascending address order, each fitting DATA_WIDTH, with whitespace separators and no directives or X/Z digits. Paths are relative to the simulation process working directory unless absolute. Xilinx rejects INIT_FILE; portable file ingestion is not implemented. No runtime memory clear is provided.

## Example

A tested Xilinx block-byte geometry (also functionally legal in Generic):

```systemverilog
ftl_ram_sp #(
    .DATA_WIDTH(32),
    .DEPTH(1024),
    .WRITE_GRANULARITY(8),
    .READ_LATENCY(1),
    .RESOURCE(ftl_mem_pkg::MEM_BLOCK)
) u_ram (
    .clk(clk),
    .en(en),
    .we(we),       // 4 bits
    .addr(addr),   // 10 bits
    .wdata(wdata), // 32 bits
    .rdata(rdata)  // 32 bits
);
```

Select Generic by default or Xilinx with Bender target ftl_xilinx. Do not combine backend targets. See the [project README](../../README.md) for build commands and the [module test plan](tests/README.md) for regression results.
