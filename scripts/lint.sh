#!/usr/bin/env bash
# Lint the resolved design or legal normal testbench with Slang.
set -euo pipefail

root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
cd "$root"

backend=${1:?backend required}
kind=${2:?lint kind required}
[[ "$backend" == generic ]] || { echo "Unsupported initial backend: $backend" >&2; exit 2; }

targets=(-t ftl_generic)
case "$kind" in
    design) ;;
    normal) targets+=(-t ftl_test_ram_sp) ;;
    *) echo "Unknown lint kind: $kind" >&2; exit 2 ;;
esac

command -v bender >/dev/null
command -v slang >/dev/null
work="$root/build/lint/$backend/$kind"
mkdir -p "$work"
bender --version | tee "$work/bender.version"
slang --version | tee "$work/slang.version"
bender script flist "${targets[@]}" > "$work/sources.f"
(
    cd "$work"
    slang --lint-only --timescale 1ns/1ps -f sources.f
) 2>&1 | tee "$work/lint.log"
