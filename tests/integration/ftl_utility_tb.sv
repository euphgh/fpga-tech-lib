// Independent utility self-tests; each deliberate failure uses its own process.
`include "ftl_assert.svh"
`include "ftl_test.svh"
module ftl_utility_tb #(
    parameter bit LEGAL = 1
);
    // verilog_format: off  // Keep time declarations separate.
    timeunit 1ns;
    timeprecision 1ps;
    // verilog_format: on
    int mode;
    logic clk = 0;
    logic enabled = 0;
    logic condition_value = 0;
    logic disable_property = 1;
    logic request = 0;
    logic response = 0;
    logic [511:0] wide = '0;
    logic [127:0] medium_value = '0;
    logic [31:0] word_value = '0;
    logic bit_value = 0;
    // Four-state-only literals and checks are compiled only for four-state tools.
`ifndef FTL_TWO_STATE
    logic [3:0] four_state = 4'bxz01;
`endif
    always #5ns clk = ~clk;

    `FTL_PARAM_CHECK(gen_legal, LEGAL, "[FTL_UTILITY_STATIC]")
    `FTL_ASSERT(check_clocked, clk, !enabled, condition_value, "[FTL_UTILITY_ASSERT]")
    `FTL_ASSERT(check_property, clk, disable_property, request |=> response, "[FTL_UTILITY_SVA]")
    `FTL_TEST_WATCHDOG(watchdog, 100ns)

    initial begin
        if (!$value$plusargs("MODE=%d", mode)) mode = 0;
        #1ns;
        `FTL_TEST_ASSERT_EQ(bit_value, 1'b0, "1 bit")
        `FTL_TEST_ASSERT_EQ(word_value, 32'b0, "32 bit")
        `FTL_TEST_ASSERT_EQ(medium_value, 128'b0, "128 bit")
        `FTL_TEST_ASSERT_EQ(wide, 512'b0, "512 bit")
        `FTL_TEST_EXPECT_EQ(wide, 512'b0, "clean expectation")
        `FTL_TEST_EXPECT_TRUE(1'b1, "clean true")
        case (mode)
            1: begin
                `FTL_TEST_EXPECT_TRUE(1'b0, "one intentional error")
            end
            2: begin
                bit_value = 1;
                word_value[31] = 1;
                medium_value[127] = 1;
                wide[511] = 1;
                `FTL_TEST_EXPECT_EQ(bit_value, 1'b0, "1-bit mismatch")
                `FTL_TEST_EXPECT_EQ(word_value, 32'b0, "32-bit high mismatch")
                `FTL_TEST_EXPECT_EQ(medium_value, 128'b0, "128-bit high mismatch")
                `FTL_TEST_EXPECT_EQ(wide, 512'b0, "512-bit high mismatch")
            end
            3: begin
                `FTL_TEST_ASSERT_TRUE(1'b0, "fatal termination")
            end
`ifndef FTL_TWO_STATE
            4: begin
                `FTL_TEST_ASSERT_EQ_4STATE(four_state, 4'bxz01, "exact X/Z")
                `FTL_TEST_EXPECT_EQ_4STATE(four_state, 4'bxz01, "exact X/Z expect")
            end
            5: begin
                `FTL_TEST_EXPECT_EQ(four_state, 4'bxz01, "known equality rejects X/Z")
                `FTL_TEST_EXPECT_TRUE(1'bx, "true rejects X")
            end
`endif
            6: begin
                `FTL_ASSERT_PROC(check_proc, 1'b0, "[FTL_UTILITY_PROC]")
            end
`ifndef FTL_TWO_STATE
            7: begin
                `FTL_ASSERT_PROC(check_proc_x, 1'bx, "[FTL_UTILITY_PROC]")
            end
`endif
            8: begin
                wide[511] = 1;
                `FTL_TEST_ASSERT_EQ(wide, 512'b0, "512-bit fatal high mismatch")
            end
`ifndef FTL_TWO_STATE
            9: begin
                `FTL_TEST_ASSERT_EQ_4STATE(four_state, 4'bzx01, "X/Z mismatch")
            end
            10: begin
                `FTL_TEST_EXPECT_EQ_4STATE(four_state, 4'bzx01, "X/Z expect mismatch")
            end
`endif
            15: #200ns;
            default: begin
            end
        endcase
        $display("FTL_UTILITY_AFTER_CHECKS");
        // A failed condition is ignored while disabled. Drive away from the clock edge.
        #10ns;
        condition_value = 1;
        enabled = 1;
        disable_property = 0;
        request = 1;
        #10ns;
        request  = 0;
        response = 1;
        if (mode == 11) condition_value = 0;
`ifndef FTL_TWO_STATE
        if (mode == 12) condition_value = 'x;
        if (mode == 13) begin
            enabled = 'x;
            condition_value = 0;
        end
`endif
        if (mode == 14) response = 0;
        if (mode == 16) begin
            disable_property = 1;
            response = 0;
        end
        #10ns;
        `FTL_ASSERT_PROC(check_proc_clean, 1'b1, "[FTL_UTILITY_PROC]")
        `FTL_TEST_COMPLETE("utility")
    end
endmodule
