// Test-only, type-preserving checks using native severity tasks.
// Operands must be side-effect-free and intentionally sized/signed; failures print
// them again. No casts, timing controls or shared error-count state are introduced.
`ifndef FTL_TEST_SVH
`define FTL_TEST_SVH

`define FTL_TEST_EXPECT_TRUE(COND, MSG) \
    if ((COND) !== 1'b1) begin \
        $error("[FTL_TEST_EXPECT] %s at %s:%0d time=%0t", MSG, `__FILE__, `__LINE__, $time); \
    end

`define FTL_TEST_ASSERT_TRUE(COND, MSG) \
    if ((COND) !== 1'b1) begin \
        $fatal(1, "[FTL_TEST_ASSERT] %s at %s:%0d time=%0t", MSG, `__FILE__, `__LINE__, $time); \
    end

`define FTL_TEST_EXPECT_EQ(ACTUAL, EXPECTED, MSG) \
    if ($isunknown({ACTUAL, EXPECTED}) || (ACTUAL) != (EXPECTED)) begin \
        $error("[FTL_TEST_EXPECT] %s actual=%h expected=%h at %s:%0d time=%0t", \
               MSG, ACTUAL, EXPECTED, `__FILE__, `__LINE__, $time); \
    end

`define FTL_TEST_ASSERT_EQ(ACTUAL, EXPECTED, MSG) \
    if ($isunknown({ACTUAL, EXPECTED}) || (ACTUAL) != (EXPECTED)) begin \
        $fatal(1, "[FTL_TEST_ASSERT] %s actual=%h expected=%h at %s:%0d time=%0t", \
               MSG, ACTUAL, EXPECTED, `__FILE__, `__LINE__, $time); \
    end

`define FTL_TEST_EXPECT_EQ_4STATE(ACTUAL, EXPECTED, MSG) \
    if ((ACTUAL) !== (EXPECTED)) begin \
        $error("[FTL_TEST_EXPECT] %s actual=%h expected=%h at %s:%0d time=%0t", \
               MSG, ACTUAL, EXPECTED, `__FILE__, `__LINE__, $time); \
    end

`define FTL_TEST_ASSERT_EQ_4STATE(ACTUAL, EXPECTED, MSG) \
    if ((ACTUAL) !== (EXPECTED)) begin \
        $fatal(1, "[FTL_TEST_ASSERT] %s actual=%h expected=%h at %s:%0d time=%0t", \
               MSG, ACTUAL, EXPECTED, `__FILE__, `__LINE__, $time); \
    end

// End of stimulus, NOT a pass. The runner must check native severity and status.
`define FTL_TEST_COMPLETE(MSG) \
    $display("FTL_TEST_COMPLETE %s", MSG); \
    $finish;

`define FTL_TEST_WATCHDOG(NAME, DURATION) \
    initial begin : NAME \
        #(DURATION); \
        $fatal(1, "FTL_TEST_TIMEOUT"); \
    end
`endif
