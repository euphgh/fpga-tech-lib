#!/usr/bin/env bash
# Run explicit ram_sp cases with independent build directories.
# Generic and Xilinx use the same contract-driven normal testbench.
set -euo pipefail
ulimit -c 0

root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
cd "$root"
module=${1:?module required}
backend=${2:?backend required}
sim=${3:?simulator required}
kind=${4:?test category required}
selected=${5:-all}

[[ "$module" == ram_sp ]] || { echo "Unsupported module: $module" >&2; exit 2; }
case "$backend/$sim" in
    generic/vcs|generic/verilator|xilinx/vcs|xilinx/xsim) ;;
    *) echo "Unsupported backend/simulator: $backend/$sim" >&2; exit 2 ;;
esac
xpm_sources=()
if [[ "$backend" == xilinx ]]; then
    source "$root/scripts/xilinx_env.sh"
fi
if [[ "$sim" == xsim ]]; then
    command -v xvlog >/dev/null
    command -v xelab >/dev/null
fi
command -v bender >/dev/null
command -v "$sim" >/dev/null
command -v timeout >/dev/null

run_case() {
    local name=$1 top=$2 target=$3 expected=$4
    shift 4
    local work="$root/build/test/$module/$backend/$sim/$kind/$name"
    local parameter
    local -a args=()
    local rc=0

    mkdir -p "$work"
    # Remove case-local stale evidence before generating a new run.
    rm -f -- "$work/compile.log" "$work/sim.log" "$work/result.txt" \
        "$work/init.hex" "$work/negative.hex" "$work/elaborate.log"
    bender script flist -t "ftl_$backend" -t "$target" > "$work/sources.f"

    (
        cd "$work"
        printf 'module=%s\nbackend=%s\nsim=%s\ncase=%s\nexpected=%s\n' \
            "$module" "$backend" "$sim" "$name" "$expected" > config.txt
        printf '%s\n' "$@" >> config.txt
        bender --version > bender.version
        if [[ "$sim" == verilator ]]; then
            verilator --version > simulator.version
        elif [[ "$sim" == xsim ]]; then
            "$XILINX_VIVADO/bin/vivado" -version > simulator.version
        else
            # VCS version output is also normally present in its compile log.
            if ! vcs -ID > simulator.version 2>&1; then
                echo "vcs -ID unavailable; inspect compile.log for tool version" >> simulator.version
            fi
        fi

        if [[ "$backend" == xilinx ]]; then
            printf '%s\n' "${xpm_sources[@]}" > vendor-sources.f
            sha256sum "${xpm_sources[@]}" > vendor-sources.sha256
        fi

        # Small deterministic fixtures; no separate parameter sweep tool.
        case "$name" in
            init_file)
                for ((i=0; i<8; i++)); do printf '%02x\n' "$i"; done > init.hex
                ;;
            init_short) printf '00\n' > negative.hex ;;
            init_long) printf '00 01 02\n' > negative.hex ;;
            init_digit) printf '00 xx\n' > negative.hex ;;
            init_overflow) printf '00 100\n' > negative.hex ;;
            init_directive) printf '@0 00 01\n' > negative.hex ;;
        esac

        for parameter in "$@"; do
            if [[ "$sim" == vcs ]]; then
                args+=("-pvalue+$top.$parameter")
            elif [[ "$sim" == xsim ]]; then
                args+=(--generic_top "$parameter")
            else
                args+=("-G$parameter")
            fi
        done

        if [[ "$sim" == vcs ]]; then
            cmd=(vcs -full64 -sverilog -timescale=1ns/1ps -f sources.f
                "${xpm_sources[@]}" -top "$top" "${args[@]}" -o simv)
        elif [[ "$sim" == xsim ]]; then
            # Bender remains the source-selection authority; convert its list to PRJ syntax.
            { for source in "${xpm_sources[@]}"; do printf 'sv work "%s"\n' "$source"; done
              while IFS= read -r source; do
                  [[ -z "$source" ]] || printf 'sv work "%s"\n' "$source"
              done < sources.f; } > sources.prj
            cmd=(xvlog --sv --prj sources.prj)
        else
            cmd=(verilator --binary --timing --assert --timescale 1ns/1ps
                --top-module "$top" -f sources.f "${args[@]}" --Mdir obj_dir -o simv)
        fi
        printf '%q ' "${cmd[@]}" > compile.command
        printf '\n' >> compile.command
        # A compile failure is never a successful simulation-negative test.
        if ! "${cmd[@]}" > compile.log 2>&1; then
            echo "FAIL: compile/elaboration ($name); see $work/compile.log" >&2
            exit 1
        fi

        if [[ "$sim" == xsim ]]; then
            elaborate=(xelab "work.$top" --timescale 1ns/1ps "${args[@]}" -s sim_snapshot)
            printf '%q ' "${elaborate[@]}" > elaborate.command
            if ! "${elaborate[@]}" > elaborate.log 2>&1; then
                echo "FAIL: elaboration ($name); see $work/elaborate.log" >&2
                exit 1
            fi
            executable=(xsim sim_snapshot -R)
        elif [[ "$sim" == vcs ]]; then
            executable=(./simv)
        else
            executable=(./obj_dir/simv)
        fi
        printf '%q ' timeout 60s "${executable[@]}" > sim.command
        printf '\n' >> sim.command
        timeout 60s "${executable[@]}" > sim.log 2>&1 || rc=$?
        if [[ "$expected" == pass ]]; then
            if (( rc != 0 )) || ! grep -q '^FTL_TEST_PASS ' sim.log ||
                grep -Eq '^Fatal:|^Error|^ERROR:|^%Error' sim.log; then
                echo "FAIL: simulation ($name); see $work/sim.log" >&2
                exit 1
            fi
        else
            # VCS W-2024.09-SP1 may return zero after $fatal; require its
            # fatal and finish records as well as the expected diagnostic.
            # Verilator may terminate a SystemVerilog fatal via SIGABRT.
            if [[ "$sim" == vcs ]] &&
                { [[ $(grep -c '^Fatal:' sim.log) != 1 ]] ||
                  ! grep -q '^\$finish called from file' sim.log; }; then
                echo "FAIL: missing or multiple VCS fatal records ($name)" >&2
                exit 1
            fi
            if [[ "$sim" == xsim ]] &&
                { [[ $(grep -c '^Fatal:' sim.log) != 1 ]] ||
                  ! grep -q '^\$finish called at time' sim.log; }; then
                echo "FAIL: missing or multiple XSim fatal records ($name)" >&2
                exit 1
            fi
            if [[ "$sim" == xsim && "$rc" != 0 && "$rc" != 1 ]] ||
                [[ "$sim" == vcs && "$rc" != 0 && "$rc" != 1 ]] ||
                [[ "$sim" == verilator && "$rc" != 1 && "$rc" != 134 ]] ||
                ! grep -Fq "[$expected]" sim.log ||
                grep -Eq 'FTL_TEST_UNEXPECTED_SUCCESS|FTL_TEST_TIMEOUT|FTL_TEST_PASS|^Error|^ERROR:|Segmentation fault|[Ll]icense.*(fail|unavailable)' sim.log; then
                echo "FAIL: expected $expected ($name); rc=$rc; see $work/sim.log" >&2
                exit 1
            fi
            if [[ "$target" == ftl_test_ram_sp_op_negative ]] &&
                ! grep -q '^FTL_TEST_TRIGGER' sim.log; then
                echo "FAIL: operation was not reached ($name)" >&2
                exit 1
            fi
        fi
        printf 'PASS %s rc=%s\n' "$name" "$rc" | tee result.txt
    )
}

