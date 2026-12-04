# Memory Primitive Specification

Status: agreed design baseline (Q01–Q03); initial Generic single-port RAM implementation exists, with verification and backend qualification pending.

## 1. Scope and rationale

This specification applies the [project design philosophy](architecture.md#design-philosophy) to synchronous memories. The public API expresses actual frontend requirements, not the union of vendor macro features. The goal is to prevent unnecessary dependencies on memory technology while keeping implementation thin.

The initial library provides three RAM and two ROM primitives. Native asynchronous reads (including READ_LATENCY=0), a separate LUTRAM interface and XPM_MEMORY_DPDISTRAM are out of scope. A backend may use LUTRAM internally if it meets the synchronous contract and resource requirements. Asymmetric port widths, runtime reset, output register enable, ECC, sleep and vendor-specific features are deferred or excluded. No ready/valid protocol, arbitration or backpressure is provided.

## 2. Common parameters

The interface names follow the agreed [FTL development conventions](development/development.md). Parameters are static.

| Parameter | Type | Default | Contract |
| --- | --- | --- | --- |
| DATA_WIDTH | int unsigned | 32 | Word width in bits, at least 1. |
| DEPTH | int unsigned | 1024 | Number of words, at least 1; non-power-of-two depth allowed. |
| WRITE_GRANULARITY | int unsigned | DATA_WIDTH | Bits per independently enabled write lane; positive divisor of DATA_WIDTH. RAM only. |
| READ_LATENCY | int unsigned | 1 | Synchronous read latency, initially 1 or 2. |
| READ_LATENCY_A/B | int unsigned | 1 each | Independent read latency per read-capable port for TDP RAM and DP ROM. |
| COMMON_CLOCK | bit | 1 | For dual-port memories; both clock inputs must be connected to the same clock network when set. Otherwise independent clocks are permitted. |
| INIT_MODE | mem_init_mode_e | INIT_NONE | RAM initialization: none, zero or file. |
| INIT_FILE | string | "" | Initialization file; see section 6. |
| RESOURCE | mem_resource_e | MEM_AUTO | Physical resource requirement; see section 7. |
| ADDR_WIDTH | localparam | max(1, clog2(DEPTH)) | Derived address width; not overridable. |
| WE_WIDTH | localparam | DATA_WIDTH / WRITE_GRANULARITY | Derived write-enable width; RAM only, not overridable. |

Require word writes as the baseline; 8-bit lanes are the initial masked-write support target. Other lane widths (including 1, 9 and 10 bits) are optional, dependent on backend, memory mode and resource. A mathematically legal configuration is not necessarily supported in hardware. Validate the complete parameter combination. No implicit rounding, mask truncation or altered latency. Guard derived widths against invalid zero parameters so diagnostics can be issued.

## 3. Port and operation model

All operations are sampled on the rising edge of the corresponding port clock. Addresses are word indices. Lane i covers bits i*WRITE_GRANULARITY +: WRITE_GRANULARITY; enable bit i updates only that lane. Disabled lanes retain their stored bits.

| Port kind | Inputs | Outputs |
| --- | --- | --- |
| Read | clk, en, addr | rdata |
| Write | clk, we[WE_WIDTH], addr, wdata | None |
| Read/write | clk, en, we[WE_WIDTH], addr, wdata | rdata |

The write-only port has no separate enable: zero write enable means idle. The read/write port has the following operation table.

| en | we | Operation | Array effect | Corresponding read response |
| --- | --- | --- | --- | --- |
| 0 | any | Idle | None | Unspecified |
| 1 | all zero | Read | None | Defined for initialized/written data and legal access |
| 1 | any nonzero | Masked write | Enabled lanes updated | Unspecified |

A zero-mask write that must not initiate a read shall be represented as idle by the caller. A read-only port reads when en=1, otherwise idles. There is no separate scalar write enable, mask, read enable on a read/write port, or response-valid port. The caller derives read requests from en && !(|we) on read/write ports and en on read ports, and tracks validity according to latency. Active requests must use in-range addresses and known control signals; address/data on idle ports need not be meaningful, and disabled write lanes need not contain meaningful data.

### 3.1 Read latency and validity

A read sampled at edge E[k] produces its result after E[k+L-1], available for downstream synchronous sampling at E[k+L], where L is READ_LATENCY for the relevant port. For L=1 the result is available immediately after the accepting edge (subject to propagation delay); for L=2 it is available after the following edge. Each port accepts one operation per cycle; no stalls or dynamic latency are permitted.

A later write or idle operation must not cancel, delay or corrupt a previously accepted legal read. Output validity is tied to the operation at the corresponding earlier edge, not to the current write enable. The caller must not rely on output stability, retention, or any particular value outside valid response windows. The hardware may happen to hold old data or expose other data; this is not a contractual guarantee.

### 3.2 No public WRITE_MODE

There is no WRITE_MODE parameter and no public READ_FIRST, WRITE_FIRST or NO_CHANGE guarantee. A write is not a read request. Only the result of an accepted legal read is guaranteed, and only during its response window. A design requiring read-during-write behavior or retention of the last read must explicitly implement the appropriate higher-level behavior or use a suitable platform-specific primitive. Do not emulate such features in this library.

Backends may configure any native RDW mode compatible with legal read and write operations, including modes that minimize area, power or timing cost. No additional register, bypass or control path shall be introduced merely to reproduce an unspecified output.

### 3.3 Generic X exposure

The Generic simulation backend shall have the capability to expose unspecified read outputs as SystemVerilog 'x; enable this diagnostic behavior by default in four-state functional simulation. In this mode every output slot without a corresponding valid read (including startup, idle and write response slots) shall be X. Valid read slots must preserve the correct data, including unknown bits from unwritten/uninitialized lanes. X injection affects only the read output, never otherwise legal writes or valid pending reads.

For latency 2, pipeline the read result and its validity together (or pipeline X-valued response slots); do not gate the final output using the current request. A Generic model can use the following conceptual latency-1 pattern:

```systemverilog
always @(posedge clk) begin
    rdata <= 'x;
    if (en) begin
        if (|we) begin
            for (int i = 0; i < WE_WIDTH; i++) begin
                if (we[i]) begin
                    mem[addr][i*WRITE_GRANULARITY +: WRITE_GRANULARITY]
                        <= wdata[i*WRITE_GRANULARITY +: WRITE_GRANULARITY];
                end
            end
        end else begin
            rdata <= mem[addr];
        end
    end
end
```

This is a behavioral illustration, not complete synthesizable implementation or collision checker. A future simulation-only diagnostic switch may be useful, but its mechanism is not part of the public memory API. No physical backend is required to generate X or add logic to reproduce this diagnostic. Two-state simulators cannot faithfully expose four-state X; randomized unspecified values may provide complementary checks. Formal non-interference checks are deferred under the [verification methodology](verification.md). Do not claim two-state X detection. Tests compare valid read data and array effects, not unspecified outputs across backends.

## 4. Public module interfaces

All five modules use ordinary SystemVerilog ports. The following declarations specify the intended signatures, using the agreed FTL naming conventions. No vendor-specific parameters are exposed.

```systemverilog
package ftl_mem_pkg;
    typedef enum int unsigned {
        INIT_NONE, INIT_ZERO, INIT_FILE
    } mem_init_mode_e;
    typedef enum int unsigned {
        MEM_AUTO, MEM_BLOCK, MEM_DISTRIBUTED
    } mem_resource_e;
endpackage
```

### 4.1 Single-port RAM

```systemverilog
module ftl_ram_sp #(
    parameter int unsigned DATA_WIDTH = 32,
    parameter int unsigned DEPTH = 1024,
    parameter int unsigned WRITE_GRANULARITY = DATA_WIDTH,
    parameter int unsigned READ_LATENCY = 1,
    parameter ftl_mem_pkg::mem_init_mode_e INIT_MODE = ftl_mem_pkg::INIT_NONE,
    parameter string INIT_FILE = "",
    parameter ftl_mem_pkg::mem_resource_e RESOURCE = ftl_mem_pkg::MEM_AUTO,
    localparam int unsigned ADDR_WIDTH = (DEPTH > 1) ? $clog2(DEPTH) : 1,
    localparam int unsigned WE_WIDTH = (WRITE_GRANULARITY > 0 && DATA_WIDTH >= WRITE_GRANULARITY)
        ? DATA_WIDTH / WRITE_GRANULARITY : 1
) (
    input logic clk,
    input logic en,
    input logic [WE_WIDTH-1:0] we,
    input logic [ADDR_WIDTH-1:0] addr,
    input logic [((DATA_WIDTH > 0) ? DATA_WIDTH : 1)-1:0] wdata,
    output logic [((DATA_WIDTH > 0) ? DATA_WIDTH : 1)-1:0] rdata
);
```

For Single-port RAM, guard the data port dimensions when DATA_WIDTH is zero so that the invalid parameter can be diagnosed without elaborating an enormous unsigned range. This does not legalize zero width or change the interface of any legal configuration. All backend declarations must preserve this guard.

### 4.2 Simple dual-port RAM

```systemverilog
module ftl_ram_sdp #(
    parameter int unsigned DATA_WIDTH = 32,
    parameter int unsigned DEPTH = 1024,
    parameter int unsigned WRITE_GRANULARITY = DATA_WIDTH,
    parameter int unsigned READ_LATENCY = 1,
    parameter bit COMMON_CLOCK = 1'b1,
    parameter ftl_mem_pkg::mem_init_mode_e INIT_MODE = ftl_mem_pkg::INIT_NONE,
    parameter string INIT_FILE = "",
    parameter ftl_mem_pkg::mem_resource_e RESOURCE = ftl_mem_pkg::MEM_AUTO,
    localparam int unsigned ADDR_WIDTH = (DEPTH > 1) ? $clog2(DEPTH) : 1,
    localparam int unsigned WE_WIDTH = (WRITE_GRANULARITY > 0 && DATA_WIDTH >= WRITE_GRANULARITY)
        ? DATA_WIDTH / WRITE_GRANULARITY : 1
) (
    input logic wr_clk,
    input logic [WE_WIDTH-1:0] wr_we,
    input logic [ADDR_WIDTH-1:0] wr_addr,
    input logic [DATA_WIDTH-1:0] wr_data,
    input logic rd_clk,
    input logic rd_en,
    input logic [ADDR_WIDTH-1:0] rd_addr,
    output logic [DATA_WIDTH-1:0] rd_data
);
```

### 4.3 True dual-port RAM

```systemverilog
module ftl_ram_tdp #(
    parameter int unsigned DATA_WIDTH = 32,
    parameter int unsigned DEPTH = 1024,
    parameter int unsigned WRITE_GRANULARITY = DATA_WIDTH,
    parameter int unsigned READ_LATENCY_A = 1,
    parameter int unsigned READ_LATENCY_B = 1,
    parameter bit COMMON_CLOCK = 1'b1,
    parameter ftl_mem_pkg::mem_init_mode_e INIT_MODE = ftl_mem_pkg::INIT_NONE,
    parameter string INIT_FILE = "",
    parameter ftl_mem_pkg::mem_resource_e RESOURCE = ftl_mem_pkg::MEM_AUTO,
    localparam int unsigned ADDR_WIDTH = (DEPTH > 1) ? $clog2(DEPTH) : 1,
    localparam int unsigned WE_WIDTH = (WRITE_GRANULARITY > 0 && DATA_WIDTH >= WRITE_GRANULARITY)
        ? DATA_WIDTH / WRITE_GRANULARITY : 1
) (
    input logic a_clk,
    input logic a_en,
    input logic [WE_WIDTH-1:0] a_we,
    input logic [ADDR_WIDTH-1:0] a_addr,
    input logic [DATA_WIDTH-1:0] a_wdata,
    output logic [DATA_WIDTH-1:0] a_rdata,
    input logic b_clk,
    input logic b_en,
    input logic [WE_WIDTH-1:0] b_we,
    input logic [ADDR_WIDTH-1:0] b_addr,
    input logic [DATA_WIDTH-1:0] b_wdata,
    output logic [DATA_WIDTH-1:0] b_rdata
);
```

### 4.4 Single-port ROM

```systemverilog
module ftl_rom_sp #(
    parameter int unsigned DATA_WIDTH = 32,
    parameter int unsigned DEPTH = 1024,
    parameter int unsigned READ_LATENCY = 1,
    parameter string INIT_FILE = "",
    parameter ftl_mem_pkg::mem_resource_e RESOURCE = ftl_mem_pkg::MEM_AUTO,
    localparam int unsigned ADDR_WIDTH = (DEPTH > 1) ? $clog2(DEPTH) : 1
) (
    input logic clk,
    input logic en,
    input logic [ADDR_WIDTH-1:0] addr,
    output logic [DATA_WIDTH-1:0] rdata
);
```

### 4.5 Dual-port ROM

```systemverilog
module ftl_rom_dp #(
    parameter int unsigned DATA_WIDTH = 32,
    parameter int unsigned DEPTH = 1024,
    parameter int unsigned READ_LATENCY_A = 1,
    parameter int unsigned READ_LATENCY_B = 1,
    parameter bit COMMON_CLOCK = 1'b1,
    parameter string INIT_FILE = "",
    parameter ftl_mem_pkg::mem_resource_e RESOURCE = ftl_mem_pkg::MEM_AUTO,
    localparam int unsigned ADDR_WIDTH = (DEPTH > 1) ? $clog2(DEPTH) : 1
) (
    input logic a_clk,
    input logic a_en,
    input logic [ADDR_WIDTH-1:0] a_addr,
    output logic [DATA_WIDTH-1:0] a_rdata,
    input logic b_clk,
    input logic b_en,
    input logic [ADDR_WIDTH-1:0] b_addr,
    output logic [DATA_WIDTH-1:0] b_rdata
);
```

## 5. Multi-port collision contract

Same-address read/read and different-address accesses are legal. Simultaneous same-address write/write (even disjoint lanes) is illegal. Same-address cross-port read/write within a hardware collision window is outside the portable contract; callers shall avoid it, not merely ignore the read data, because some hardware conditions may affect array contents. No collision priority or recovery is guaranteed. For common-clock memories, simultaneous means the same accepting edge. For independent clocks, the caller must satisfy device-specific collision restrictions, which cannot be modeled exactly by comparing simulation timestamps. Dual-clock memory is not itself a CDC protocol. Generic diagnostics should detect observable illegal accesses without pretending to model physical collision windows.

## 6. Initialization

RAM: INIT_NONE leaves array contents unspecified until written (Generic uses X); INIT_ZERO initializes all words to zero; INIT_FILE loads the specified file. ROM: empty INIT_FILE means zero-filled; nonempty means file initialization. No runtime reset or implicit memory clearing. Initialization is distinct from output validity: even initialized memories have no valid output before a read completes.

Initial file-format baseline: a plain hexadecimal word sequence compatible with $readmemh, in ascending word-address order starting at zero, exactly DEPTH words, each fitting DATA_WIDTH; whitespace is permitted. No address directives or unknown digits in the portable file format. A file must exist and be valid when requested; reject invalid mode/file combinations and invalid files rather than silently substituting zeros. Backends may convert the file format for vendor tools. For the initial Generic RAM implementation, relative INIT_FILE paths resolve from the simulator process working directory; the caller is responsible for staging the file there or supplying an absolute path. Backend-specific synthesis and packaging requirements remain to be documented before qualification. Hardware backends must reject unsupported initialization requirements.

## 7. Resource selection (Q03)

RESOURCE is a public enum, not a vendor parameter passthrough.

| Value | Meaning |
| --- | --- |
| MEM_AUTO | Delegate selection to the backend among eligible implementations satisfying all functional and implementation constraints. |
| MEM_BLOCK | Require block memory for the storage array. |
| MEM_DISTRIBUTED | Require distributed memory for the storage array. |

Explicit resource selection is a requirement, never a hint. No implicit cross-category fallback, no fallback from unsupported parameter combinations, no hidden feature emulation. MEM_AUTO is unconstrained selection, not permission to silently relax any requirement. If there is no eligible implementation, report an error. A backend must document its resource classification and supported parameter combinations. There is no obligation to expose every vendor resource (e.g. UltraRAM, FF storage, ECC); additional categories or vendor override mechanisms are not part of the initial API. Use native platform primitives directly when specialized capabilities are required.

Candidate classifications (not a validated support matrix): AMD BRAM / Intel M10K or M20K / Lattice EBR as BLOCK; AMD LUTRAM / Intel MLAB / Lattice distributed RAM as DISTRIBUTED. Other resources are not implicitly assigned a category. A backend may implement width/depth composition, padding, enable translation, address decode and necessary output selection without violating resource requirements. Native output registers are preferred for latency 2. No arbitrary external pipelines, read-modify-write or write bypass to emulate unrequested features. Synchronous LUTRAM adaptation is optional and its costs must be documented; no automatic implementation is promised.

Generic simulation validates enum and functional parameters but does not claim physical resource compliance. Vendor builds shall fail as early as possible for unsupported combinations and verify explicit resource requirements in synthesis/implementation reports. A synthesis attribute alone is not proof of mapping. Define documented checks and any narrowly scoped exemption for optimized-away/unobservable storage before claiming deployment qualification.

## 8. Verification and qualification

Follow [verification.md](verification.md) for the shared methodology, dual-simulator requirements, separate normal/X/negative tests, explicit parameter cases and hardware qualification. The following requirements are memory-specific.

- Test all five interfaces, supported read latencies, continuous and sparse requests, interleaved reads/writes, masks, boundaries, non-power-of-two depths, depth one, initialization, and common/independent clocks.
- Scoreboard only defined read responses; check memory effects, pending reads during later writes/idle, and independent port timing.
- Four-state Generic tests shall verify X exposure at startup, idle and write response slots, including latency 2 and unwritten lanes. Test that valid reads are not poisoned by a later request.
- Check illegal configurations, out-of-range active addresses, collision diagnostics, and required resource mappings. Two-state simulation may use randomized unspecified values to check that caller-visible valid behavior does not depend on invalid output values; formal tests are deferred.
- Record support by backend, device family, tool version and complete parameter configuration; do not infer hardware support from a Generic simulation pass.

## 9. Decisions and remaining implementation work

| ID | Decision |
| --- | --- |
| M01–M03 | Five synchronous memory interfaces; no native asynchronous read/LUTRAM public interface; LUTRAM permitted internally if compliant. |
| M04–M06 | Word geometry, vector write enable, parameterized divisible lane granularity with explicit backend support. |
| M07–M09 | No WRITE_MODE; guarantee only valid read response slots; Generic exposes X diagnostically. |
| M10–M13 | Read latency 1/2; common/independent clocks; no runtime reset or REGCE. |
| M14–M15 | Explicit initialization; caller avoids same-address cross-port collisions involving writes. |
| M16–M18 | AUTO/BLOCK/DISTRIBUTED; explicit requirements; no silent fallback. |
| M19–M20 | Native resource composition permitted; feature emulation generally excluded. |

Q01–Q03 architectural decisions are closed. Before implementation/qualification, apply the agreed development workflow in [development/development.md](development/development.md) and establish exact backend capability matrices, portable file path handling, diagnostic implementation, resource report checks and tests. No RTL implementation, compilation or hardware qualification is implied by this specification.

## 10. References

- [Chisel memory semantics](https://www.chisel-lang.org/docs/explanations/memories): undefined read outputs and read/write collision semantics.
- [OpenTitan prim_ram discussion](https://github.com/lowRISC/opentitan/issues/2201): read response behavior.
- [Yosys memory handling](https://yosyshq.readthedocs.io/projects/yosys/en/stable/using_yosys/synthesis/memory.html): inference patterns and collision constraints.
- [AMD Vivado synthesis UG901](https://docs.amd.com/r/en-US/ug901-vivado-synthesis): RAM inference, RDW and resource attributes.
- [AMD UltraScale libraries UG974](https://docs.amd.com/r/en-US/ug974-vivado-ultrascale-libraries): XPM memory macros.
- [Altera AN 307 memory modes](https://docs.altera.com/r/docs/683562/24.1/an-307-altera-fpga-design-flow-for-amd-xilinx-users/memory-mode): cross-vendor comparison.
- [PULP tech_cells_generic](https://github.com/pulp-platform/tech_cells_generic): SRAM interface and implementation selection.
