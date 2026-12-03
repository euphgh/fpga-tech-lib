// Xilinx single-port RAM using the installed XPM native implementation.
// Public contract: docs/memory.md; qualification scope: docs/ram-sp-xilinx-plan.md.
// Invalid response slots are unspecified; no Generic X injection is required.
// INIT_FILE is explicitly unsupported until portable file ingestion is qualified.

// Usage and backend limitations: modules/ram_sp/README.md.
`include "ftl_assert.svh"

module ftl_ram_sp #(
    // Bits per stored word.
    parameter int unsigned DATA_WIDTH = 32,
    // Number of addressable words.
    parameter int unsigned DEPTH = 1024,
    // Bits per independently enabled write lane; positive divisor of DATA_WIDTH.
    parameter int unsigned WRITE_GRANULARITY = DATA_WIDTH,
    // Synchronous read latency in cycles (1 or 2).
    parameter int unsigned READ_LATENCY = 1,
    // Initial contents policy.
    parameter ftl_mem_pkg::mem_init_mode_e INIT_MODE = ftl_mem_pkg::INIT_NONE,
    // Initialization file path; nonempty only in file mode.
    parameter string INIT_FILE = "",
    // Requested physical storage category; see module README for support.
    parameter ftl_mem_pkg::mem_resource_e RESOURCE = ftl_mem_pkg::MEM_AUTO,

    // Derived word-address width, guarded for invalid dimensions.
    localparam int unsigned ADDR_WIDTH = (DEPTH > 1) ? $clog2(DEPTH) : 1,
    // Derived write-enable lane count, guarded for invalid dimensions.
    localparam int unsigned WE_WIDTH = (WRITE_GRANULARITY > 0 && DATA_WIDTH >= WRITE_GRANULARITY)
        ? DATA_WIDTH / WRITE_GRANULARITY : 1
) (
    // Rising-edge operation clock.
    input logic clk,
    // Operation enable; zero means idle.
    input logic en,
    // Write-lane enables; all zero with en asserted requests a read.
    input logic [WE_WIDTH-1:0] we,
    // Word address; must be in range for active operations.
    input logic [ADDR_WIDTH-1:0] addr,
    // Write data; disabled lanes are ignored.
    input logic [((DATA_WIDTH > 0) ? DATA_WIDTH : 1)-1:0] wdata,
    // Read response; caller tracks validity according to READ_LATENCY.
    output logic [((DATA_WIDTH > 0) ? DATA_WIDTH : 1)-1:0] rdata
);
    localparam longint unsigned MEMORY_BITS = 64'(DATA_WIDTH) * 64'(DEPTH);
    // XPM compares integer aliases with packed string literals in Vivado synthesis.
    localparam MEMORY_KIND = (RESOURCE == ftl_mem_pkg::MEM_BLOCK) ? "block" :
        ((RESOURCE == ftl_mem_pkg::MEM_DISTRIBUTED) ? "distributed" : "auto");

    import ftl_mem_pkg::INIT_NONE;
    import ftl_mem_pkg::INIT_ZERO;
    import ftl_mem_pkg::MEM_AUTO;
    import ftl_mem_pkg::MEM_BLOCK;
    import ftl_mem_pkg::MEM_DISTRIBUTED;

    // Reuse each legality predicate for both diagnostics and elaboration guards.
    localparam bit VALID_WIDTH = DATA_WIDTH > 0;
    localparam bit VALID_DEPTH = DEPTH > 0;
    localparam bit VALID_GRANULARITY = (WRITE_GRANULARITY > 0)
        && (DATA_WIDTH % ((WRITE_GRANULARITY > 0) ? WRITE_GRANULARITY : 1) == 0);
    localparam bit VALID_LATENCY = (READ_LATENCY == 1) || (READ_LATENCY == 2);
    localparam bit VALID_INIT_MODE =
        INIT_MODE inside {INIT_NONE, INIT_ZERO, ftl_mem_pkg::INIT_FILE};
    localparam bit VALID_INIT_FILE = (INIT_MODE == ftl_mem_pkg::INIT_FILE) == (INIT_FILE != "");
    localparam bit VALID_RESOURCE = RESOURCE inside {MEM_AUTO, MEM_BLOCK, MEM_DISTRIBUTED};

    localparam bit VALID_PUBLIC_CONFIG = VALID_WIDTH && VALID_DEPTH && VALID_GRANULARITY
        && VALID_LATENCY && VALID_INIT_MODE && VALID_INIT_FILE && VALID_RESOURCE;

    `FTL_PARAM_CHECK(check_width, VALID_WIDTH,
                     "[FTL_RAM_SP_INVALID_WIDTH] DATA_WIDTH must be positive")
    `FTL_PARAM_CHECK(check_depth, VALID_DEPTH,
                     "[FTL_RAM_SP_INVALID_DEPTH] DEPTH must be positive")
    `FTL_PARAM_CHECK(check_granularity, VALID_GRANULARITY,
                     "[FTL_RAM_SP_INVALID_GRANULARITY] Invalid write lane geometry")
    `FTL_PARAM_CHECK(check_latency, VALID_LATENCY,
                     "[FTL_RAM_SP_INVALID_LATENCY] READ_LATENCY must be 1 or 2")
    `FTL_PARAM_CHECK(check_init_mode, VALID_INIT_MODE,
                     "[FTL_RAM_SP_INVALID_INIT_MODE] Invalid initialization mode")
    `FTL_PARAM_CHECK(check_init_file, VALID_INIT_FILE,
                     "[FTL_RAM_SP_INVALID_INIT_FILE] INIT_MODE and INIT_FILE disagree")
    `FTL_PARAM_CHECK(check_resource, VALID_RESOURCE,
                     "[FTL_RAM_SP_INVALID_RESOURCE] Invalid resource category")

    localparam bit VALID_XPM_INIT = INIT_MODE != ftl_mem_pkg::INIT_FILE;
    localparam bit VALID_XPM_DEPTH = DEPTH >= 2;
    localparam bit VALID_XPM_SIZE =
        (DATA_WIDTH <= 4608) && (ADDR_WIDTH <= 20) && (MEMORY_BITS <= 150994944);
    localparam bit VALID_XPM_LANE =
        (WRITE_GRANULARITY == DATA_WIDTH) || (WRITE_GRANULARITY == 8) || (WRITE_GRANULARITY == 9);
    localparam bit VALID_XPM_CONFIG = VALID_XPM_INIT && VALID_XPM_DEPTH
        && VALID_XPM_SIZE && VALID_XPM_LANE;

    // Report native capability failures only after the public configuration is legal.
    `FTL_PARAM_CHECK(check_xpm_init, !VALID_PUBLIC_CONFIG || VALID_XPM_INIT,
                     "[FTL_RAM_SP_XILINX_INIT_FILE] File initialization is not qualified")
    `FTL_PARAM_CHECK(check_xpm_depth, !VALID_PUBLIC_CONFIG || VALID_XPM_DEPTH,
                     "[FTL_RAM_SP_XILINX_DEPTH] XPM requires at least two words")
    `FTL_PARAM_CHECK(check_xpm_size, !VALID_PUBLIC_CONFIG || VALID_XPM_SIZE,
                     "[FTL_RAM_SP_XILINX_SIZE] Geometry exceeds XPM limits")
    `FTL_PARAM_CHECK(check_xpm_lane, !VALID_PUBLIC_CONFIG || VALID_XPM_LANE,
                     "[FTL_RAM_SP_XILINX_LANE] XPM requires word, 8-bit or 9-bit lanes")

    // Do not elaborate the native macro for an invalid configuration.
    if (!VALID_PUBLIC_CONFIG || !VALID_XPM_CONFIG) begin : gen_invalid
        assign rdata = 'x;
    end else begin : gen_memory
        logic address_in_range;

        assign address_in_range = ({1'b0, addr} < (ADDR_WIDTH + 1)'(DEPTH));

        // READ_FIRST is required for distributed SPRAM in Vivado 2024.2.
        // Constant regcea advances a pending latency-2 response even on idle/write.
        // Both modes may initialize to zero: INIT_NONE promises no initial value.
        xpm_memory_spram #(
            .MEMORY_SIZE(int'(MEMORY_BITS)),
            .MEMORY_PRIMITIVE(MEMORY_KIND),
            .MEMORY_INIT_FILE("none"),
            .MEMORY_INIT_PARAM("0"),
            .USE_MEM_INIT(1),
            .USE_MEM_INIT_MMI(0),
            .MEMORY_OPTIMIZATION("true"),
            .ECC_MODE("no_ecc"),
            .AUTO_SLEEP_TIME(0),
            .WAKEUP_TIME("disable_sleep"),
            .MESSAGE_CONTROL(0),
            .SIM_ASSERT_CHK(1),
            .WRITE_DATA_WIDTH_A(DATA_WIDTH),
            .READ_DATA_WIDTH_A(DATA_WIDTH),
            .BYTE_WRITE_WIDTH_A(WRITE_GRANULARITY),
            .ADDR_WIDTH_A(ADDR_WIDTH),
            .READ_LATENCY_A(READ_LATENCY),
            .WRITE_MODE_A("read_first"),
            .READ_RESET_VALUE_A("0"),
            .RST_MODE_A("SYNC")
        ) u_memory (
            .clka(clk),
            .ena(en),
            .wea(we),
            .addra(addr),
            .dina(wdata),
            .douta(rdata),
            .regcea(1'b1),
            .rsta(1'b0),
            .sleep(1'b0),
            .injectsbiterra(1'b0),
            .injectdbiterra(1'b0),
            .sbiterra(),
            .dbiterra()
        );

        // Runtime caller-contract checks; excluded from synthesis and stateless.
        `FTL_ASSERT(check_unknown_enable, clk, 1'b0, !$isunknown(en),
                    "[FTL_RAM_SP_UNKNOWN_CONTROL] en is unknown")
        `FTL_ASSERT(check_unknown_control, clk, !en, !($isunknown(we) || $isunknown(addr)),
                    "[FTL_RAM_SP_UNKNOWN_CONTROL] Active we or addr is unknown")
        `FTL_ASSERT(check_active_address, clk, !en, $isunknown(addr) || address_in_range,
                    "[FTL_RAM_SP_INVALID_ADDR] Active address is out of range")
    end
endmodule