matched=0
dispatch() {
    local name=$1
    if [[ "$selected" == all || "$selected" == "$name" ]]; then
        matched=1
        run_case "$@"
    fi
}

normal() {
    dispatch "$1" ftl_ram_sp_tb ftl_test_ram_sp pass "${@:2}"
}
xprop() {
    dispatch "$1" ftl_ram_sp_xprop_tb ftl_test_ram_sp_xprop pass "${@:2}"
}
param_negative() {
    dispatch "$1" ftl_ram_sp_param_negative_tb ftl_test_ram_sp_param_negative "$2" "TEST_CASE=$3"
}
op_negative() {
    dispatch "$1" ftl_ram_sp_op_negative_tb ftl_test_ram_sp_op_negative "$2" "TEST_CASE=$3"
}

case "$kind" in
    normal)
        normal baseline
        if [[ "$backend" == generic ]]; then
            normal min_depth DATA_WIDTH=8 DEPTH=1 WRITE_GRANULARITY=8
        elif [[ "$selected" == all || "$selected" == min_depth ]]; then
            matched=1
            echo "UNSUPPORTED: min_depth (XPM requires depth >= 2; see unsupported_depth negative)"
        fi
        normal non_power_of_two DEPTH=17
        normal byte_write DEPTH=16 WRITE_GRANULARITY=8
        normal latency_2 DATA_WIDTH=64 DEPTH=17 WRITE_GRANULARITY=8 READ_LATENCY=2
        normal init_zero DATA_WIDTH=16 DEPTH=5 INIT_KIND=1 READ_LATENCY=2
        if [[ "$backend" == generic ]]; then
            normal init_file DATA_WIDTH=8 DEPTH=8 INIT_KIND=2
        elif [[ "$selected" == all || "$selected" == init_file ]]; then
            matched=1
            echo "UNSUPPORTED: init_file (portable ingestion unqualified; see unsupported_init_file negative)"
        fi
        if [[ "$backend" == xilinx ]]; then
            normal block_word DEPTH=1024 RESOURCE_KIND=1
            normal block_byte DEPTH=1024 WRITE_GRANULARITY=8 RESOURCE_KIND=1
            normal block_latency2 DATA_WIDTH=64 DEPTH=1024 WRITE_GRANULARITY=8 READ_LATENCY=2 RESOURCE_KIND=1
            normal distributed_word RESOURCE_KIND=2
            normal distributed_latency2 READ_LATENCY=2 RESOURCE_KIND=2
            normal block_zero DEPTH=1024 INIT_KIND=1 READ_LATENCY=2 RESOURCE_KIND=1
            normal distributed_byte WRITE_GRANULARITY=8 READ_LATENCY=2 RESOURCE_KIND=2
            normal block_nine DATA_WIDTH=36 DEPTH=1024 WRITE_GRANULARITY=9 READ_LATENCY=2 RESOURCE_KIND=1
        fi
        ;;
    xprop)
        [[ "$sim" == vcs && "$backend" == generic ]] || { echo "X tests require Generic four-state VCS" >&2; exit 2; }
        xprop latency_1 READ_LATENCY=1
        xprop latency_2 READ_LATENCY=2
        ;;
    negative)
        param_negative invalid_resource FTL_RAM_SP_INVALID_RESOURCE 0
        param_negative invalid_width FTL_RAM_SP_INVALID_WIDTH 1
        param_negative invalid_depth FTL_RAM_SP_INVALID_DEPTH 2
        param_negative invalid_granularity FTL_RAM_SP_INVALID_GRANULARITY 3
        param_negative zero_granularity FTL_RAM_SP_INVALID_GRANULARITY 4
        param_negative invalid_latency FTL_RAM_SP_INVALID_LATENCY 5
        param_negative missing_init_name FTL_RAM_SP_INVALID_INIT_FILE 6
        param_negative unexpected_init_name FTL_RAM_SP_INVALID_INIT_FILE 7
        param_negative invalid_init_mode FTL_RAM_SP_INVALID_INIT_MODE 8
        if [[ "$backend" == generic ]]; then
            param_negative init_missing FTL_RAM_SP_INIT_OPEN 9
            param_negative init_short FTL_RAM_SP_INIT_COUNT 10
            param_negative init_long FTL_RAM_SP_INIT_COUNT 11
            param_negative init_digit FTL_RAM_SP_INIT_DIGIT 12
            param_negative init_overflow FTL_RAM_SP_INIT_WIDTH 13
            param_negative init_directive FTL_RAM_SP_INIT_DIGIT 14
        else
            param_negative unsupported_depth FTL_RAM_SP_XILINX_DEPTH 15
            param_negative unsupported_lane FTL_RAM_SP_XILINX_LANE 16
            param_negative unsupported_width FTL_RAM_SP_XILINX_SIZE 17
            param_negative unsupported_size FTL_RAM_SP_XILINX_SIZE 18
            param_negative unsupported_address_width FTL_RAM_SP_XILINX_SIZE 19
            param_negative unsupported_init_file FTL_RAM_SP_XILINX_INIT_FILE 20
        fi
        op_negative invalid_address FTL_RAM_SP_INVALID_ADDR 0
        if [[ "$sim" != verilator ]]; then
            op_negative unknown_en FTL_RAM_SP_UNKNOWN_CONTROL 1
            op_negative unknown_we FTL_RAM_SP_UNKNOWN_CONTROL 2
            op_negative unknown_addr FTL_RAM_SP_UNKNOWN_CONTROL 3
        elif [[ "$selected" == all ]]; then
            echo "NOT APPLICABLE: unknown_en, unknown_we, unknown_addr (two-state simulation)"
        fi
        ;;
    *) echo "Unknown test category: $kind" >&2; exit 2 ;;
esac

if (( matched == 0 )); then
    echo "Unknown or inapplicable case: $selected" >&2
    exit 2
fi
