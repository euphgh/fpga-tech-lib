#!/usr/bin/env bash
# Execute module-owned cases with independent build directories.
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
source "$root/modules/$module/tests/cases.sh"

prepare_tools() {
    if [[ "$backend" == xilinx ]]; then
        source "$root/scripts/xilinx_env.sh"
    fi
    command -v bender >/dev/null
    command -v timeout >/dev/null
    if [[ "$sim" == xsim ]]; then
        for tool in xvlog xelab xsim; do
            [[ -x "$XILINX_VIVADO/bin/$tool" ]] || {
                echo "INFRA_ERROR: missing $XILINX_VIVADO/bin/$tool" >&2
                exit 2
            }
        done
    else
        command -v "$sim" >/dev/null
    fi
}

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
            printf '%s\n' "$XILINX_VIVADO" > vivado.root
            if [[ "$sim" == xsim ]]; then
                printf '%s\n' "$XILINX_VIVADO/bin/"{vivado,xvlog,xelab,xsim} > simulator.paths
            fi
        fi

        ram_sp_fixture "$name"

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
            cmd=("$XILINX_VIVADO/bin/xvlog" --sv --prj sources.prj)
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
            elaborate=("$XILINX_VIVADO/bin/xelab" "work.$top" --timescale 1ns/1ps "${args[@]}" -s sim_snapshot)
            printf '%q ' "${elaborate[@]}" > elaborate.command
            if ! "${elaborate[@]}" > elaborate.log 2>&1; then
                echo "FAIL: elaboration ($name); see $work/elaborate.log" >&2
                exit 1
            fi
            executable=("$XILINX_VIVADO/bin/xsim" sim_snapshot -R)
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
executed=0

selected_case() {
    [[ "$selected" == all || "$selected" == "$1" ]]
}

skip_case() {
    local name=$1 status=$2 reason=$3
    matched=1
    printf '%s: %s (%s)\n' "$status" "$name" "$reason"
    if [[ "$selected" != all ]]; then
        # An explicitly requested case that never ran is not a successful test.
        exit 2
    fi
}

dispatch() {
    matched=1
    if (( executed == 0 )); then
        prepare_tools
    fi
    run_case "$@"
    executed=$((executed + 1))
}

case "$kind" in
    normal)
        for row in "${ram_sp_normal_cases[@]}"; do
            read -r name scope width depth lane latency resource init <<< "$row"
            selected_case "$name" || continue
            if [[ "$scope" != both && "$scope" != "$backend" ]]; then
                reason="case belongs to $scope backend"
                case "$name" in
                    min_depth) reason="XPM requires depth >= 2" ;;
                    init_file) reason="portable Xilinx file ingestion is unqualified" ;;
                esac
                skip_case "$name" UNSUPPORTED "$reason"
                continue
            fi
            dispatch "$name" ftl_ram_sp_tb ftl_test_ram_sp pass \
                "DATA_WIDTH=$width" "DEPTH=$depth" "WRITE_GRANULARITY=$lane" \
                "READ_LATENCY=$latency" "RESOURCE_KIND=$resource" "INIT_KIND=$init"
        done
        ;;
    xprop)
        if [[ "$sim/$backend" != vcs/generic ]]; then
            echo "NOT_APPLICABLE: X diagnostics require Generic four-state VCS" >&2
            exit 2
        fi
        for latency in 1 2; do
            name="latency_$latency"
            selected_case "$name" || continue
            dispatch "$name" ftl_ram_sp_xprop_tb ftl_test_ram_sp_xprop pass \
                "READ_LATENCY=$latency"
        done
        ;;
    negative)
        for row in "${ram_sp_param_cases[@]}"; do
            read -r name scope diagnostic synth width depth lane latency resource init file <<< "$row"
            selected_case "$name" || continue
            if [[ "$scope" != both && "$scope" != "$backend" ]]; then
                if [[ "$selected" != all ]]; then
                    skip_case "$name" NOT_APPLICABLE "case belongs to $scope backend"
                fi
                continue
            fi
            dispatch "$name" ftl_ram_sp_param_negative_tb ftl_test_ram_sp_param_negative \
                "$diagnostic" "DATA_WIDTH=$width" "DEPTH=$depth" "WRITE_GRANULARITY=$lane" \
                "READ_LATENCY=$latency" "RESOURCE_KIND=$resource" "INIT_KIND=$init" \
                "HAS_INIT_FILE=$file"
        done
        for row in "${ram_sp_op_cases[@]}"; do
            read -r name diagnostic selector requirement <<< "$row"
            selected_case "$name" || continue
            if [[ "$requirement" == four_state && "$sim" == verilator ]]; then
                skip_case "$name" NOT_APPLICABLE "requires four-state simulation"
                continue
            fi
            dispatch "$name" ftl_ram_sp_op_negative_tb ftl_test_ram_sp_op_negative \
                "$diagnostic" "TEST_CASE=$selector"
        done
        ;;
    *) echo "Unknown test category: $kind" >&2; exit 2 ;;
esac

if (( matched == 0 || executed == 0 )); then
    echo "No tests executed for selection: $selected" >&2
    exit 2
fi
printf 'Executed %d case(s) successfully\n' "$executed"
