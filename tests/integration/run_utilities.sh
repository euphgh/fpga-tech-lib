#!/usr/bin/env bash
# A finite utility self-test, not a general test dispatcher.
set -euo pipefail
ulimit -c 0
main() {
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)
source "$root/scripts/sim_result.sh"
sim=${1:?simulator}
[[ "$sim" == vcs || "$sim" == verilator || "$sim" == xsim ]] || exit 2
work="$root/build/p3/utilities/$sim"
mkdir -p "$work"
rm -f "$work"/mode-*.log "$work/results.txt"
printf 'NOT_RUN utility\n' > "$work/results.txt"
command -v bender >/dev/null || { echo "INFRA_ERROR: bender not found" >&2; exit 2; }
if [[ "$sim" == xsim ]]; then
    source "$root/scripts/xilinx_env.sh"
else
    command -v "$sim" >/dev/null || { echo "INFRA_ERROR: $sim not found" >&2; exit 2; }
fi
cd "$root"
bender script flist-plus -t ftl_test_utilities > "$work/sources.f"
cd "$work"
bender --version > bender.version
if [[ "$sim" == vcs ]]; then
    vcs -ID > simulator.version 2>&1 || echo "vcs -ID unavailable" >> simulator.version
elif [[ "$sim" == verilator ]]; then
    verilator --version > simulator.version
else
    "$XILINX_VIVADO/bin/vivado" -version > simulator.version
    printf '%s\n' "$XILINX_VIVADO" > vivado.root
fi
if [[ "$sim" == vcs ]]; then
    cmd=(vcs -full64 -sverilog -timescale=1ns/1ps -assert svaext -f sources.f -top ftl_utility_tb -o simv)
elif [[ "$sim" == verilator ]]; then
    cmd=(verilator --binary --timing --assert --timescale 1ns/1ps -DFTL_TWO_STATE -f sources.f --top-module ftl_utility_tb --Mdir obj_dir -o simv)
else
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
    cmd=("$XILINX_VIVADO/bin/xvlog" --sv --prj sources.prj "${includes[@]}")
fi
printf '%q ' "${cmd[@]}" > compile.command
if ! "${cmd[@]}" > compile.log 2>&1; then
    if ftl_sim_infra compile.log 1; then
        echo "INFRA_ERROR compile utility" > results.txt
        exit 2
    fi
    echo "FAIL compile utility" > results.txt
    exit 1
fi
if [[ "$sim" == xsim ]]; then
    if ! "$XILINX_VIVADO/bin/xelab" work.ftl_utility_tb -s utility > elaborate.log 2>&1; then
        if ftl_sim_infra elaborate.log 1; then
            echo "INFRA_ERROR elaborate utility" > results.txt
            exit 2
        fi
        echo "FAIL elaborate utility" > results.txt
        exit 1
    fi
fi
: > results.txt
for mode in {0..16}; do
    if [[ "$sim" == verilator && " 4 5 7 9 10 12 13 " == *" $mode "* ]]; then
        echo "NOT_APPLICABLE mode=$mode four-state" | tee -a results.txt
        continue
    fi
    case "$sim" in
        vcs) cmd=(./simv "+MODE=$mode") ;;
        verilator) cmd=(./obj_dir/simv +verilator+error+limit+100 "+MODE=$mode") ;;
        xsim) cmd=("$XILINX_VIVADO/bin/xsim" utility -R --testplusarg "MODE=$mode") ;;
    esac
    printf '%q ' timeout 60s "${cmd[@]}" > "mode-$mode.command"
    rc=0
    timeout 60s "${cmd[@]}" > "mode-$mode.log" 2>&1 || rc=$?
    log="mode-$mode.log"
    ftl_sim_infra "$log" "$rc" && { echo "INFRA_ERROR mode=$mode"; exit 2; }
    case "$mode" in
        0|4|16) ftl_sim_normal "$sim" "$log" "$rc" ;;
        1|2|5|10)
            count=1
            [[ "$mode" != 2 ]] || count=4
            [[ "$mode" != 5 ]] || count=2
            [[ "$rc" == 0 && $(ftl_native_errors "$log") == "$count" &&
               $(ftl_native_fatals "$log") == 0 &&
               $(grep -c '\[FTL_TEST_EXPECT\]' "$log") == "$count" ]]
            grep -q '^FTL_UTILITY_AFTER_CHECKS' "$log"
            grep -q '^FTL_TEST_COMPLETE utility' "$log"
            ftl_sim_finished "$sim" "$log"
            # A completed test with native errors must NEVER pass ordinary classification.
            if ftl_sim_normal "$sim" "$log" "$rc"; then exit 1; fi
            ;;
        3|8|9) ftl_sim_fatal "$sim" "$log" "$rc" FTL_TEST_ASSERT
            ! grep -q '^FTL_UTILITY_AFTER_CHECKS' "$log" ;;
        6|7) ftl_sim_fatal "$sim" "$log" "$rc" FTL_UTILITY_PROC ;;
        11|12|13) ftl_sim_fatal "$sim" "$log" "$rc" FTL_UTILITY_ASSERT ;;
        14) ftl_sim_fatal "$sim" "$log" "$rc" FTL_UTILITY_SVA ;;
        15)
            [[ $(ftl_native_fatals "$log") == 1 && $(ftl_native_errors "$log") == 0 ]]
            grep -q FTL_TEST_TIMEOUT "$log"
            ! grep -q '^FTL_UTILITY_AFTER_CHECKS\|^FTL_TEST_COMPLETE' "$log"
            if ftl_sim_normal "$sim" "$log" "$rc"; then exit 1; fi
            ;;
    esac
    echo "PASS utility mode=$mode rc=$rc" | tee -a results.txt
done
}
main "$@"
