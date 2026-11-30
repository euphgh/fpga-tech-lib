// Four-state tests for Generic response slots and partially unwritten words.

module ftl_ram_sp_xprop_tb #(
    parameter int unsigned READ_LATENCY = 1
);
    // verilog_format: off  // Keep time declarations on separate lines.
    timeunit 1ns;
    timeprecision 1ps;
    // verilog_format: on

    logic clk = 0;
    logic en = 0;
    logic [1:0] we = '0;
    logic addr = 0;
    logic [15:0] wdata = '0;
    logic [15:0] rdata;
    logic [15:0] previous = 'x;

    ftl_ram_sp #(
        .DATA_WIDTH(16),
        .DEPTH(2),
        .WRITE_GRANULARITY(8),
        .READ_LATENCY(READ_LATENCY),
        .INIT_MODE(ftl_mem_pkg::INIT_NONE),
        .INIT_FILE(""),
        .RESOURCE(ftl_mem_pkg::MEM_AUTO)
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
        input logic enable,
        input logic [1:0] mask,
        input logic address,
        input logic [15:0] data,
        input logic [15:0] expected
    );
    // verilog_format: on
        logic [15:0] observed_expected;

        @(negedge clk);
        en = enable;
        we = mask;
        addr = address;
        wdata = data;
        @(posedge clk);
        #1ns;
        observed_expected = (READ_LATENCY == 1) ? expected : previous;
        if (rdata !== observed_expected) begin
            $fatal(1, "X response mismatch: expected %h, got %h", observed_expected, rdata);
        end
        previous = expected;
    endtask

    initial begin : run_test
        #1ns;
        if (rdata !== 16'hxxxx) begin
            $fatal(1, "Startup response is not all X");
        end

        step(0, 'x, 'x, 'x, 'x);
        step(1, 2'b00, 0, 'x, 'x);
        step(1, 2'b01, 0, 16'hxxa5, 'x);
        step(1, 2'b00, 0, 'x, 16'hxxa5);
        step(1, 2'b10, 0, 16'h5axx, 'x);
        step(1, 2'b00, 0, 'x, 16'h5aa5);
        step(0, 'x, 'x, 'x, 'x);
        step(1, 2'b11, 1, 16'h1234, 'x);
        step(1, 2'b00, 1, 'x, 16'h1234);
        step(1, 2'b11, 1, 16'h5678, 'x);
        step(1, 2'b00, 1, 'x, 16'h5678);
        step(0, '0, 0, '0, 'x);
        step(0, '0, 0, '0, 'x);

        $display("FTL_TEST_PASS xprop");
        $finish;
    end
endmodule
