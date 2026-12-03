// Shared contract-driven normal tests for single-port RAM.
// Static DUT geometry and initialization are configurable at elaboration.
`include "ftl_test.svh"

module ftl_ram_sp_tb #(
    parameter int unsigned DATA_WIDTH = 32,
    parameter int unsigned DEPTH = 32,
    parameter int unsigned WRITE_GRANULARITY = DATA_WIDTH,
    parameter int unsigned READ_LATENCY = 1,
    parameter int unsigned INIT_KIND = 0,
    parameter int unsigned RESOURCE_KIND = 0
);
    // verilog_format: off  // Keep time declarations on separate lines.
    timeunit 1ns;
    timeprecision 1ps;
    // verilog_format: on

    localparam int unsigned ADDR_WIDTH = (DEPTH > 1) ? $clog2(DEPTH) : 1;
    localparam int unsigned WE_WIDTH = DATA_WIDTH / WRITE_GRANULARITY;
    localparam ftl_mem_pkg::mem_init_mode_e INIT_MODE = ftl_mem_pkg::mem_init_mode_e'(INIT_KIND);
    localparam string INIT_FILE = (INIT_KIND == 2) ? "init.hex" : "";

    logic clk = 0;
    logic en = 0;
    logic [WE_WIDTH-1:0] we = '0;
    logic [ADDR_WIDTH-1:0] addr = '0;
    logic [DATA_WIDTH-1:0] wdata = '0;
    logic [DATA_WIDTH-1:0] rdata;

    logic [DATA_WIDTH-1:0] model[0:DEPTH-1];
    bit known[0:DEPTH-1];
    logic [DATA_WIDTH-1:0] expected_q;
    bit valid_q = 0;
    int unsigned checks = 0;

    ftl_ram_sp #(
        .DATA_WIDTH(DATA_WIDTH),
        .DEPTH(DEPTH),
        .WRITE_GRANULARITY(WRITE_GRANULARITY),
        .READ_LATENCY(READ_LATENCY),
        .INIT_MODE(INIT_MODE),
        .INIT_FILE(INIT_FILE),
        .RESOURCE(ftl_mem_pkg::mem_resource_e'(RESOURCE_KIND))
    ) u_dut (
        .clk(clk),
        .en(en),
        .we(we),
        .addr(addr),
        .wdata(wdata),
        .rdata(rdata)
    );

    always #5ns clk = ~clk;

    // verilog_format: off  // Keep one task formal argument per line.
    task automatic step(
        input bit enable,
        input logic [WE_WIDTH-1:0] mask,
        input logic [ADDR_WIDTH-1:0] address,
        input logic [DATA_WIDTH-1:0] data
    );
    // verilog_format: on
        bit valid_now;
        logic [DATA_WIDTH-1:0] expected_now;

        @(negedge clk);
        en = enable;
        we = mask;
        addr = address;
        wdata = data;

        valid_now = 0;
        expected_now = 'x;
        if (enable) begin
            if (mask == '0) begin
                `FTL_TEST_ASSERT_TRUE(known[address], "Normal test attempted an unwritten read")
                expected_now = model[address];
                valid_now = 1;
            end else begin
                for (int unsigned lane = 0; lane < WE_WIDTH; lane++) begin
                    if (mask[lane]) begin
                        model[address][lane*WRITE_GRANULARITY +: WRITE_GRANULARITY] =
                            data[lane*WRITE_GRANULARITY +: WRITE_GRANULARITY];
                    end
                end
                if (&mask) begin
                    known[address] = 1;
                end
            end
        end

        @(posedge clk);
        #1ns;
        if (READ_LATENCY == 1) begin
            if (valid_now) begin
                `FTL_TEST_ASSERT_EQ(rdata, expected_now, "Latency-1 mismatch")
                checks++;
            end
        end else begin
            if (valid_q) begin
                `FTL_TEST_ASSERT_EQ(rdata, expected_q, "Latency-2 mismatch")
                checks++;
            end
        end
        expected_q = expected_now;
        valid_q = valid_now;
    endtask

    initial begin : run_test
        for (int unsigned i = 0; i < DEPTH; i++) begin
            known[i] = (INIT_KIND != 0);
            model[i] = '0;
        end
        if (INIT_KIND == 2) begin
            // The runner creates deterministic file contents; the reference
            // computes the same address-based pattern independently.
            for (int unsigned i = 0; i < DEPTH; i++) begin
                model[i] = DATA_WIDTH'(i);
            end
        end
        if (INIT_KIND != 0) begin
            for (int unsigned i = 0; i < DEPTH; i++) begin
                step(1, '0, ADDR_WIDTH'(i), '0);
            end
        end

        // Initialize all words before ordinary reads, including INIT_NONE.
        for (int unsigned i = 0; i < DEPTH; i++) begin
            step(1, '1, ADDR_WIDTH'(i), ~DATA_WIDTH'(i));
        end
        for (int unsigned i = 0; i < DEPTH; i++) begin
            step(1, '0, ADDR_WIDTH'(i), '0);
        end

        // A pending read must survive a later write or idle.
        step(1, '0, '0, '0);
        step(1, '1, '0, '0);
        step(1, '0, '0, '0);
        step(0, '1, '0, '1);
        step(1, '0, '0, '0);

        // Exercise every independently enabled lane and preserve other bits.
        for (int unsigned lane = 0; lane < WE_WIDTH; lane++) begin
            step(1, WE_WIDTH'(1) << lane, ADDR_WIDTH'(DEPTH - 1), '1);
            step(1, '0, ADDR_WIDTH'(DEPTH - 1), '0);
        end

        // Alternate lane masks with opposite data to reveal disabled-lane corruption.
        if (WE_WIDTH > 1) begin
            step(1, '1, '0, '0);
            step(1, WE_WIDTH'('h55555555), '0, '1);
            step(1, '0, '0, '0);
            step(1, WE_WIDTH'('haaaaaaaa), '0, DATA_WIDTH'('h12345678));
            step(1, '0, '0, '0);
        end

        // Flush a possible final pending response.
        step(0, '0, '0, '0);
        `FTL_TEST_ASSERT_TRUE(checks != 0, "No valid read checks executed")
        $display("FTL_TEST_CHECKS normal checks=%0d", checks);
        `FTL_TEST_COMPLETE("normal")
    end

    `FTL_TEST_WATCHDOG(watchdog, 1ms)
endmodule
