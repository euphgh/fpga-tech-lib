#!/usr/bin/env bash
# Verify FTL's native-severity policy: $error is non-terminating, $fatal
# terminates, and any error/fatal makes the FTL result non-success even when
# the simulator process itself exits 0.
set -euo pipefail
ulimit -c 0

main() {
    root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)
    source "$root/scripts/sim_result.sh"
    sim=${1:?simulator}
    case "$sim" in
        vcs|verilator|xsim) ;;
        *) echo "Unsupported simulator: $sim" >&2; exit 2 ;;
    esac
    if [[ "$sim" == xsim ]]; then
        source "$root/scripts/xilinx_env.sh"
    else
        command -v "$sim" >/dev/null || { echo "INFRA_ERROR: $sim not found" >&2; exit 2; }
    fi
    command -v bender >/dev/null || { echo "INFRA_ERROR: bender not found" >&2; exit 2; }
    work="$root/build/p4/severity/$sim"
    mkdir -p "$work"
    rm -rf "$work"/mode-*.log "$work"/results.txt "$work"/obj_dir "$work"/simv "$work"/xsim.dir
    printf 'NOT_RUN severity\n' > "$work/results.txt"
    cd "$root"
    bender script flist-plus -t ftl_severity_probe > "$work/sources.f"
    bender --version > "$work/bender.version"
    cd "$work"
    if [[ "$sim" == xsim ]]; then
        includes=()
        : > sources.prj
        while IFS= read -r line; do
            case "$line" in
                +incdir+*) includes+=(-i "${line#+incdir+}") ;;
                +define+*) includes+=(-d "${line#+define+}") ;;
                "") ;;
                *) printf 'sv work "%s"\n' "$line" >> sources.prj ;;
            esac
        done < sources.f
        xvlog --sv --prj sources.prj "${includes[@]}" > compile.log 2>&1
        xelab work.ftl_severity_probe -s severity > elaborate.log 2>&1
    elif [[ "$sim" == vcs ]]; then
        vcs -full64 -sverilog -timescale=1ns/1ps -assert svaext -f sources.f \
            -top ftl_severity_probe -o simv > compile.log 2>&1
    else
        verilator --binary --timing --assert --timescale 1ns/1ps -f sources.f \
            --top-module ftl_severity_probe --Mdir obj_dir -o simv > compile.log 2>&1
    fi

    check() {
        local mode=$1 expected_normal=$2 expected_fatal=$3
        local raw=0 normal=0 fatal=0 log="mode-$mode.log"
        case "$sim" in
            vcs) timeout 30s ./simv "+MODE=$mode" > "$log" 2>&1 || raw=$? ;;
            verilator) timeout 30s ./obj_dir/simv +verilator+error+limit+100 \
                "+MODE=$mode" > "$log" 2>&1 || raw=$? ;;
            xsim) timeout 30s xsim severity -R --testplusarg "MODE=$mode" \
                > "$log" 2>&1 || raw=$? ;;
        esac
        ftl_sim_normal "$sim" "$log" "$raw" || normal=$?
        ftl_sim_fatal "$sim" "$log" "$raw" FTL_SEVERITY_FATAL || fatal=$?
        local errors fatals
        errors=$(ftl_native_errors "$log")
        fatals=$(ftl_native_fatals "$log")
        printf 'sim=%-9s mode=%s raw_rc=%s normal_rc=%s fatal_rc=%s errors=%s fatals=%s\n' \
            "$sim" "$mode" "$raw" "$normal" "$fatal" "$errors" "$fatals" |
            tee -a results.txt
        if [[ "$normal" != "$expected_normal" || "$fatal" != "$expected_fatal" ]]; then
            echo "FAIL severity mode=$mode expected normal=$expected_normal fatal=$expected_fatal" |
                tee -a results.txt
            return 1
        fi
    }

    check 0 0 1
    check 1 1 1
    check 2 1 0
    check 3 1 1
    check 4 1 1
    echo "PASS severity flow $sim" | tee -a results.txt
}
main "$@"
