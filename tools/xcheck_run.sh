#!/usr/bin/env bash
# Links and executes the `zig build xcheck` objects for one host triple against their C oracles.
#
#   tools/xcheck_run.sh <xcheck-dir> <triple> [cc...]
#
# Example: tools/xcheck_run.sh zig-out/xcheck x86_64-unknown-linux-gnu cc
#          tools/xcheck_run.sh zig-out/xcheck x86_64-pc-windows-msvc zig cc
#
# CPU profiles the host cannot execute are reported as skipped, never as passed. Exits non-zero
# on any link/run failure or when no object was executed.
set -uo pipefail

if [ $# -lt 2 ]; then
    echo "usage: $0 <xcheck-dir> <triple> [cc...]" >&2
    exit 2
fi
dir=$1
triple=$2
shift 2
if [ $# -eq 0 ]; then set -- cc; fi
here=$(cd "$(dirname "$0")" && pwd)
manifest="$dir/manifest.tsv"
[ -f "$manifest" ] || { echo "missing $manifest (run zig build xcheck first)" >&2; exit 2; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
exe_ext=""
libs=(-pthread -lm)
case "$triple" in
    *windows*) exe_ext=".exe"; libs=() ;;
esac

if ! "$@" -std=c11 -O0 "$here/xcheck_cpu_probe.c" -o "$work/probe$exe_ext" 2>"$work/err"; then
    cat "$work/err" >&2
    echo "cannot build CPU probe" >&2
    exit 2
fi
profiles=" $("$work/probe$exe_ext" | tr -d '\r') "
echo "host CPU profiles:$profiles"

pass=0
fail=0
skip=0
while IFS=$'\t' read -r obj drv obj_triple cpu; do
    [ "$obj_triple" = "$triple" ] || continue
    case "$profiles" in
        *" $cpu "*) ;;
        *) skip=$((skip + 1)); echo "skip $obj: host lacks $cpu"; continue ;;
    esac
    bin="$work/run$exe_ext"
    if ! "$@" -std=c11 -O0 -ffp-contract=off "$dir/$drv" "$dir/$obj" "${libs[@]}" -o "$bin" 2>"$work/err"; then
        fail=$((fail + 1))
        echo "FAIL link $obj:"
        cat "$work/err"
        continue
    fi
    if out=$("$bin" 2>&1); then
        pass=$((pass + 1))
    else
        rc=$?
        fail=$((fail + 1))
        echo "FAIL $obj (exit $rc):"
        printf '%s\n' "$out" | tail -n 20
    fi
done <"$manifest"

echo "xcheck $triple: pass=$pass fail=$fail skip=$skip"
[ "$fail" -eq 0 ] && [ "$pass" -gt 0 ]
