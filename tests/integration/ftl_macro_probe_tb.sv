// Simulation wrapper for ftl_macro_probe; the probe keeps its synthesis top.
module ftl_macro_probe_tb #(
    parameter bit LEGAL = 1,
    parameter bit ENABLE = 1,
    parameter bit SVA_BAD = 0,
    parameter bit PROC_BAD = 0,
    parameter bit COMB_BAD = 0
);
    logic clk = 0;
    logic sel = 0;
    logic a = 0;
    logic observed;
    logic out;

    always #5ns clk = ~clk;

    ftl_macro_probe #(
        .LEGAL(LEGAL),
        .ENABLE(ENABLE),
        .SVA_BAD(SVA_BAD),
        .PROC_BAD(PROC_BAD),
        .COMB_BAD(COMB_BAD)
    ) u_probe (
        .clk(clk),
        .sel(sel),
        .a(a),
        .observed(observed),
        .out(out)
    );

    initial begin : drive
        #1ns;
        a   = 1;
        sel = 1;
        #40ns;
        $display("FTL_MACRO_TB_COMPLETE");
        $finish;
    end
endmodule
