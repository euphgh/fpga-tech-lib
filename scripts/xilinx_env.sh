#!/usr/bin/env bash
# Source from local flows; use the XPM library matching the selected Vivado.
if [[ -z ${XILINX_VIVADO:-} ]]; then
    command -v vivado >/dev/null
    XILINX_VIVADO=$(dirname -- "$(dirname -- "$(readlink -f -- "$(command -v vivado)")")")
fi
XILINX_VIVADO=$(cd -- "$XILINX_VIVADO" && pwd -P)
export XILINX_VIVADO
[[ -x "$XILINX_VIVADO/bin/vivado" ]] || {
    echo "INFRA_ERROR: missing $XILINX_VIVADO/bin/vivado" >&2
    exit 2
}
# Prefer the selected installation for vendor subprocesses as well.
export PATH="$XILINX_VIVADO/bin:$PATH"
xpm_sources=(
    "$XILINX_VIVADO/data/ip/xpm/xpm_cdc/hdl/xpm_cdc.sv"
    "$XILINX_VIVADO/data/ip/xpm/xpm_memory/hdl/xpm_memory.sv"
)
for source in "${xpm_sources[@]}"; do
    [[ -r "$source" ]] || { echo "Missing XPM source: $source" >&2; exit 2; }
done
