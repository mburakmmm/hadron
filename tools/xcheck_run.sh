#!/usr/bin/env bash
# Links and executes the `zig build xcheck` objects for one host triple against their C oracles.
#
#   tools/xcheck_run.sh [-j N] <xcheck-dir> <triple> [cc...]
#
# Example: tools/xcheck_run.sh zig-out/xcheck x86_64-unknown-linux-gnu cc
#          tools/xcheck_run.sh -j 8 zig-out/xcheck x86_64-pc-windows-msvc zig cc
#
# Each C driver is compiled once; objects are then linked and executed in parallel (`-j`, default:
# number of CPUs). Results are reported in manifest order. CPU profiles the host cannot execute
# are reported as skipped, never as passed. Exits non-zero on any compile/link/run failure or when
# no object was executed. Every executable is killed after `XCHECK_TIMEOUT` seconds (default 300)
# and reported as `TIMEOUT`, so a wrong-code infinite loop fails the run with the object's name
# instead of hanging it.
set -uo pipefail

timeout_s=${XCHECK_TIMEOUT:-300}
case "$timeout_s" in '' | *[!0-9]* | 0) echo "bad XCHECK_TIMEOUT: $timeout_s" >&2; exit 2 ;; esac

# Runs "$@" with a wall-clock limit; returns 124 on timeout. GNU `timeout` when present (Linux,
# Git Bash), otherwise a portable watchdog (macOS ships no `timeout`).
run_limited() {
    if [ -n "${gnu_timeout:-}" ]; then
        timeout -s KILL "$timeout_s" "$@"
        local rc=$?
        [ "$rc" -eq 137 ] && return 124
        return "$rc"
    fi
    "$@" &
    local pid=$!
    local flag="$work/timeout.$i.$dopt"
    # The watchdog must not hold the caller's output pipe (`out=$(...)` waits for every writer),
    # and it takes its `sleep` down with it when cancelled.
    (
        trap 'kill "$s" 2>/dev/null; exit 0' TERM
        sleep "$timeout_s" &
        s=$!
        wait "$s"
        if kill -0 "$pid" 2>/dev/null; then
            : >"$flag"
            kill -9 "$pid" 2>/dev/null
        fi
    ) </dev/null >/dev/null 2>&1 &
    local dog=$!
    wait "$pid"
    local rc=$?
    kill "$dog" 2>/dev/null
    wait "$dog" 2>/dev/null
    if [ -e "$flag" ]; then
        rm -f "$flag"
        return 124
    fi
    return "$rc"
}
gnu_timeout=""
if timeout --version 2>/dev/null | grep -q GNU; then gnu_timeout=1; fi

jobs_max=""
if [ "${1:-}" = "-j" ]; then
    jobs_max=$2
    shift 2
fi
if [ $# -lt 2 ]; then
    echo "usage: $0 [-j N] <xcheck-dir> <triple> [cc...]" >&2
    exit 2
fi
dir=$1
triple=$2
shift 2
if [ $# -eq 0 ]; then set -- cc; fi
if [ -z "$jobs_max" ]; then
    jobs_max=$(getconf _NPROCESSORS_ONLN 2>/dev/null || nproc 2>/dev/null || echo 4)
fi
case "$jobs_max" in '' | *[!0-9]* | 0) echo "bad -j value: $jobs_max" >&2; exit 2 ;; esac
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

# Blocks until fewer than `jobs_max` background jobs run (portable to bash 3.2: no `wait -n`).
throttle() {
    while [ "$(jobs -rp | wc -l)" -ge "$jobs_max" ]; do sleep 0.05; done
}

# Selected manifest rows, in order.
objs=() drvs=() cpus=()
while IFS=$'\t' read -r obj drv obj_triple cpu; do
    [ "$obj_triple" = "$triple" ] || continue
    objs+=("$obj") drvs+=("$drv") cpus+=("$cpu")
done <"$manifest"

# 1. Compile every driver needed on this host once per opt level (-O0 and -O2) in parallel.
driver_opts=(O0 O2)
: >"$work/drivers"
for i in "${!objs[@]}"; do
    case "$profiles" in
        *" ${cpus[$i]} "*) echo "${drvs[$i]}" >>"$work/drivers" ;;
    esac
done
for drv in $(sort -u "$work/drivers"); do
    for dopt in "${driver_opts[@]}"; do
        throttle
        (
            if "$@" -std=c11 "-$dopt" -ffp-contract=off -c "$dir/$drv" -o "$work/$drv.$dopt.o" 2>"$work/$drv.$dopt.err"; then
                : >"$work/$drv.$dopt.ok"
            fi
        ) &
    done
done
wait

# 2. Link and execute every object against both -O0 and -O2 drivers (in parallel); each job leaves its verdict in res.<i>.
for i in "${!objs[@]}"; do
    obj=${objs[$i]} drv=${drvs[$i]} cpu=${cpus[$i]}
    case "$profiles" in
        *" $cpu "*) ;;
        *) printf 'skip\nskip %s: host lacks %s\n' "$obj" "$cpu" >"$work/res.$i"; continue ;;
    esac
    missing_drv=""
    for dopt in "${driver_opts[@]}"; do
        if [ ! -f "$work/$drv.$dopt.ok" ]; then
            missing_drv="$dopt"
            break
        fi
    done
    if [ -n "$missing_drv" ]; then
        { echo fail; echo "FAIL compile $drv (-$missing_drv, for $obj):"; cat "$work/$drv.$missing_drv.err"; } >"$work/res.$i"
        continue
    fi
    throttle
    (
        for dopt in "${driver_opts[@]}"; do
            bin="$work/run.$i.$dopt$exe_ext"
            if ! "$@" "$work/$drv.$dopt.o" "$dir/$obj" "${libs[@]}" -o "$bin" 2>"$work/err.$i.$dopt"; then
                { echo fail; echo "FAIL link $obj (-$dopt driver):"; cat "$work/err.$i.$dopt"; } >"$work/res.$i"
                exit 0
            fi
            rc=0
            out=$(run_limited "$bin" 2>&1) || rc=$?
            if [ "$rc" -ne 0 ]; then
                if [ "$rc" -eq 124 ]; then
                    { echo fail; echo "TIMEOUT $obj (-$dopt driver, killed after ${timeout_s}s):"; printf '%s\n' "$out" | tail -n 20; } >"$work/res.$i"
                else
                    { echo fail; echo "FAIL $obj (-$dopt driver, exit $rc):"; printf '%s\n' "$out" | tail -n 20; } >"$work/res.$i"
                fi
                rm -f "$bin"
                exit 0
            fi
            rm -f "$bin"
        done
        echo pass >"$work/res.$i"
    ) &
done
wait

# 3. Report in manifest order.
pass=0
fail=0
skip=0
for i in "${!objs[@]}"; do
    if [ ! -f "$work/res.$i" ]; then
        fail=$((fail + 1))
        echo "FAIL ${objs[$i]}: no result (job did not finish)"
        continue
    fi
    verdict=$(head -n 1 "$work/res.$i")
    case "$verdict" in
        pass) pass=$((pass + 1)) ;;
        skip) skip=$((skip + 1)); tail -n +2 "$work/res.$i" ;;
        *) fail=$((fail + 1)); tail -n +2 "$work/res.$i" ;;
    esac
done

echo "xcheck $triple: pass=$pass fail=$fail skip=$skip"
[ "$fail" -eq 0 ] && [ "$pass" -gt 0 ]
