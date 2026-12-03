#!/usr/bin/env bash
# Native records qualified with VCS W-2024.09-SP1, Verilator 5.054, XSim 2024.2.
# Functions return 0=accepted, 1=test failure, 2=infrastructure failure.
ftl_sim_infra() {
    local log=$1 rc=$2
    [[ "$rc" == 124 || "$rc" == 126 || "$rc" == 127 || "$rc" == 137 || "$rc" == 139 ]] ||
        grep -Eqi 'Segmentation fault|Bad system call|[Ll]icense.*(fail|unavailable)|^ERROR: \[(Common|XSIM)' "$log"
}

ftl_native_errors() {
    # Verilator emits a secondary $stop line after a fatal; count the primary severity only.
    grep -E '^Error:|^ERROR:|(^|[[:space:]])%Error:' "$1" |
        grep -v -E '^%Error:.*Verilog \$stop$' | wc -l | tr -d ' ' || true
}

ftl_native_fatals() {
    grep -cE '^Fatal:|(^|[[:space:]])%Fatal:' "$1" || true
}

ftl_diag_match() {
    # Accept one or more pipe-separated diagnostic IDs.
    local log=$1 expected=$2 id
    local IFS='|'
    for id in $expected; do
        grep -Fq "[$id]" "$log" && return 0
    done
    return 1
}

ftl_sim_finished() {
    case "$1" in
        vcs) grep -q '^\$finish called from file' "$2" ;;
        xsim) grep -q '^\$finish called at time' "$2" ;;
        verilator) grep -q 'Verilog \$finish' "$2" ;;
        *) return 1 ;;
    esac
}

ftl_sim_normal() {
    local sim=$1 log=$2 rc=$3 completion=${4:-FTL_TEST_COMPLETE}
    if ftl_sim_infra "$log" "$rc"; then return 2; fi
    [[ "$rc" == 0 && $(grep -c "^$completion " "$log") == 1 &&
       $(ftl_native_errors "$log") == 0 && $(ftl_native_fatals "$log") == 0 ]] &&
        ! grep -Eq 'failed at|FTL_TEST_TIMEOUT|FTL_TEST_UNEXPECTED_SUCCESS' "$log" &&
        ftl_sim_finished "$sim" "$log"
}

ftl_sim_fatal() {
    local sim=$1 log=$2 rc=$3 diagnostic=$4
    if ftl_sim_infra "$log" "$rc"; then return 2; fi
    [[ $(ftl_native_fatals "$log") == 1 && $(ftl_native_errors "$log") == 0 ]] || return 1
    ftl_diag_match "$log" "$diagnostic" || return 1
    ! grep -Eq 'FTL_TEST_COMPLETE|FTL_TEST_PASS|FTL_TEST_TIMEOUT|FTL_TEST_UNEXPECTED_SUCCESS' "$log" || return 1
    case "$sim" in
        vcs|xsim) [[ "$rc" == 0 || "$rc" == 1 ]] && ftl_sim_finished "$sim" "$log" ;;
        verilator) [[ "$rc" == 1 || "$rc" == 134 ]] && grep -q '^%Error:.*Verilog \$stop$' "$log" ;;
        *) return 1 ;;
    esac
}
