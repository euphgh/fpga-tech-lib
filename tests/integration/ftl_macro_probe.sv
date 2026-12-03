// Qualification probe for the common design-check macros.
// Static rejection, concurrent/clocked checks, settled combinational checks,
// procedural checks and caller-owned synthesis exclusion are exercised separately.
`include "ftl_assert.svh"

module ftl_macro_probe #(
    parameter bit LEGAL = 1,
    parameter bit ENABLE = 1,
    parameter bit SVA_BAD = 0,
    parameter bit PROC_BAD = 0,
    parameter bit COMB_BAD = 0
) (
    input  logic clk,
    input  logic sel,
    input  logic a,
    output logic observed,
    output logic out
);
    logic enabled;
    logic sva_condition;

    assign enabled = ENABLE;
    assign sva_condition = (SVA_BAD) ? 1'b0 : 1'b1;
    assign observed = clk;
    assign out = (COMB_BAD) ? ~a : ((sel === 1'b1) ? a : ~a);

    `FTL_PARAM_CHECK(check_static, LEGAL, "[FTL_MACRO_STATIC]")
    `FTL_ASSERT(check_sva, clk, !enabled, sva_condition, "[FTL_MACRO_SVA]")
    `FTL_ASSERT_COMB(check_comb, sel !== 1'b1 || out === a, "[FTL_MACRO_COMB]")

    // Caller-owned exclusion for simulation-only procedural checks.
    // synthesis translate_off
    initial begin : run_probe
        if (PROC_BAD) begin
            #1ns;
            `FTL_ASSERT_PROC(check_proc, 1'b0, "[FTL_MACRO_PROC]")
        end
        #20ns;
        $display("FTL_TEST_COMPLETE macro");
        $finish;
    end
    // synthesis translate_on
endmodule
