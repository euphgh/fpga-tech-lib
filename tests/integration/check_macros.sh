#!/usr/bin/env bash
# Qualify common design-check macros: static rejection, runtime checks and
# caller-owned synthesis exclusion. Each expected failure is isolated.
set -euo pipefail
ulimit -c 0

main() {
    root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)
    source "$root/scripts/sim_result.sh"
    sim=${1:?simulator or all}
    if [[ "$sim" == all ]]; then
        for tool in vcs verilator xsim vivado; do
            bash "$0" "$tool"
        done
        return
    fi
    case "$sim" in
        vcs|verilator|xsim|vivado) ;;
        *) echo "Unsupported tool: $sim" >&2; exit 2 ;;
    esac
    work_root="$root/build/p3/macros/$sim"
    mkdir -p "$work_root"
    find "$work_root" -mindepth 2 -maxdepth 2 -name result.txt -delete
    if [[ "$sim" == xsim || "$sim" == vivado ]]; then
        source "$root/scripts/xilinx_env.sh"
    else
        command -v "$sim" >/dev/null || { echo "INFRA_ERROR: $sim not found" >&2; exit 2; }
    fi
    command -v bender >/dev/null
    cd "$root"
    bender script flist-plus -t ftl_macro_probe > "$work_root/sources.f"
    if [[ -n ${FTL_ASSERTION_DISABLE:-} ]]; then
        printf '+define+FTL_ASSERTION_DISABLE\n' >> "$work_root/sources.f"
    fi
    bender --version > "$work_root/bender.version"

    sim_case() {
        local mode=$1 expected=$2 diagnostic=${3:-}
        shift 3
        local work="$work_root/$mode"
        local rc=0 status=0
        local -a params=("$@") includes=()
        mkdir -p "$work"
        cd "$work"
        rm -rf compile.log sim.log elaborate.log result.txt sources.prj simv obj_dir
        cp "$work_root/sources.f" .
        if [[ "$sim" == xsim ]]; then
            while IFS= read -r line; do
                case "$line" in
                    +incdir+*) includes+=(-i "${line#+incdir+}") ;;
                    +define+*) includes+=(-d "${line#+define+}") ;;
                    "") ;;
                    *) printf 'sv work "%s"\n' "$line" >> sources.prj ;;
                esac
            done < sources.f
            cmd=("$XILINX_VIVADO/bin/xvlog" --sv --prj sources.prj "${includes[@]}")
        elif [[ "$sim" == vcs ]]; then
            cmd=(vcs -full64 -sverilog -timescale=1ns/1ps -assert svaext
                -f sources.f -top ftl_macro_probe_tb "${params[@]}" -o simv)
        else
            cmd=(verilator --binary --timing --assert --timescale 1ns/1ps
                -f sources.f --top-module ftl_macro_probe_tb "${params[@]}"
                --Mdir obj_dir -o simv)
        fi
        printf '%q ' "${cmd[@]}" > compile.command
        if ! "${cmd[@]}" > compile.log 2>&1; then
            printf 'FAIL %s compile failure\n' "$mode" | tee result.txt
            return 1
        fi
        if [[ "$sim" == xsim ]]; then
            cmd=("$XILINX_VIVADO/bin/xelab" work.ftl_macro_probe_tb "${params[@]}" -s macro)
            printf '%q ' "${cmd[@]}" > elaborate.command
            if ! "${cmd[@]}" > elaborate.log 2>&1; then
                printf 'FAIL %s elaboration failure\n' "$mode" | tee result.txt
                return 1
            fi
            cmd=("$XILINX_VIVADO/bin/xsim" macro -R)
        elif [[ "$sim" == vcs ]]; then
            cmd=(./simv)
        else
            cmd=(./obj_dir/simv)
        fi
        printf '%q ' timeout 60s "${cmd[@]}" > sim.command
        timeout 60s "${cmd[@]}" > sim.log 2>&1 || rc=$?
        printf 'sim_rc=%s\n' "$rc" > result.txt
        if [[ "$expected" == normal ]]; then
            ftl_sim_normal "$sim" sim.log "$rc" FTL_TEST_COMPLETE || status=$?
        else
            ftl_sim_fatal "$sim" sim.log "$rc" "$diagnostic" || status=$?
        fi
        if (( status != 0 )); then
            printf 'FAIL %s rc=%s status=%s\n' "$mode" "$rc" "$status" | tee -a result.txt
            return 1
        fi
        printf 'PASS %s rc=%s expected=%s\n' "$mode" "$rc" "$expected" | tee -a result.txt
    }

    synth_case() {
        local mode=$1 expect=$2 rc=0 status=0
        local work="$work_root/synth-$mode"
        mkdir -p "$work"
        cd "$work"
        rm -f synth.log synthesized.v result.txt
        cp "$work_root/sources.f" .
        local generics="LEGAL=1"
        [[ "$mode" != static_bad ]] || generics="LEGAL=0"
        cat > synth.tcl <<TCL
create_project -in_memory -part xcku040-ffva1156-2-e
set f [open sources.f r]
foreach source [split [read \$f] \n] {
    if {[string match "+incdir+*" \$source]} {
        set_property include_dirs [concat [get_property include_dirs [current_fileset]] \\
            [list [string range \$source 8 end]]] [current_fileset]
    } elseif {[string match "+define+*" \$source]} {
        set_property verilog_define [concat [get_property verilog_define [current_fileset]] \\
            [list [string range \$source 8 end]]] [current_fileset]
    } elseif {[string trim \$source] ne ""} {
        read_verilog -sv \$source
    }
}
synth_design -top ftl_macro_probe -mode out_of_context -generic [list $generics]
write_verilog -force -mode funcsim synthesized.v
puts FTL_MACRO_SYNTH_PASS
exit
TCL
        printf '%q ' "$XILINX_VIVADO/bin/vivado" -mode batch -nojournal \
            -source synth.tcl > synth.command
        "$XILINX_VIVADO/bin/vivado" -mode batch -nojournal -source synth.tcl \
            > synth.log 2>&1 || rc=$?
        printf 'synth_rc=%s\n' "$rc" > result.txt
        if [[ "$expect" == pass ]]; then
            if (( rc != 0 )) || ! grep -q '^FTL_MACRO_SYNTH_PASS$' synth.log; then
                printf 'FAIL %s synthesis rc=%s\n' "$mode" "$rc" | tee -a result.txt
                return 1
            fi
            if grep -q 'FTL_MACRO_SVA\|FTL_MACRO_PROC\|FTL_MACRO_COMB' synthesized.v synth.log; then
                printf 'FAIL %s runtime checks were not synthesis-excluded\n' "$mode" |
                    tee -a result.txt
                return 1
            fi
            printf 'PASS %s synthesis rc=%s exclusion=PASS\n' "$mode" "$rc" |
                tee -a result.txt
        else
            if (( rc == 0 )) || ! grep -q 'Synth 8-6058' synth.log ||
                ! grep -Fq '[FTL_MACRO_STATIC]' synth.log; then
                printf 'FAIL %s expected static synthesis rejection rc=%s\n' "$mode" "$rc" |
                    tee -a result.txt
                return 1
            fi
            printf 'PASS %s synthesis rejection rc=%s diagnostic=FTL_MACRO_STATIC\n' \
                "$mode" "$rc" | tee -a result.txt
        fi
    }

    if [[ "$sim" == vivado ]]; then
        synth_case legal pass
        synth_case static_bad reject
        return
    fi

    if [[ -n ${FTL_ASSERTION_DISABLE:-} ]]; then
        case "$sim" in
            vcs)
                sim_case disabled_runtime normal "" \
                    -pvalue+ftl_macro_probe_tb.ENABLE=1 \
                    -pvalue+ftl_macro_probe_tb.SVA_BAD=1 \
                    -pvalue+ftl_macro_probe_tb.PROC_BAD=1 \
                    -pvalue+ftl_macro_probe_tb.COMB_BAD=1
                sim_case static_bad fatal FTL_MACRO_STATIC \
                    -pvalue+ftl_macro_probe_tb.LEGAL=0
                ;;
            verilator)
                sim_case disabled_runtime normal "" \
                    -GENABLE=1 -GSVA_BAD=1 -GPROC_BAD=1 -GCOMB_BAD=1
                sim_case static_bad fatal FTL_MACRO_STATIC -GLEGAL=0
                ;;
            xsim)
                sim_case disabled_runtime normal "" \
                    --generic_top ENABLE=1 --generic_top SVA_BAD=1 \
                    --generic_top PROC_BAD=1 --generic_top COMB_BAD=1
                sim_case static_bad fatal FTL_MACRO_STATIC --generic_top LEGAL=0
                ;;
        esac
        return
    fi

    if [[ "$sim" == vcs ]]; then
        sim_case legal normal "" \
            -pvalue+ftl_macro_probe_tb.LEGAL=1 -pvalue+ftl_macro_probe_tb.ENABLE=1
        sim_case enable_off normal "" \
            -pvalue+ftl_macro_probe_tb.ENABLE=0 -pvalue+ftl_macro_probe_tb.SVA_BAD=1
        sim_case static_bad fatal FTL_MACRO_STATIC -pvalue+ftl_macro_probe_tb.LEGAL=0
        sim_case sva_bad fatal FTL_MACRO_SVA -pvalue+ftl_macro_probe_tb.SVA_BAD=1
        sim_case proc_bad fatal FTL_MACRO_PROC -pvalue+ftl_macro_probe_tb.PROC_BAD=1
        sim_case comb_bad fatal FTL_MACRO_COMB -pvalue+ftl_macro_probe_tb.COMB_BAD=1
    elif [[ "$sim" == verilator ]]; then
        sim_case legal normal "" -GLEGAL=1 -GENABLE=1
        sim_case enable_off normal "" -GENABLE=0 -GSVA_BAD=1
        sim_case static_bad fatal FTL_MACRO_STATIC -GLEGAL=0
        sim_case sva_bad fatal FTL_MACRO_SVA -GSVA_BAD=1
        sim_case proc_bad fatal FTL_MACRO_PROC -GPROC_BAD=1
        sim_case comb_bad fatal FTL_MACRO_COMB -GCOMB_BAD=1
    else
        sim_case legal normal "" --generic_top LEGAL=1 --generic_top ENABLE=1
        sim_case enable_off normal "" --generic_top ENABLE=0 --generic_top SVA_BAD=1
        sim_case static_bad fatal FTL_MACRO_STATIC --generic_top LEGAL=0
        sim_case sva_bad fatal FTL_MACRO_SVA --generic_top SVA_BAD=1
        sim_case proc_bad fatal FTL_MACRO_PROC --generic_top PROC_BAD=1
        sim_case comb_bad fatal FTL_MACRO_COMB --generic_top COMB_BAD=1
    fi
}
main "$@"
