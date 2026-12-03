#!/usr/bin/env bash
# Module-owned case inventory. Source from simulation/synthesis runners.
# Full numeric geometry keeps simulation and synthesis configurations identical.
# name backend width depth lane latency resource init
ram_sp_normal_cases=(
    'baseline both 32 32 32 1 0 0'
    'min_depth generic 8 1 8 1 0 0'
    'non_power_of_two both 32 17 32 1 0 0'
    'byte_write both 32 16 8 1 0 0'
    'latency_2 both 64 17 8 2 0 0'
    'init_zero both 16 5 16 2 0 1'
    'init_file generic 8 8 8 1 0 2'
    'block_word xilinx 32 1024 32 1 1 0'
    'block_byte xilinx 32 1024 8 1 1 0'
    'block_latency2 xilinx 64 1024 8 2 1 0'
    'distributed_word xilinx 32 32 32 1 2 0'
    'distributed_latency2 xilinx 32 32 32 2 2 0'
    'block_zero xilinx 32 1024 32 2 1 1'
    'distributed_byte xilinx 32 32 8 2 2 0'
    'block_nine xilinx 36 1024 9 2 1 0'
)

# name backend diagnostic synthesis-applicable width depth lane latency resource init has-file
# All parameter negatives expect simulation-startup rejection in the P2 mechanism.
ram_sp_param_cases=(
    'invalid_resource both FTL_RAM_SP_INVALID_RESOURCE no 8 2 8 1 99 0 0'
    'invalid_width both FTL_RAM_SP_INVALID_WIDTH|FTL_RAM_SP_INVALID_GRANULARITY no 0 2 0 1 0 0 0'
    'invalid_depth both FTL_RAM_SP_INVALID_DEPTH yes 8 0 8 1 0 0 0'
    'invalid_granularity both FTL_RAM_SP_INVALID_GRANULARITY no 8 2 3 1 0 0 0'
    'zero_granularity both FTL_RAM_SP_INVALID_GRANULARITY no 8 2 0 1 0 0 0'
    'invalid_latency both FTL_RAM_SP_INVALID_LATENCY no 8 2 8 3 0 0 0'
    'missing_init_name both FTL_RAM_SP_INVALID_INIT_FILE no 8 2 8 1 0 2 0'
    'unexpected_init_name both FTL_RAM_SP_INVALID_INIT_FILE no 8 2 8 1 0 0 1'
    'invalid_init_mode both FTL_RAM_SP_INVALID_INIT_MODE no 8 2 8 1 0 99 0'
    'init_missing generic FTL_RAM_SP_INIT_OPEN no 8 2 8 1 0 2 1'
    'init_short generic FTL_RAM_SP_INIT_COUNT no 8 2 8 1 0 2 1'
    'init_long generic FTL_RAM_SP_INIT_COUNT no 8 2 8 1 0 2 1'
    'init_digit generic FTL_RAM_SP_INIT_DIGIT no 8 2 8 1 0 2 1'
    'init_overflow generic FTL_RAM_SP_INIT_WIDTH no 8 2 8 1 0 2 1'
    'init_directive generic FTL_RAM_SP_INIT_DIGIT no 8 2 8 1 0 2 1'
    'unsupported_depth xilinx FTL_RAM_SP_XILINX_DEPTH yes 8 1 8 1 0 0 0'
    'unsupported_lane xilinx FTL_RAM_SP_XILINX_LANE yes 8 2 4 1 0 0 0'
    'unsupported_width xilinx FTL_RAM_SP_XILINX_SIZE no 4609 2 4609 1 0 0 0'
    'unsupported_size xilinx FTL_RAM_SP_XILINX_SIZE yes 4096 65536 4096 1 0 0 0'
    'unsupported_address_width xilinx FTL_RAM_SP_XILINX_SIZE no 8 2097152 8 1 0 0 0'
    'unsupported_init_file xilinx FTL_RAM_SP_XILINX_INIT_FILE yes 8 2 8 1 0 2 1'
)

# name diagnostic selector tool requirement
ram_sp_op_cases=(
    'invalid_address FTL_RAM_SP_INVALID_ADDR 0 any'
    'unknown_en FTL_RAM_SP_UNKNOWN_CONTROL 1 four_state'
    'unknown_we FTL_RAM_SP_UNKNOWN_CONTROL 2 four_state'
    'unknown_addr FTL_RAM_SP_UNKNOWN_CONTROL 3 four_state'
)

ram_sp_fixture() {
    case "$1" in
        init_file)
            for ((i=0; i<8; i++)); do printf '%02x\n' "$i"; done > init.hex
            ;;
        init_short) printf '00\n' > negative.hex ;;
        init_long) printf '00 01 02\n' > negative.hex ;;
        init_digit) printf '00 xx\n' > negative.hex ;;
        init_overflow) printf '00 100\n' > negative.hex ;;
        init_directive) printf '@0 00 01\n' > negative.hex ;;
    esac
}
