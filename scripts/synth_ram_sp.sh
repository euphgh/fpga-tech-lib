#!/usr/bin/env bash
# Explicit qualification cases, not a general parameter-sweep framework.
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
module=${1:?module required}
backend=${2:?backend required}
part=${3:?PART is required}
selected=${4:-block_word}
period=${5:-10}
[[ "$module/$backend" == ram_sp/xilinx ]] || { echo "Synthesis supports ram_sp/xilinx" >&2; exit 2; }
source "$root/modules/$module/tests/cases.sh"
if [[ "$selected" == all ]]; then
    for row in "${ram_sp_normal_cases[@]}"; do
        read -r name scope _ <<< "$row"
        [[ "$scope" == both || "$scope" == xilinx ]] || continue
        bash "$0" "$module" "$backend" "$part" "$name" "$period"
    done
    for row in "${ram_sp_param_cases[@]}"; do
        read -r name scope diagnostic synth _ <<< "$row"
        [[ "$scope" == both || "$scope" == xilinx ]] && [[ "$synth" == yes ]] || continue
        bash "$0" "$module" "$backend" "$part" "$name" "$period"
    done
    exit
fi
matched=0
expected=pass
file=0
for row in "${ram_sp_normal_cases[@]}"; do
    read -r name scope width depth lane latency resource init <<< "$row"
    [[ "$name" == "$selected" ]] || continue
    [[ "$scope" == both || "$scope" == xilinx ]] || {
        echo "UNSUPPORTED: $name for Xilinx synthesis" >&2; exit 2;
    }
    matched=1
    break
done
if (( matched == 0 )); then
    for row in "${ram_sp_param_cases[@]}"; do
        read -r name scope expected synth width depth lane latency resource init file <<< "$row"
        [[ "$name" == "$selected" ]] || continue
        [[ "$scope" == both || "$scope" == xilinx ]] && [[ "$synth" == yes ]] || {
            echo "NOT_APPLICABLE: $name has no Xilinx synthesis case" >&2; exit 2;
        }
        matched=1
        break
    done
fi
(( matched == 1 )) || { echo "Unknown synthesis case: $selected" >&2; exit 2; }
work="$root/build/synth/ram_sp/xilinx/$part/$selected"
mkdir -p "$work"
cd "$root"
# Remove stale evidence before resolving tools so an aborted run has no old PASS.
rm -f "$work/result.txt" "$work/mapping.txt" "$work/synthesized.dcp" "$work/synthesized.v" \
    "$work/timing.rpt" "$work/check_timing.rpt" "$work/clocks.rpt" "$work/exceptions.rpt" \
    "$work/utilization.rpt" "$work/cells.txt" "$work/console.log" "$work/synthesis.log" \
    "$work/timing-status.txt" "$work/clock-period.txt"
source "$root/scripts/xilinx_env.sh"
command -v bender >/dev/null || { echo "INFRA_ERROR: bender not found" >&2; exit 2; }
command -v python3 >/dev/null || { echo "INFRA_ERROR: python3 not found" >&2; exit 2; }
bender script flist-plus -t ftl_xilinx -t ftl_synth_ram_sp > "$work/sources.f"
if [[ -n ${FTL_ASSERTION_DISABLE:-} ]]; then
    printf '+define+FTL_ASSERTION_DISABLE\n' >> "$work/sources.f"
fi
cd "$work"
bender --version > bender.version
"$XILINX_VIVADO/bin/vivado" -version > vivado.version
printf '%s\n' "$XILINX_VIVADO/bin/vivado" > vivado.path
sha256sum "${xpm_sources[@]}" > vendor-sources.sha256
printf 'part=%s\ncase=%s\nperiod=%s\nwidth=%s\ndepth=%s\nlane=%s\nlatency=%s\nresource=%s\ninit=%s\nexpected=%s\n' \
    "$part" "$selected" "$period" "$width" "$depth" "$lane" "$latency" "$resource" "$init" "$expected" > config.txt
cmd=("$XILINX_VIVADO/bin/vivado" -mode batch -nojournal -log synthesis.log
    -source "$root/modules/ram_sp/tests/synthesis/xilinx/synth.tcl"
    -tclargs "$part" "$period" "$width" "$depth" "$lane" "$latency" "$resource" "$init" "$file")
printf '%q ' "${cmd[@]}" > synth.command
rc=0
"${cmd[@]}" > console.log 2>&1 || rc=$?
if [[ "$expected" == pass ]]; then
    if (( rc != 0 )) || ! grep -q '^FTL_SYNTH_PASS$' console.log; then
        echo "FAIL synthesis: $selected; see $work/console.log" >&2; exit 1
    fi
else
    rejected=0
    IFS='|' read -ra expected_ids <<< "$expected"
    for expected_id in "${expected_ids[@]}"; do
        if grep -Fq "ERROR: [Synth 8-6058] Synth Error: [$expected_id]" console.log; then
            rejected=1
            break
        fi
    done
    if (( rc == 0 )) || (( rejected == 0 )) || grep -q '^FTL_SYNTH_PASS$' console.log; then
        echo "FAIL expected synthesis rejection: $selected; see $work/console.log" >&2; exit 1
    fi
fi
if [[ "$expected" == pass ]]; then
    printf 'PASS %s expected=%s rc=%s\n' "$selected" "$expected" "$rc" | tee result.txt
    printf 'SYNTHESIS=PASS\nMAPPING=PASS (baseline checks; review netlist)\n' | tee -a result.txt
    if ! python3 "$root/scripts/check_synth_timing.py" "$work" "$period" > timing-status.txt; then
        printf 'TIMING=NOT_ASSESSED\nREASON=classifier execution failed\n' > timing-status.txt
        tee -a result.txt < timing-status.txt
        exit 2
    fi
    cat timing-status.txt | tee -a result.txt
else
    printf 'PASS %s expected=%s rc=%s (expected synthesis rejection)\n' "$selected" "$expected" "$rc" | tee result.txt
fi
