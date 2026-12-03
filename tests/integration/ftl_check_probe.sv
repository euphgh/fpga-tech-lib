// Native language/severity experiment; intentionally failing cases are isolated.
module ftl_check_probe #(
    parameter int MODE  = 0,
    parameter bit LEGAL = 1
) (
    input  logic clk_in,
    output wire  observed
);
    // verilog_format: off  // Keep time declarations separate.
    timeunit 1ns;
    timeprecision 1ps;
    // verilog_format: on
    assign observed = clk_in;
    // synthesis translate_off
    initial begin
        #50ns;
        $display("FTL_TEST_COMPLETE static");
        $finish;
    end
    // synthesis translate_on
`ifdef FTL_PROBE_STATIC_ERROR
    if (!LEGAL) begin : gen_bad
        $error("[FTL_PROBE_STATIC] illegal configuration");
    end
`elsif FTL_PROBE_STATIC_FATAL
    if (!LEGAL) begin : gen_bad
        $fatal(1, "[FTL_PROBE_STATIC] illegal configuration");
    end
`elsif FTL_PROBE_STATIC_INITIAL
    if (!LEGAL) begin : gen_bad
        initial $fatal(1, "[FTL_PROBE_STATIC] illegal configuration");
    end
`else
    logic clk = 0;
    logic enabled = 0;
    logic condition_value = 0;
    logic settled;
    assign settled = condition_value;
    always #5ns clk = ~clk;
`ifdef FTL_PROBE_CONCURRENT
    check_property :
    assert property (@(posedge clk) disable iff (!enabled) condition_value === 1'b1)
    else $fatal(1, "[FTL_PROBE_CONCURRENT]");
`elsif FTL_PROBE_DEFERRED
    always_comb begin
        if (enabled) begin
            check_settled :
            assert final (settled === 1'b1)
            else $fatal(1, "[FTL_PROBE_DEFERRED]");
        end
    end
`elsif FTL_PROBE_CLOCKED
    always @(posedge clk) begin
        if (enabled === 1'b1 && condition_value !== 1'b1) begin
            $fatal(1, "[FTL_PROBE_CLOCKED]");
        end
    end
`endif
    initial begin
        #1ns;
        case (MODE)
            1: $error("[FTL_PROBE_ERROR] one");
            2: begin
                $error("[FTL_PROBE_ERROR] one");
                $error("[FTL_PROBE_ERROR] two");
                $error("[FTL_PROBE_ERROR] three");
            end
            3: $fatal(1, "[FTL_PROBE_FATAL]");
            4: assert (1'b0)
 else $error("[FTL_PROBE_IMMEDIATE]");
            5: assert (1'bx)
 else $fatal(1, "[FTL_PROBE_UNKNOWN]");
            default: begin
            end
        endcase
        $display("FTL_PROBE_AFTER_SEVERITY");
        // Disabled failing condition, then enabled success; settle through a continuous assign.
        #10ns;
        condition_value = 1;
        enabled = 1;
        #10ns;
        if (MODE == 6) condition_value = 0;
        if (MODE == 7) condition_value = 'x;
        if (MODE == 8) begin
            enabled = 0;
            condition_value = 0;
        end
        if (MODE == 9) begin
            enabled = 'x;
            condition_value = 0;
        end
        #10ns;
        $display("FTL_TEST_COMPLETE probe");
        $finish;
    end
`endif
endmodule
