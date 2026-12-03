// Native severity/exit-status experiment. Modes are selected by a plusarg so a
// single compilation can exercise clean, error, fatal and error+fatal behavior.
module ftl_severity_probe;
    int mode;

    initial begin : run_probe
        if (!$value$plusargs("MODE=%d", mode)) mode = 0;
        #1ns;
        case (mode)
            0: begin
            end
            1: $error("[FTL_SEVERITY_ERROR] one");
            2: $fatal(1, "[FTL_SEVERITY_FATAL]");
            3: begin
                $error("[FTL_SEVERITY_ERROR] before fatal");
                $fatal(1, "[FTL_SEVERITY_FATAL] after error");
            end
            4: begin
                $error("[FTL_SEVERITY_ERROR] one");
                $error("[FTL_SEVERITY_ERROR] two");
            end
            default: begin
            end
        endcase
        $display("FTL_SEVERITY_AFTER");
        #10ns;
        $display("FTL_TEST_COMPLETE severity");
        $finish;
    end
endmodule
