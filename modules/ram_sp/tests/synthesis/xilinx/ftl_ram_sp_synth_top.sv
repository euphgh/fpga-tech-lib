// Observable out-of-context RAM harness; no added state or datapath logic.
// All DUT inputs/outputs remain top ports, with clock and I/O delay constraints.

module ftl_ram_sp_synth_top #(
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
    ftl_ram_sp #(
        .DATA_WIDTH(DATA_WIDTH),
        .DEPTH(DEPTH),
        .WRITE_GRANULARITY(WRITE_GRANULARITY),
        .READ_LATENCY(READ_LATENCY),
        .INIT_MODE(INIT_MODE),
        .INIT_FILE(INIT_FILE),
        .RESOURCE(RESOURCE)
    ) u_dut (
        .clk(clk),
        .en(en),
        .we(we),
        .addr(addr),
        .wdata(wdata),
        .rdata(rdata)
    );
endmodule
