#!/usr/bin/env bash
# Synthetic native-log classification tests; no EDA tools are executed.
set -euo pipefail

root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)
source "$root/scripts/sim_result.sh"
work="$root/build/p3/classifier"
mkdir -p "$work"
failed=0

expect() {
    local expected=$1 label=$2
    shift 2
    local rc=0
    "$@" || rc=$?
    if [[ "$rc" == "$expected" ]]; then
        printf 'PASS classifier %s rc=%s\n' "$label" "$rc"
    else
        printf 'FAIL classifier %s expected=%s actual=%s\n' "$label" "$expected" "$rc"
        failed=1
    fi
}

cat > "$work/vcs-clean.log" <<'EOF'
FTL_TEST_COMPLETE normal
$finish called from file "tb.sv", line 10.
EOF
cat > "$work/vcs-error.log" <<'EOF'
Error: [FTL_TEST_EXPECT] intentional mismatch
FTL_TEST_COMPLETE normal
$finish called from file "tb.sv", line 10.
EOF
cat > "$work/vcs-multi-error.log" <<'EOF'
Error: [FTL_TEST_EXPECT] one
Error: [FTL_TEST_EXPECT] two
Error: [FTL_TEST_EXPECT] three
FTL_TEST_COMPLETE normal
$finish called from file "tb.sv", line 10.
EOF
cat > "$work/vcs-fatal.log" <<'EOF'
Fatal: [FTL_DIAG] expected rejection
$finish called from file "tb.sv", line 10.
EOF
cat > "$work/vcs-fatal-wrong.log" <<'EOF'
Fatal: [FTL_OTHER] different rejection
$finish called from file "tb.sv", line 10.
EOF
cat > "$work/vcs-fatal-error.log" <<'EOF'
Error: unrelated error
Fatal: [FTL_DIAG] expected rejection
$finish called from file "tb.sv", line 10.
EOF
cat > "$work/vcs-fatal-no-finish.log" <<'EOF'
Fatal: [FTL_DIAG] expected rejection
EOF
cat > "$work/vcs-fatal-complete.log" <<'EOF'
Fatal: [FTL_DIAG] expected rejection
FTL_TEST_COMPLETE normal
$finish called from file "tb.sv", line 10.
EOF
cat > "$work/vcs-missing-complete.log" <<'EOF'
$finish called from file "tb.sv", line 10.
EOF
cat > "$work/vcs-timeout.log" <<'EOF'
FTL_TEST_COMPLETE normal
$finish called from file "tb.sv", line 10.
EOF
cat > "$work/vcs-license.log" <<'EOF'
Error: License checkout failed
EOF
cat > "$work/vcs-fatal-alt.log" <<'EOF'
Fatal: [FTL_ALT_B] alternative diagnostic
$finish called from file "tb.sv", line 10.
EOF
cat > "$work/vcs-error-fatal.log" <<'EOF'
Error: [FTL_TEST_EXPECT] one error
Fatal: [FTL_DIAG] fatal after error
$finish called from file "tb.sv", line 10.
EOF
cat > "$work/xsim-clean.log" <<'EOF'
FTL_TEST_COMPLETE normal
$finish called at time : 1 ns
EOF
cat > "$work/xsim-error.log" <<'EOF'
Error: [FTL_TEST_EXPECT] intentional mismatch
FTL_TEST_COMPLETE normal
$finish called at time : 1 ns
EOF
cat > "$work/xsim-fatal.log" <<'EOF'
Fatal: [FTL_DIAG] expected rejection
$finish called at time : 1 ns
EOF
cat > "$work/xsim-infra.log" <<'EOF'
ERROR: [Common 17-206] tool environment failure
EOF
cat > "$work/verilator-clean.log" <<'EOF'
FTL_TEST_COMPLETE normal
- tb.sv: Verilog $finish
EOF
cat > "$work/verilator-error.log" <<'EOF'
%Error: tb.sv:10: intentional mismatch
FTL_TEST_COMPLETE normal
- tb.sv: Verilog $finish
EOF
cat > "$work/verilator-fatal.log" <<'EOF'
[1000] %Fatal: [FTL_DIAG] expected rejection
%Error: tb.sv:10: Verilog $stop
EOF
cat > "$work/verilator-fatal-no-stop.log" <<'EOF'
[1000] %Fatal: [FTL_DIAG] expected rejection
EOF
cat > "$work/verilator-crash.log" <<'EOF'
Segmentation fault
EOF

