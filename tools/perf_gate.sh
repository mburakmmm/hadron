#!/usr/bin/env bash
# M05P/P5.2 performance regression gate and P6.0a measurement protocol (development and CI tool).
#
#   tools/perf_gate.sh [options] BASE_REF     gate the working tree against BASE_REF
#   tools/perf_gate.sh [options] -S           self-vs-self calibration of this host (no base)
#
# Options: -p PROFILE (policy profile, default apple-m4; CI uses `ci`), -l LEVELS (default o1,o2,o3),
# -r ROUNDS (default 2; -S and -K need >= 3), -n RUNS per runtime sample (default 5), -s SAMPLES per
# compile sample (default 7), -c CPU (pin every benchmark process to logical CPU N: `taskset -c N`
# on Linux, HADRON_BENCH_AFFINITY=1<<N on Windows; macOS cannot pin and records `unpinned`),
# -o OUTDIR (reports; default a fresh temporary directory), -R (report only, never fail),
# -K (checkpoint: requires the profile's checkpoint_rounds, 3), -L MAX (idle-check limit, default
# 0.25; 0 disables), -W SECONDS (wait up to this long for the load to fall below the limit; default
# 0. A CI runner that has just booted reports a high load average for a few minutes).
#
# Idle check (P6.0a): measurements taken while other software loads the machine (a video stream, a
# build, an indexer) are not comparable. Before building, the script samples the load: Linux and
# macOS 1-minute load average divided by the logical CPU count, Windows `Win32_Processor`
# LoadPercentage / 100; above MAX (default 0.25) it stops with exit 2. Every report also records
# the load in its `environment` block.
#
# Both sides are built ReleaseFast (`zig build bench-install --prefix`, outside zig-out/), the base
# in a temporary detached git worktree; `bench-runtime` runs ROUNDS times per side, interleaved
# base/current, then `bench-compile` once per side; when that shows a compile-time slowdown, a second
# compile round runs, and only a slowdown in both counts. `perf-gate` judges with
# benchmarks/perf_gate_policy.json. With -S both sides are the current build and the result is a
# host profile from `perf-gate --calibrate` (store it in the policy file under the host's name).
# Exit: 0 pass, 1 regression, 2 setup error. The working tree is never modified.
set -uo pipefail

profile=apple-m4
levels=o1,o2,o3
rounds=2
runs=5
samples=7
cpu=""
out=""
report_only=""
self=""
checkpoint=""
max_load=0.25
max_wait=0
usage() { echo "usage: $0 [-p PROFILE] [-l LEVELS] [-r ROUNDS] [-n RUNS] [-s SAMPLES] [-c CPU] [-o OUTDIR] [-L MAXLOAD] [-R] [-K] (BASE_REF | -S)" >&2; exit 2; }
while getopts "p:l:r:n:s:c:o:L:W:RSK" opt; do
    case "$opt" in
        p) profile=$OPTARG ;;
        l) levels=$OPTARG ;;
        r) rounds=$OPTARG ;;
        n) runs=$OPTARG ;;
        s) samples=$OPTARG ;;
        c) cpu=$OPTARG ;;
        o) out=$OPTARG ;;
        L) max_load=$OPTARG ;;
        W) max_wait=$OPTARG ;;
        R) report_only=--report-only ;;
        S) self=1 ;;
        K) checkpoint=--checkpoint ;;
        *) usage ;;
    esac
done
shift $((OPTIND - 1))
if [ -n "$self" ]; then [ $# -eq 0 ] || usage; else [ $# -eq 1 ] || usage; fi
for v in "$rounds" "$runs" "$samples" ${cpu:+"$cpu"}; do
    case "$v" in '' | *[!0-9]*) echo "rounds/runs/samples/cpu must be non-negative integers" >&2; exit 2 ;; esac
done
[ "$rounds" -ge 1 ] && [ "$runs" -ge 1 ] && [ "$samples" -ge 1 ] || { echo "rounds/runs/samples must be positive" >&2; exit 2; }
{ [ -z "$self" ] && [ -z "$checkpoint" ]; } || [ "$rounds" -ge 3 ] || { echo "-S and -K need -r 3 or more" >&2; exit 2; }
case "$max_load" in '' | *[!0-9.]*) echo "-L must be a non-negative number" >&2; exit 2 ;; esac
case "$max_wait" in '' | *[!0-9]*) echo "-W must be a non-negative number of seconds" >&2; exit 2 ;; esac

