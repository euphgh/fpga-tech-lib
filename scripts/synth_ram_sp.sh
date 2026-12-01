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
source "$root/scripts/xilinx_env.sh"
command -v bender >/dev/null
work="$root/build/synth/ram_sp/xilinx/$part/$selected"
mkdir -p "$work"
cd "$root"
bender script flist -t ftl_xilinx -t ftl_synth_ram_sp > "$work/sources.f"
cd "$work"
rm -f result.txt mapping.txt synthesized.dcp synthesized.v timing.rpt check_timing.rpt \
    clocks.rpt exceptions.rpt utilization.rpt cells.txt console.log synthesis.log timing-status.txt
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
    if (( rc == 0 )) || ! grep -Fq "ERROR: [Synth 8-6058] Synth Error: [$expected]" console.log || grep -q '^FTL_SYNTH_PASS$' console.log; then
        echo "FAIL expected synthesis rejection: $selected; see $work/console.log" >&2; exit 1
    fi
fi
if [[ "$expected" == pass ]]; then
    printf 'PASS %s expected=%s rc=%s\n' "$selected" "$expected" "$rc" | tee result.txt
    printf 'SYNTHESIS=PASS\nMAPPING=PASS (baseline checks; review netlist)\n' | tee -a result.txt
    cat timing-status.txt | tee -a result.txt
else
    printf 'PASS %s expected=%s rc=%s (expected synthesis rejection)\n' "$selected" "$expected" "$rc" | tee result.txt
fi
