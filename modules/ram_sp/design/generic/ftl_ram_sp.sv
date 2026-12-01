// Single-port synchronous RAM: Generic functional reference implementation.
// Only accepted reads have defined response slots; other slots expose X.
// File initialization accepts exactly DEPTH whitespace-separated hex words.
// This model is simulation-only until separately qualified for synthesis.
// See docs/memory.md for the public contract.

// Usage and backend limitations: modules/ram_sp/README.md.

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

    localparam bit VALID_GEOMETRY =
        (DATA_WIDTH > 0) && (DEPTH > 0) && (WRITE_GRANULARITY > 0)
        && (DATA_WIDTH % ((WRITE_GRANULARITY > 0) ? WRITE_GRANULARITY : 1) == 0);

    // Keep invalid configurations out of array and part-select elaboration.
    task automatic check_parameters();
        if (DATA_WIDTH == 0) begin
            $fatal(1, "[FTL_RAM_SP_INVALID_WIDTH] DATA_WIDTH must be positive");
        end
        if (DEPTH == 0) begin
            $fatal(1, "[FTL_RAM_SP_INVALID_DEPTH] DEPTH must be positive");
        end
        if (!VALID_GEOMETRY) begin
            $fatal(1, "[FTL_RAM_SP_INVALID_GRANULARITY] Invalid write lane geometry");
        end
        if ((READ_LATENCY != 1) && (READ_LATENCY != 2)) begin
            $fatal(1, "[FTL_RAM_SP_INVALID_LATENCY] READ_LATENCY must be 1 or 2");
        end
        if ((INIT_MODE inside {INIT_NONE, INIT_ZERO, ftl_mem_pkg::INIT_FILE}) !== 1'b1) begin
            $fatal(1, "[FTL_RAM_SP_INVALID_INIT_MODE] Invalid initialization mode");
        end
        if ((INIT_MODE == ftl_mem_pkg::INIT_FILE) != (INIT_FILE != "")) begin
            $fatal(1, "[FTL_RAM_SP_INVALID_INIT_FILE] INIT_MODE and INIT_FILE disagree");
        end
        if ((RESOURCE inside {MEM_AUTO, MEM_BLOCK, MEM_DISTRIBUTED}) !== 1'b1) begin
            $fatal(1, "[FTL_RAM_SP_INVALID_RESOURCE] Invalid resource category");
        end
    endtask

    if (VALID_GEOMETRY && ((READ_LATENCY == 1) || (READ_LATENCY == 2))) begin : gen_memory
        logic [DATA_WIDTH-1:0] mem[0:DEPTH-1];
        logic [DATA_WIDTH-1:0] read_q;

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
            if (fd == 0) begin
                $fatal(1, "[FTL_RAM_SP_INIT_OPEN] Cannot open %s", INIT_FILE);
            end
            count = 0;
            word_value = '0;
            in_word = 0;
            ch = $fgetc(fd);
            while (ch != -1) begin
                whitespace = ch inside {9, 10, 11, 12, 13, 32};
                if (whitespace) begin
                    if (in_word) begin
                        if (count >= DEPTH) begin
                            $fatal(1, "[FTL_RAM_SP_INIT_COUNT] Too many words in %s", INIT_FILE);
                        end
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
                        $fatal(1, "[FTL_RAM_SP_INIT_DIGIT] Invalid hexadecimal digit in %s",
                               INIT_FILE);
                    end
                    extended_word = {word_value, digit};
                    if (|extended_word[DATA_WIDTH+3:DATA_WIDTH]) begin
                        $fatal(1, "[FTL_RAM_SP_INIT_WIDTH] Word exceeds DATA_WIDTH in %s",
                               INIT_FILE);
                    end
                    word_value = extended_word[DATA_WIDTH-1:0];
                    in_word = 1;
                end
                ch = $fgetc(fd);
            end
            if (in_word) begin
                if (count >= DEPTH) begin
                    $fatal(1, "[FTL_RAM_SP_INIT_COUNT] Too many words in %s", INIT_FILE);
                end
                mem[count] = word_value;
                count = count + 1;
            end
            $fclose(fd);
            if (count != DEPTH) begin
                $fatal(1, "[FTL_RAM_SP_INIT_COUNT] Expected %0d words, got %0d", DEPTH, count);
            end
        endtask

        initial begin : initialize_memory
            check_parameters();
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
                    if (INIT_FILE != "") begin
                        load_init_file();
                    end
                end
                default: begin
                    // Rejected by check_parameters.
                end
            endcase
        end

        // Ordinary always permits explicit behavioral initialization of mem.
        // Each clock edge produces exactly one response slot.
        always @(posedge clk) begin
            read_q <= 'x;
            if ($isunknown(en)) begin
                $fatal(1, "[FTL_RAM_SP_UNKNOWN_CONTROL] en is unknown");
            end
            if (en === 1'b1) begin
                if ($isunknown(we) || $isunknown(addr)) begin
                    $fatal(1, "[FTL_RAM_SP_UNKNOWN_CONTROL] Active we or addr is unknown");
                end
                if ({1'b0, addr} >= (ADDR_WIDTH + 1)'(DEPTH)) begin
                    $fatal(1, "[FTL_RAM_SP_INVALID_ADDR] Active address is out of range");
                end else if (|we) begin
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
        initial begin : reject_configuration
            check_parameters();
        end

        assign rdata = 'x;
    end
endmodule