os=$(uname -s)
# Windows load as a fraction of capacity: the smallest of three LoadPercentage samples (each is
# inflated by the WMI query itself; a persistent workload shows in all of them).
win_load_ps='$m = 100; foreach ($i in 1..3) { $l = (Get-CimInstance Win32_Processor | Measure-Object LoadPercentage -Average).Average; if ($l -lt $m) { $m = $l }; Start-Sleep -Milliseconds 500 }; $m / 100'
# Host load as a fraction of its capacity (see the idle check above); "" when it cannot be read.
host_load() {
    case "$os" in
        Linux)
            local vm host
            vm=$(awk -v n="$(getconf _NPROCESSORS_ONLN)" '{ printf "%.2f", $1 / n }' /proc/loadavg)
            # WSL2 cannot see the Windows host's load; ask the host through interop.
            if grep -qi microsoft /proc/sys/kernel/osrelease 2>/dev/null && command -v powershell.exe >/dev/null; then
                host=$(powershell.exe -NoProfile -Command "$win_load_ps" 2>/dev/null | tr -d '\r')
                awk -v a="$vm" -v b="${host:-0}" 'BEGIN { printf "%.2f", (b > a ? b : a) }'
            else
                echo "$vm"
            fi ;;
        Darwin) sysctl -n vm.loadavg | awk -v n="$(sysctl -n hw.logicalcpu)" '{ printf "%.2f", $2 / n }' ;;
        MINGW* | MSYS* | CYGWIN*) powershell -NoProfile -Command "$win_load_ps" 2>/dev/null | tr -d '\r' ;;
    esac
}
if [ "$max_load" != 0 ]; then
    busy() { load=$(host_load); [ -n "$load" ] && awk -v l="$load" -v m="$max_load" 'BEGIN { exit !(l > m) }'; }
    waited=0
    while busy && [ "$waited" -lt "$max_wait" ]; do
        [ "$waited" = 0 ] && echo "perf-gate: host load $load above $max_load; waiting up to ${max_wait}s"
        sleep 15
        waited=$((waited + 15))
    done
    if busy; then
        echo "perf-gate: host is busy (load $load of capacity > $max_load); close other workloads or pass -L" >&2
        exit 2
    fi
    echo "perf-gate: host load ${load:-unknown} (limit $max_load)"
fi

# CPU pinning (P6.0a protocol).
pin=()
case "$os" in
    Linux)
        if [ -n "$cpu" ]; then
            command -v taskset >/dev/null || { echo "-c needs taskset (util-linux)" >&2; exit 2; }
            pin=(taskset -c "$cpu")
        fi ;;
    MINGW* | MSYS* | CYGWIN*)
        if [ -n "$cpu" ]; then export HADRON_BENCH_AFFINITY; HADRON_BENCH_AFFINITY=$(printf '0x%x' $((1 << cpu))); fi ;;
    *) [ -n "$cpu" ] && echo "perf-gate: $os cannot pin; -c ignored, reports record unpinned" >&2 ;;
esac

repo=$(git rev-parse --show-toplevel) || exit 2
[ -n "$out" ] || out=$(mktemp -d "${TMPDIR:-/tmp}/perf-gate.XXXXXX")
mkdir -p "$out" || exit 2
out=$(cd "$out" && pwd)

if [ -n "$self" ]; then
    wt=$repo
    echo "perf-gate: self-vs-self calibration of $(git -C "$repo" rev-parse --short HEAD), $rounds rounds; reports in $out"
