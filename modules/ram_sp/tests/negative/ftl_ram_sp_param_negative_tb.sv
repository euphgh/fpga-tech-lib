// Parameter and initialization diagnostics; one selected case per process.

module ftl_ram_sp_param_negative_tb #(
    parameter int unsigned TEST_CASE = 0
);
    // verilog_format: off  // Keep time declarations on separate lines.
    timeunit 1ns;
    timeprecision 1ps;
    // verilog_format: on

    localparam int unsigned DATA_WIDTH = (TEST_CASE == 1) ? 0 : ((TEST_CASE == 17) ? 4609 :
        ((TEST_CASE == 18) ? 4096 : 8));
    localparam int unsigned DEPTH = (TEST_CASE == 2) ? 0 : ((TEST_CASE == 15) ? 1 :
        ((TEST_CASE == 18) ? 65536 : ((TEST_CASE == 19) ? 2097152 : 2)));
    localparam int unsigned WRITE_GRANULARITY =
        (TEST_CASE == 3) ? 3 : ((TEST_CASE == 4) ? 0 : ((TEST_CASE == 16) ? 4 : DATA_WIDTH));
    localparam int unsigned READ_LATENCY = (TEST_CASE == 5) ? 3 : 1;
    localparam ftl_mem_pkg::mem_init_mode_e INIT_MODE =
        (TEST_CASE == 6 || ((TEST_CASE >= 9 && TEST_CASE <= 14) || TEST_CASE == 20)) ?
            ftl_mem_pkg::INIT_FILE :
        ((TEST_CASE == 8) ? ftl_mem_pkg::mem_init_mode_e'(99) : ftl_mem_pkg::INIT_NONE);
    localparam string INIT_FILE =
        (TEST_CASE == 7 || ((TEST_CASE >= 9 && TEST_CASE <= 14) || TEST_CASE == 20)) ?
            "negative.hex" : "";
    localparam ftl_mem_pkg::mem_resource_e RESOURCE =
        (TEST_CASE == 0) ? ftl_mem_pkg::mem_resource_e'(99) : ftl_mem_pkg::MEM_AUTO;

    ftl_ram_sp #(
        .DATA_WIDTH(DATA_WIDTH),
        .DEPTH(DEPTH),
        .WRITE_GRANULARITY(WRITE_GRANULARITY),
        .READ_LATENCY(READ_LATENCY),
        .INIT_MODE(INIT_MODE),
        .INIT_FILE(INIT_FILE),
        .RESOURCE(RESOURCE)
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
        $fatal(1, "FTL_TEST_UNEXPECTED_SUCCESS");
    end
endmodule
