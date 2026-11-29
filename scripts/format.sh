#!/usr/bin/env bash
# Apply or check the formatter without modifying third-party/generated sources.
set -euo pipefail

root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
cd "$root"
mode=${1:?format mode required}
[[ "$mode" == apply || "$mode" == check ]] || exit 2
command -v verible-verilog-format >/dev/null
flags=(--indentation_spaces=4 --column_limit=100)
failed=0
mkdir -p build/format
list=$(mktemp "$root/build/format/files.XXXXXX")
tmp=$(mktemp "$root/build/format/output.XXXXXX")
trap 'rm -f -- "$list" "$tmp"' EXIT
find common modules -type f \( -name '*.sv' -o -name '*.svh' \) -print0 > "$list"

while IFS= read -r -d '' file; do
    if [[ "$mode" == apply ]]; then
        verible-verilog-format "${flags[@]}" --inplace "$file"
    else
        verible-verilog-format "${flags[@]}" "$file" > "$tmp"
        if ! diff -u -- "$file" "$tmp"; then
            failed=1
        fi
    fi
done < "$list"
exit "$failed"
