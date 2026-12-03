// Direct parameter forwarding for isolated configuration rejection tests.
// Case definitions own invalid values and expected diagnostics.

`include "ftl_test.svh"

module ftl_ram_sp_param_negative_tb #(
    parameter int unsigned DATA_WIDTH = 8,
    parameter int unsigned DEPTH = 2,
    parameter int unsigned WRITE_GRANULARITY = DATA_WIDTH,
    parameter int unsigned READ_LATENCY = 1,
    parameter int unsigned INIT_KIND = 0,
    parameter int unsigned RESOURCE_KIND = 0,
    parameter bit HAS_INIT_FILE = 0
);
    // verilog_format: off  // Keep time declarations on separate lines.
    timeunit 1ns;
    timeprecision 1ps;
    // verilog_format: on

    // Numeric override avoids simulator-specific string argument quoting.
    localparam string INIT_FILE = HAS_INIT_FILE ? "negative.hex" : "";

    ftl_ram_sp #(
        .DATA_WIDTH(DATA_WIDTH),
        .DEPTH(DEPTH),
        .WRITE_GRANULARITY(WRITE_GRANULARITY),
        .READ_LATENCY(READ_LATENCY),
        .INIT_MODE(ftl_mem_pkg::mem_init_mode_e'(INIT_KIND)),
        .INIT_FILE(INIT_FILE),
        .RESOURCE(ftl_mem_pkg::mem_resource_e'(RESOURCE_KIND))
    ) u_dut (
        .clk(1'b0),
        .en(1'b0),
        .we('0),
        .addr('0),
        .wdata('0),
        .rdata()
    );

    initial begin
        #1ns;
        `FTL_TEST_ASSERT_TRUE(1'b0, "FTL_TEST_UNEXPECTED_SUCCESS")
    end
endmodule
