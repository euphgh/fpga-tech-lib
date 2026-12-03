#!/usr/bin/env bash
# Selection and installation checks: no EDA execution and no fabricated tool passes.
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)
cd "$root"
mkdir -p build/p3/workflow
expect_selection_failure() {
    local name=$1 rc=0
    shift
    "$@" > "build/p3/workflow/$name.log" 2>&1 || rc=$?
    [[ "$rc" == 2 ]] || { echo "FAIL $name rc=$rc"; exit 1; }
    echo "PASS selection $name rc=$rc"
}
expect_selection_failure init_file bash scripts/run_test.sh ram_sp xilinx xsim normal init_file
expect_selection_failure min_depth bash scripts/run_test.sh ram_sp xilinx vcs normal min_depth
expect_selection_failure unknown bash scripts/run_test.sh ram_sp generic vcs normal absent
expect_selection_failure xprop bash scripts/run_test.sh ram_sp generic verilator xprop all
expect_selection_failure unknown_en bash scripts/run_test.sh ram_sp generic verilator negative unknown_en
expect_selection_failure synth_init_file bash scripts/synth_ram_sp.sh ram_sp xilinx xcku040-ffva1156-2-e init_file
expect_selection_failure synth_unknown bash scripts/synth_ram_sp.sh ram_sp xilinx xcku040-ffva1156-2-e absent
(
    unset XILINX_VIVADO
    source scripts/xilinx_env.sh
    printf '%s\n' "$XILINX_VIVADO" > build/p3/workflow/discovered-root.txt
)
selected_root=$(cat build/p3/workflow/discovered-root.txt)
fake="$root/build/p3/workflow/wrong-path"
mkdir -p "$fake"
for tool in vivado xvlog xelab xsim; do
    printf '#!/usr/bin/env bash\nexit 199\n' > "$fake/$tool"
    chmod +x "$fake/$tool"
done
(
    export XILINX_VIVADO="$selected_root" PATH="$fake:$PATH"
    source scripts/xilinx_env.sh
    for tool in vivado xvlog xelab xsim; do
        [[ $(command -v "$tool") == "$selected_root/bin/$tool" ]]
        printf '%s\n' "$(command -v "$tool")"
    done
    sha256sum "${xpm_sources[@]}"
) > build/p3/workflow/explicit-root-wrong-path.log
echo 'PASS explicit root overrides inconsistent PATH'
expect_selection_failure missing_root env XILINX_VIVADO="$fake/missing" bash -ec 'source scripts/xilinx_env.sh'
