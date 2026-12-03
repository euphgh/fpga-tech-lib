// CHECK macros are mandatory; ASSERT macros may be disabled.
// Conditions/messages and diagnostic IDs belong to callers.
// Static checks remain active in synthesis. Runtime checks add no hardware.
`ifndef FTL_ASSERT_SVH
`define FTL_ASSERT_SVH

// Static parameter/configuration rejection. Never disabled by
// FTL_ASSERTION_DISABLE: illegal configurations must fail in every flow.
`define FTL_PARAM_CHECK(NAME, COND, ERR_MSG) \
    if ((COND) !== 1'b1) begin : NAME \
        initial $fatal(1, "%s", ERR_MSG); \
    end

// Required procedural legality check, including initialization file validation.
// Never disabled by FTL_ASSERTION_DISABLE. The caller owns synthesis exclusion
// when used in simulation-only code. Use FTL_PARAM_CHECK for static parameters.
`define FTL_PROC_CHECK(NAME, COND, ERR_MSG) \
    begin : NAME \
        if ((COND) !== 1'b1) begin \
            $fatal(1, "%s", ERR_MSG); \
        end \
    end

// FTL_ASSERTION_DISABLE is a compile-time switch for tools or builds that
// cannot accept the assertion syntax. It disables ASSERT macros only;
// CHECK macros remain active.
`ifdef FTL_ASSERTION_DISABLE
`define FTL_ASSERT(NAME, CLK, DISABLE, PROP, ERR_MSG) \
    /* assertions disabled by FTL_ASSERTION_DISABLE */
`define FTL_ASSERT_PROC(NAME, COND, ERR_MSG) \
    /* assertions disabled by FTL_ASSERTION_DISABLE */
`define FTL_ASSERT_COMB(NAME, COND, ERR_MSG) \
    /* assertions disabled by FTL_ASSERTION_DISABLE */
`else

// Concurrent SVA property. DISABLE must be exactly 1 to abort the attempt;
// DISABLE 0/X/Z does not disable it. Use !ENABLE for enable-style checks.
// Qualified for simple properties; this is not a claim of full SVA portability.
`define FTL_ASSERT(NAME, CLK, DISABLE, PROP, ERR_MSG) \
    /* synthesis translate_off */ \
    NAME: assert property (@(posedge CLK) disable iff (DISABLE) (PROP)) \
        else $fatal(1, "%s", ERR_MSG); \
    /* synthesis translate_on */

// Use inside an existing process; the caller owns synthesis translate_off regions.
// Do not use this runtime helper to replace static or initialization legality checks.
`define FTL_ASSERT_PROC(NAME, COND, ERR_MSG) \
    `FTL_PROC_CHECK(NAME, COND, ERR_MSG)

// Settled combinational check. The caller must include the settling guard in COND
// (for example, "sel !== 1'b1 || out === expected"). Immediate assertions are used
// because XSim 2024.2 does not support assert final or assert #0; the assertion
// runs whenever the always_comb block is evaluated.
`define FTL_ASSERT_COMB(NAME, COND, ERR_MSG) \
    /* synthesis translate_off */ \
    always_comb begin : NAME \
        assert (COND) else $fatal(1, "%s", ERR_MSG); \
    end \
    /* synthesis translate_on */
`endif
`endif