else
    base_sha=$(git -C "$repo" rev-parse --verify --quiet "$1^{commit}") || { echo "unknown BASE_REF: $1" >&2; exit 2; }
    wt=$(mktemp -d "${TMPDIR:-/tmp}/perf-gate-base.XXXXXX")
    rmdir "$wt"
    cleanup() {
        git -C "$repo" worktree remove --force "$wt" >/dev/null 2>&1
        git -C "$repo" worktree prune >/dev/null 2>&1
    }
    trap cleanup EXIT
    git -C "$repo" worktree add --detach --quiet "$wt" "$base_sha" || { echo "cannot create base worktree" >&2; exit 2; }
    echo "perf-gate: base $base_sha, current $(git -C "$repo" rev-parse --short HEAD)$(git -C "$repo" diff --quiet HEAD -- && echo '' || echo ' + working-tree changes'); reports in $out"
fi

install_side() { # SIDE DIR EXE,EXE...
    local only=()
    # A base from before `-Dbench` installs every benchmark.
    if grep -q '"bench-install: comma-separated' "$2/build.zig"; then only=("-Dbench=$3"); fi
    (cd "$2" && zig build bench-install -Doptimize=ReleaseFast ${only[@]+"${only[@]}"} --prefix "$out/$1") >"$out/$1.install.log" 2>&1 ||
        { echo "perf-gate: build failed for $1 (log: $out/$1.install.log)" >&2; tail -n 20 "$out/$1.install.log" >&2; return 2; }
}
if [ -n "$self" ]; then
    install_side base "$wt" runtime-bench,compile-bench,perf-gate || exit 2
    cp -R "$out/base" "$out/cur"
else
    install_side base "$wt" runtime-bench,compile-bench &
    base_pid=$!
    install_side cur "$repo" runtime-bench,compile-bench,perf-gate
    cur_rc=$?
    wait "$base_pid" || exit 2
    [ "$cur_rc" -eq 0 ] || exit 2
fi
exe() { if [ -e "$out/$1/bin/$2.exe" ]; then echo "$out/$1/bin/$2.exe"; else echo "$out/$1/bin/$2"; fi; }

bench() { # SIDE DIR TOOL ARGS... (run in DIR: the tools read fixtures and write .zig-cache there)
    local side=$1 dir=$2 tool=$3 bin
    shift 3
    bin=$(exe "$side" "$tool")
    (cd "$dir" && ${pin[@]+"${pin[@]}"} "$bin" "$@") >>"$out/$side.$tool.log" 2>&1 ||
        { echo "perf-gate: $tool failed for $side (log: $out/$side.$tool.log)" >&2; tail -n 20 "$out/$side.$tool.log" >&2; exit 2; }
}

gate_args=()
for r in $(seq 1 "$rounds"); do
    bench base "$wt" runtime-bench --runs "$runs" --levels "$levels" --out "$out/rt_base_$r.json"
    bench cur "$repo" runtime-bench --runs "$runs" --levels "$levels" --out "$out/rt_cur_$r.json"
    gate_args+=(--runtime "$out/rt_base_$r.json:$out/rt_cur_$r.json")
done
bench base "$wt" compile-bench --samples "$samples" --out "$out/ct_base.json"
bench cur "$repo" compile-bench --samples "$samples" --out "$out/ct_cur.json"
gate_args+=(--compile "$out/ct_base.json:$out/ct_cur.json")

gate=$(exe cur perf-gate)
if [ -n "$self" ]; then
    "$gate" --calibrate "${gate_args[@]}" | tee "$out/profile.json"
    exit "${PIPESTATUS[0]}"
fi
judge() { "$gate" --policy "$repo/benchmarks/perf_gate_policy.json" --profile "$profile" "${gate_args[@]}" $report_only $checkpoint 2>&1 | tee "$out/verdict.txt"; return "${PIPESTATUS[0]}"; }
judge
rc=$?
# A machine that slows down between the two sides looks like a slower compiler; runtime rounds are
# interleaved for the same reason. A round without a slowdown would clear it, so no other case needs one.
if grep -Eq '^ +fail +compile-time' "$out/verdict.txt"; then
    echo "perf-gate: compile-time slowdown; confirming with a second round"
    bench base "$wt" compile-bench --samples "$samples" --out "$out/ct_base_2.json"
    bench cur "$repo" compile-bench --samples "$samples" --out "$out/ct_cur_2.json"
    gate_args+=(--compile "$out/ct_base_2.json:$out/ct_cur_2.json")
    judge
    rc=$?
fi
exit "$rc"
