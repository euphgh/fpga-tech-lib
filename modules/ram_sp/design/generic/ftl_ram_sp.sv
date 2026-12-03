// Single-port synchronous RAM: Generic functional reference implementation.
// Only accepted reads have defined response slots; other slots expose X.
// File initialization accepts exactly DEPTH whitespace-separated hex words.
// This model is simulation-only until separately qualified for synthesis.
// See docs/memory.md for the public contract.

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

    if (VALID_PUBLIC_CONFIG) begin : gen_memory
        logic [DATA_WIDTH-1:0] mem[0:DEPTH-1];
        logic [DATA_WIDTH-1:0] read_q;
        logic address_in_range;

        // Kept separate so the assertion condition remains readable.
        assign address_in_range = ({1'b0, addr} < (ADDR_WIDTH + 1)'(DEPTH));

        // Runtime caller-contract checks; stateless and synthesis-excluded.
        `FTL_ASSERT(check_unknown_enable, clk, 1'b0, !$isunknown(en),
                    "[FTL_RAM_SP_UNKNOWN_CONTROL] en is unknown")
        `FTL_ASSERT(check_unknown_control, clk, !en, !($isunknown(we) || $isunknown(addr)),
                    "[FTL_RAM_SP_UNKNOWN_CONTROL] Active we or addr is unknown")
        `FTL_ASSERT(check_active_address, clk, !en, $isunknown(addr) || address_in_range,
                    "[FTL_RAM_SP_INVALID_ADDR] Active address is out of range")

        // A strict parser avoids simulator-dependent readmemh truncation,
        // short-file handling, address directives and unknown digits.
        task automatic load_init_file();
            int fd;
            int ch;
            int unsigned count;
            logic [3:0] digit;
            logic [DATA_WIDTH+3:0] extended_word;
            logic [DATA_WIDTH-1:0] word_value;
            bit in_word;
            bit whitespace;

            fd = $fopen(INIT_FILE, "r");
            `FTL_ASSERT_PROC_REQUIRED(check_file_open, fd != 0,
                $sformatf("[FTL_RAM_SP_INIT_OPEN] Cannot open %s", INIT_FILE))
            count = 0;
            word_value = '0;
            in_word = 0;
            ch = $fgetc(fd);
            while (ch != -1) begin
                whitespace = ch inside {9, 10, 11, 12, 13, 32};
                if (whitespace) begin
                    if (in_word) begin
                        `FTL_ASSERT_PROC_REQUIRED(check_word_count, count < DEPTH,
                            $sformatf("[FTL_RAM_SP_INIT_COUNT] Too many words in %s", INIT_FILE))
                        mem[count] = word_value;
                        count = count + 1;
                        word_value = '0;
                        in_word = 0;
                    end
                end else begin
                    if ((ch >= 48) && (ch <= 57)) begin
                        digit = 4'(ch - 48);
                    end else if ((ch >= 65) && (ch <= 70)) begin
                        digit = 4'(ch - 65 + 10);
                    end else if ((ch >= 97) && (ch <= 102)) begin
                        digit = 4'(ch - 97 + 10);
                    end else begin
                        `FTL_ASSERT_PROC_REQUIRED(check_hex_digit, 1'b0,
                            $sformatf("[FTL_RAM_SP_INIT_DIGIT] Invalid hexadecimal digit in %s",
                                      INIT_FILE))
                    end
                    extended_word = {word_value, digit};
                    `FTL_ASSERT_PROC_REQUIRED(check_word_width,
                        !(|extended_word[DATA_WIDTH+3:DATA_WIDTH]),
                        $sformatf("[FTL_RAM_SP_INIT_WIDTH] Word exceeds DATA_WIDTH in %s",
                                  INIT_FILE))
                    word_value = extended_word[DATA_WIDTH-1:0];
                    in_word = 1;
                end
                ch = $fgetc(fd);
            end
            if (in_word) begin
                `FTL_ASSERT_PROC_REQUIRED(check_final_word_count, count < DEPTH,
                    $sformatf("[FTL_RAM_SP_INIT_COUNT] Too many words in %s", INIT_FILE))
                mem[count] = word_value;
                count = count + 1;
            end
            $fclose(fd);
            `FTL_ASSERT_PROC_REQUIRED(check_exact_word_count, count == DEPTH,
                $sformatf("[FTL_RAM_SP_INIT_COUNT] Expected %0d words, got %0d", DEPTH, count))
        endtask

        initial begin : initialize_memory
            case (INIT_MODE)
                INIT_NONE: begin
                    for (int unsigned i = 0; i < DEPTH; i++) begin
                        mem[i] = 'x;
                    end
                end
                INIT_ZERO: begin
                    for (int unsigned i = 0; i < DEPTH; i++) begin
                        mem[i] = '0;
                    end
                end
                ftl_mem_pkg::INIT_FILE: begin
                    load_init_file();
                end
                default: begin
                    // Rejected by the static checks above.
                end
            endcase
        end

        // Ordinary always permits explicit behavioral initialization of mem.
        // Each clock edge produces exactly one response slot.
        always @(posedge clk) begin
            read_q <= 'x;
            if (en === 1'b1) begin
                if (|we) begin
                    // Independent lanes retain disabled bits.
                    for (int unsigned i = 0; i < WE_WIDTH; i++) begin
                        if (we[i]) begin
                            mem[addr][i*WRITE_GRANULARITY +: WRITE_GRANULARITY]
                                <= wdata[i*WRITE_GRANULARITY +: WRITE_GRANULARITY];
                        end
                    end
                end else begin
                    read_q <= mem[addr];
                end
            end
        end

        if (READ_LATENCY == 1) begin : gen_latency_one
            assign rdata = read_q;
        end else begin : gen_latency_two
            logic [DATA_WIDTH-1:0] read_delay_q;

            // Advance every response slot, including X, regardless of current en/we.
            always_ff @(posedge clk) begin
                read_delay_q <= read_q;
            end

            assign rdata = read_delay_q;
        end
    end else begin : gen_invalid
        assign rdata = 'x;
    end
endmodule
