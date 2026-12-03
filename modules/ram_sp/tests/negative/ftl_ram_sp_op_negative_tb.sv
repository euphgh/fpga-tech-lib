// Illegal active address or unknown control; independent terminating cases.

`include "ftl_test.svh"

module ftl_ram_sp_op_negative_tb #(
    parameter int unsigned TEST_CASE = 0
);
    // verilog_format: off  // Keep time declarations on separate lines.
    timeunit 1ns;
    timeprecision 1ps;
    // verilog_format: on

    logic clk = 0;
    logic en = 0;
    logic we = 0;
    logic [1:0] addr = '0;

    ftl_ram_sp #(
        .DATA_WIDTH(8),
        .DEPTH(3),
        .WRITE_GRANULARITY(8),
        .READ_LATENCY(1),
        .INIT_MODE(ftl_mem_pkg::INIT_NONE),
        .INIT_FILE(""),
        .RESOURCE(ftl_mem_pkg::MEM_AUTO)
    ) u_dut (
        .clk(clk),
        .en(en),
        .we(we),
        .addr(addr),
        .wdata(8'h00),
        .rdata()
    );

    always #5ns clk = ~clk;

    initial begin
        @(negedge clk);
        en = 1;
        case (TEST_CASE)
            0: begin
                addr = 2'b11;
            end
            1: begin
                en = 1'bx;
            end
            2: begin
                we = 1'bx;
            end
            3: begin
                addr = 2'bxx;
            end
            default: begin
                $fatal(1, "Unknown test case");
            end
        endcase
        $display("FTL_TEST_TRIGGER");
        @(posedge clk);
        #1ns;
        `FTL_TEST_ASSERT_TRUE(1'b0, "FTL_TEST_UNEXPECTED_SUCCESS")
    end
endmodule
