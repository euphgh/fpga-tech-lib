#!/usr/bin/env bash
# Explicit language probes, retaining raw tool results rather than declaring passes.
set -euo pipefail
ulimit -c 0
main() {
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)
source "$root/scripts/xilinx_env.sh"
sim=${1:?tool}
form=${2:?form}
value=${3:-0}
extra=${4:-default}
work="$root/build/p3/probes/$sim/$form/$value/$extra"
mkdir -p "$work"
cd "$work"
rm -f sim.log compile.log elaborate.log result.txt
source_file="$root/tests/integration/ftl_check_probe.sv"
param="MODE=$value"
define=()
if [[ "$form" != severity ]]; then
    define=("FTL_PROBE_${form^^}")
    [[ "$form" != static_* ]] || param="LEGAL=$value"
fi
rc=0
case "$sim" in
    slang)
        cmd=(slang --lint-only --top ftl_check_probe -G"$param" "$source_file")
        for d in "${define[@]}"; do cmd+=(-D"$d"); done
        ;;
    vcs)
        cmd=(vcs -full64 -sverilog -timescale=1ns/1ps -top ftl_check_probe "$source_file" "-pvalue+ftl_check_probe.$param" -o simv)
        for d in "${define[@]}"; do cmd+=("+define+$d"); done
        [[ "$form" != concurrent ]] || cmd+=(-assert svaext)
        ;;
    verilator)
        cmd=(verilator --binary --timing --assert -Wno-fatal --top-module ftl_check_probe "$source_file" "-G$param" --Mdir obj_dir -o simv)
        for d in "${define[@]}"; do cmd+=(-D"$d"); done
        ;;
    xsim)
        cmd=("$XILINX_VIVADO/bin/xvlog" --sv "$source_file")
        for d in "${define[@]}"; do cmd+=(-d "$d"); done
        ;;
    vivado)
        cat > probe.tcl <<TCL
create_project -in_memory -part xcku040-ffva1156-2-e
set_property verilog_define ${define[0]} [current_fileset]
read_verilog -sv $source_file
synth_design -top ftl_check_probe -mode out_of_context -generic $param
puts FTL_PROBE_SYNTH_COMPLETE
exit
TCL
        cmd=("$XILINX_VIVADO/bin/vivado" -mode batch -nojournal -source probe.tcl)
        ;;
    *) exit 2 ;;
esac
if [[ "$extra" == strict ]]; then
    filtered=()
    for arg in "${cmd[@]}"; do
        [[ "$arg" == -Wno-fatal || "$arg" == --lint-only ]] || filtered+=("$arg")
    done
    cmd=("${filtered[@]}")
fi
printf '%q ' "${cmd[@]}" > compile.command
"${cmd[@]}" > compile.log 2>&1 || rc=$?
printf 'compile_rc=%s\n' "$rc" > result.txt
(( rc == 0 )) || exit 0
[[ "$sim" != slang && "$sim" != vivado ]] || exit 0
if [[ "$sim" == xsim ]]; then
    cmd=("$XILINX_VIVADO/bin/xelab" work.ftl_check_probe --generic_top "$param" -s probe)
    printf '%q ' "${cmd[@]}" > elaborate.command
    "${cmd[@]}" > elaborate.log 2>&1 || rc=$?
    printf 'elaborate_rc=%s\n' "$rc" >> result.txt
    (( rc == 0 )) || exit 0
    cmd=("$XILINX_VIVADO/bin/xsim" probe -R)
elif [[ "$sim" == vcs ]]; then
    cmd=(./simv)
else
    cmd=(./obj_dir/simv)
fi
if [[ "$extra" == error_limit ]]; then
    case "$sim" in
        verilator) cmd+=(+verilator+error+limit+100) ;;
        vcs) cmd+=(+error+100) ;;
        xsim) cmd+=(--onerror quit) ;;
    esac
fi
printf '%q ' timeout 60s "${cmd[@]}" > sim.command
timeout 60s "${cmd[@]}" > sim.log 2>&1 || rc=$?
printf 'sim_rc=%s\n' "$rc" >> result.txt

}
main "$@"
