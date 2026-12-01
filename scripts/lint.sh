#!/usr/bin/env bash
# Lint the resolved design or legal normal testbench with Slang.
set -euo pipefail

root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
cd "$root"

backend=${1:?backend required}
kind=${2:?lint kind required}
[[ "$backend" == generic || "$backend" == xilinx ]] || { echo "Unsupported backend: $backend" >&2; exit 2; }

targets=(-t "ftl_$backend")
xpm_sources=()
if [[ "$backend" == xilinx ]]; then
    source "$root/scripts/xilinx_env.sh"
fi
top=ftl_ram_sp
case "$kind" in
    design) ;;
    normal) top=ftl_ram_sp_tb; targets+=(-t ftl_test_ram_sp) ;;
    *) echo "Unknown lint kind: $kind" >&2; exit 2 ;;
esac

command -v bender >/dev/null
command -v slang >/dev/null
work="$root/build/lint/$backend/$kind"
mkdir -p "$work"
bender --version | tee "$work/bender.version"
slang --version | tee "$work/slang.version"
if [[ "$backend" == xilinx ]]; then
    printf '%s\n' "$XILINX_VIVADO" > "$work/vivado.root"
    "$XILINX_VIVADO/bin/vivado" -version > "$work/vivado.version"
    sha256sum "${xpm_sources[@]}" > "$work/vendor-sources.sha256"
fi
bender script flist "${targets[@]}" > "$work/sources.f"
(
    cd "$work"
    slang --lint-only --timescale 1ns/1ps --top "${top}" "${xpm_sources[@]}" -f sources.f
) 2>&1 | tee "$work/lint.log"
