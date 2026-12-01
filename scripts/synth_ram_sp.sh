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
command -v bender >/dev/null
command -v vivado >/dev/null
if [[ "$selected" == all ]]; then
    for name in baseline non_power_of_two byte_write latency_2 init_zero block_word block_byte \
        block_latency2 distributed_word distributed_latency2 block_zero distributed_byte block_nine \
        invalid_depth unsupported_depth unsupported_lane unsupported_size unsupported_init_file; do
        bash "$0" "$module" "$backend" "$part" "$name" "$period"
    done
    exit
fi
width=32 depth=32 lane=32 latency=1 resource=0 init=0 expected=pass
case "$selected" in
    baseline) ;;
    non_power_of_two) depth=17 ;;
    byte_write) depth=16 lane=8 ;;
    latency_2) width=64 depth=17 lane=8 latency=2 ;;
    init_zero) width=16 depth=5 lane=16 init=1 latency=2 ;;
    block_word) depth=1024 resource=1 ;;
    block_byte) depth=1024 lane=8 resource=1 ;;
    block_latency2) width=64 depth=1024 lane=8 latency=2 resource=1 ;;
    distributed_word) resource=2 ;;
    distributed_latency2) latency=2 resource=2 ;;
    block_zero) depth=1024 init=1 latency=2 resource=1 ;;
    distributed_byte) lane=8 latency=2 resource=2 ;;
    block_nine) width=36 depth=1024 lane=9 latency=2 resource=1 ;;
    invalid_depth) depth=0 expected=FTL_RAM_SP_INVALID_DEPTH ;;
    unsupported_depth) depth=1 expected=FTL_RAM_SP_XILINX_DEPTH ;;
    unsupported_lane) lane=4 expected=FTL_RAM_SP_XILINX_LANE ;;
    unsupported_size) width=4096 depth=65536 lane=4096 expected=FTL_RAM_SP_XILINX_SIZE ;;
    unsupported_init_file) init=2 expected=FTL_RAM_SP_XILINX_INIT_FILE ;;
    *) echo "Unknown synthesis case: $selected" >&2; exit 2 ;;
esac
work="$root/build/synth/ram_sp/xilinx/$part/$selected"
mkdir -p "$work"
cd "$root"
bender script flist -t ftl_xilinx -t ftl_synth_ram_sp > "$work/sources.f"
cd "$work"
rm -f result.txt mapping.txt synthesized.dcp
bender --version > bender.version
vivado -version > vivado.version
printf 'part=%s\ncase=%s\nperiod=%s\nwidth=%s\ndepth=%s\nlane=%s\nlatency=%s\nresource=%s\ninit=%s\nexpected=%s\n' \
    "$part" "$selected" "$period" "$width" "$depth" "$lane" "$latency" "$resource" "$init" "$expected" > config.txt
cmd=(vivado -mode batch -nojournal -log synthesis.log
    -source "$root/modules/ram_sp/tests/synthesis/xilinx/synth.tcl"
    -tclargs "$part" "$period" "$width" "$depth" "$lane" "$latency" "$resource" "$init")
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
printf 'PASS %s expected=%s rc=%s\n' "$selected" "$expected" "$rc" | tee result.txt