expect 0 vcs-clean ftl_sim_normal vcs "$work/vcs-clean.log" 0
expect 1 vcs-error ftl_sim_normal vcs "$work/vcs-error.log" 0
expect 1 vcs-multi-error ftl_sim_normal vcs "$work/vcs-multi-error.log" 0
expect 1 vcs-missing-complete ftl_sim_normal vcs "$work/vcs-missing-complete.log" 0
cat > "$work/vcs-timeout-marker.log" <<'EOF'
FTL_TEST_TIMEOUT
$finish called from file "tb.sv", line 10.
EOF
expect 1 vcs-timeout-marker ftl_sim_normal vcs "$work/vcs-timeout-marker.log" 0
expect 0 vcs-fatal ftl_sim_fatal vcs "$work/vcs-fatal.log" 0 FTL_DIAG
expect 1 vcs-fatal-wrong ftl_sim_fatal vcs "$work/vcs-fatal-wrong.log" 0 FTL_DIAG
expect 1 vcs-fatal-error ftl_sim_fatal vcs "$work/vcs-fatal-error.log" 0 FTL_DIAG
expect 1 vcs-fatal-no-finish ftl_sim_fatal vcs "$work/vcs-fatal-no-finish.log" 0 FTL_DIAG
expect 1 vcs-fatal-complete ftl_sim_fatal vcs "$work/vcs-fatal-complete.log" 0 FTL_DIAG
expect 0 vcs-fatal-alternative ftl_sim_fatal vcs "$work/vcs-fatal-alt.log" 0 "FTL_ALT_A|FTL_ALT_B"
expect 1 vcs-fatal-alternative-miss ftl_sim_fatal vcs "$work/vcs-fatal-alt.log" 0 "FTL_ALT_A|FTL_ALT_C"
expect 1 vcs-error-fatal-normal ftl_sim_normal vcs "$work/vcs-error-fatal.log" 0
expect 1 vcs-error-fatal-fatal ftl_sim_fatal vcs "$work/vcs-error-fatal.log" 0 FTL_DIAG
expect 0 xsim-clean ftl_sim_normal xsim "$work/xsim-clean.log" 0
expect 1 xsim-error ftl_sim_normal xsim "$work/xsim-error.log" 0
expect 0 xsim-fatal ftl_sim_fatal xsim "$work/xsim-fatal.log" 0 FTL_DIAG
expect 0 verilator-clean ftl_sim_normal verilator "$work/verilator-clean.log" 0
expect 1 verilator-error ftl_sim_normal verilator "$work/verilator-error.log" 0
expect 0 verilator-fatal ftl_sim_fatal verilator "$work/verilator-fatal.log" 1 FTL_DIAG
expect 1 verilator-fatal-no-stop ftl_sim_fatal verilator "$work/verilator-fatal-no-stop.log" 1 FTL_DIAG
expect 2 vcs-timeout-infra ftl_sim_normal vcs "$work/vcs-timeout.log" 124
expect 2 vcs-crash-infra ftl_sim_fatal vcs "$work/vcs-clean.log" 139 FTL_DIAG
expect 2 vcs-license-infra ftl_sim_normal vcs "$work/vcs-license.log" 1
expect 2 xsim-infra ftl_sim_fatal xsim "$work/xsim-infra.log" 0 FTL_DIAG
expect 2 verilator-crash-infra ftl_sim_normal verilator "$work/verilator-crash.log" 139
expect 2 verilator-missing-tool ftl_sim_normal verilator "$work/vcs-clean.log" 127

if (( failed != 0 )); then
    echo "Classifier tests failed" >&2
    exit 1
fi
echo "All classifier tests passed"
