#!/usr/bin/env bash
# Links and executes the `zig build xcheck` objects for one host triple against their C oracles.
#
#   tools/xcheck_run.sh [-j N] <xcheck-dir> <triple> [cc...]
#
# Example: tools/xcheck_run.sh zig-out/xcheck x86_64-unknown-linux-gnu cc
#          tools/xcheck_run.sh -j 8 zig-out/xcheck x86_64-pc-windows-msvc zig cc
#
# Each C driver is compiled once at -O0 and once at -O2. The objects of one manifest bundle (same
# CPU and level, no name defined twice) are linked with their drivers into one executable per driver
# level, because process creation and linking, not the checks, dominate the time. The executable
# runs every driver in one process and must report each of them as passed. When a bundle does not
# link, fails or times out, each of its objects is linked and executed alone, so a failure is always
# reported for one object. Bundles run in parallel (`-j`, default: number of CPUs).
#
# Compiled drivers are kept in $XCHECK_CACHE (default ~/.cache/hadron-xcheck; empty: no cache),
# under a hash of the source, the flags, the triple and the compiler version; unused for 14 days
# they are deleted. Objects and results are never cached.
#
# Results are reported in manifest order. CPU profiles the host cannot execute
# are reported as skipped, never as passed. Exits non-zero on any compile/link/run failure or when
# no object was executed. Every executable is killed after `XCHECK_TIMEOUT` seconds (default 300)
# and reported as `TIMEOUT`, so a wrong-code infinite loop fails the run with the object's name
# instead of hanging it. The end of each phase and every bundle that did not pass are written at
# once, so that the log of a run that was stopped from outside shows where it was.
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
    local flag="$1.timeout"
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

# Blocks until fewer than `jobs_max` background jobs run (bash 3.2 has no `wait -n`).
throttle() {
    if [ -n "$has_wait_n" ]; then
        if [ "$running" -ge "$jobs_max" ]; then wait -n; else running=$((running + 1)); fi
        return 0
    fi
    while [ "$(jobs -rp | wc -l)" -ge "$jobs_max" ]; do sleep 0.02; done
}
has_wait_n="" running=0
if [ "${BASH_VERSINFO[0]}" -gt 4 ] || { [ "${BASH_VERSINFO[0]}" -eq 4 ] && [ "${BASH_VERSINFO[1]}" -ge 3 ]; }; then has_wait_n=1; fi

# Selected manifest rows, in order. A manifest without bundle numbers gets one bundle per object.
objs=() drvs=() cpus=() bundles=()
while IFS=$'\t' read -r obj drv obj_triple cpu bundle; do
    [ "$obj_triple" = "$triple" ] || continue
    objs+=("$obj") drvs+=("$drv") cpus+=("$cpu") bundles+=("${bundle:-row${#objs[@]}}")
done < <(tr -d '\r' <"$manifest")

# 1. Compile every driver needed on this host once per opt level (-O0 and -O2) in parallel. Its
# `main` becomes `xc_<driver>`; -Werror=return-type because only a real `main` may omit `return`.
driver_opts=(O0 O2)
driver_flags=(-std=c11 -ffp-contract=off -Werror=return-type)
cache=${XCHECK_CACHE-${HOME:-}/.cache/hadron-xcheck}
hasher=""
if command -v sha256sum >/dev/null 2>&1; then hasher="sha256sum"; elif command -v shasum >/dev/null 2>&1; then hasher="shasum -a 256"; fi
case "$cache" in /*/*) ;; *) cache="" ;; esac
[ -n "$hasher" ] || cache=""
if [ -n "$cache" ] && mkdir -p "$cache" 2>/dev/null; then
    find "$cache" -name '*.drv.o' -type f -mtime +14 -delete 2>/dev/null
    cc_id=$("$@" --version 2>&1)
    if [ -z "$cc_id" ]; then cache=""; fi
else
    cache=""
fi
# Sets $entry. No `$(...)` per object here and below: a subshell costs 20-40 ms in Git Bash.
set_entry() { entry=${1%.c}; entry="xc_${entry//[^A-Za-z0-9_]/_}"; }
compile_driver() { # <driver> <opt> <cc...>
    local drv=$1 dopt=$2 key="" out="$work/$1.$2.o"
    shift 2
    if [ -n "$cache" ]; then
        key=$({ printf '%s\n' "$cc_id" "$*" "$triple" "${driver_flags[*]}" "$dopt" "$drv"; cat "$dir/$drv"; } | $hasher)
        key="$cache/${key%% *}.drv.o"
        if cp "$key" "$out" 2>/dev/null; then
            touch "$key" 2>/dev/null
            : >"$work/$drv.$dopt.ok"
            return
        fi
    fi
    set_entry "$drv"
    if "$@" "${driver_flags[@]}" "-$dopt" "-Dmain=$entry" -c "$dir/$drv" -o "$out" 2>"$work/$drv.$dopt.err"; then
        : >"$work/$drv.$dopt.ok"
        # The rename makes a complete file appear at once for concurrent runs.
        if [ -n "$key" ]; then cp "$out" "$key.$$" 2>/dev/null && mv -f "$key.$$" "$key" 2>/dev/null; fi
    fi
}
: >"$work/drivers"
for i in "${!objs[@]}"; do
    case "$profiles" in
        *" ${cpus[$i]} "*) echo "${drvs[$i]}" >>"$work/drivers" ;;
    esac
done
for drv in $(sort -u "$work/drivers"); do
    for dopt in "${driver_opts[@]}"; do
        throttle
        compile_driver "$drv" "$dopt" "$@" &
    done
done
wait; running=0
echo "drivers compiled after ${SECONDS}s"

# Links rows "$rows" with their -$dopt drivers and a `main` that runs them in order into $bin.
# Trap checks crash a forked child each. Where `core_pattern` is a pipe (Ubuntu, WSL) every crash starts
# a reporting program, also with RLIMIT_CORE 0; a process that is not dumpable starts none.
link_rows() { # <bin> <dopt> <rows> <cc...>
    local bin=$1 dopt=$2 rows=$3 i n=0 decl="" calls=""
    shift 3
    local inputs=()
    for i in $rows; do
        set_entry "${drvs[$i]}"
        decl="$decl extern int $entry(int, char **);"
        calls="$calls rc = $entry(1, argv); if (rc) bad = rc; else ok++; fflush(stdout);"
        inputs+=("$work/${drvs[$i]}.$dopt.o" "$dir/${objs[$i]}")
        n=$((n + 1))
    done
    linked=$n
    printf '#include <stdio.h>\n#ifdef __linux__\n#include <sys/prctl.h>\n#endif\n%s\nint main(int argc, char **argv) { int rc, bad = 0, ok = 0; (void)argc;\n#ifdef __linux__\n prctl(PR_SET_DUMPABLE, 0, 0, 0, 0);\n#endif\n%s\n if (ok == %d) printf("xcheck-bundle-ok %d\\n"); return bad; }\n' \
        "$decl" "$calls" "$n" "$n" >"$bin.c"
    "$@" -std=c11 "$bin.c" "${inputs[@]}" "${libs[@]}" -o "$bin$exe_ext" 2>"$bin.err"
}

# Runs one linked executable; it passes only with status 0 and the line written after every driver.
# Leaves the output in $out and the status in $rc.
run_rows() { # <bin> <count>
    rc=0
    # Into a file: a forked child that outlives the time limit would keep a pipe open forever.
    run_limited "$1$exe_ext" >"$1.log" 2>&1 || rc=$?
    out=$(<"$1.log")
    rm -f "$1.log"
    out=${out//$'\r'/}
    rm -f "$1$exe_ext"
    [ "$rc" -eq 0 ] && [ "${out##*$'\n'}" = "xcheck-bundle-ok $2" ]
}

# One object alone against both drivers; leaves its verdict in res.<i>.
check_single() { # <row> <cc...>
    local i=$1 dopt bin
    shift
    for dopt in "${driver_opts[@]}"; do
        bin="$work/run.$i.$dopt"
        if ! link_rows "$bin" "$dopt" "$i" "$@"; then
            { echo fail; echo "FAIL link ${objs[$i]} (-$dopt driver):"; cat "$bin.err"; } >"$work/res.$i"
            return
        fi
        if ! run_rows "$bin" 1; then
            if [ "$rc" -eq 124 ]; then
                { echo fail; echo "TIMEOUT ${objs[$i]} (-$dopt driver, killed after ${timeout_s}s):"; printf '%s\n' "$out" | tail -n 20; } >"$work/res.$i"
            else
                { echo fail; echo "FAIL ${objs[$i]} (-$dopt driver, exit $rc):"; printf '%s\n' "$out" | tail -n 20; } >"$work/res.$i"
            fi
            return
        fi
    done
    echo pass >"$work/res.$i"
}

# 2. Link and execute every bundle against both -O0 and -O2 drivers, in parallel.
keys=()
rows_of=()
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
    slot=""
    for k in "${!keys[@]}"; do
        if [ "${keys[$k]}" = "${bundles[$i]}" ]; then slot=$k; break; fi
    done
    if [ -z "$slot" ]; then
        slot=${#keys[@]}
        keys+=("${bundles[$i]}")
        rows_of+=("")
    fi
    rows_of[$slot]="${rows_of[$slot]} $i"
done
for k in "${!keys[@]}"; do
    for dopt in "${driver_opts[@]}"; do
        throttle
        (
            rows=${rows_of[$k]}
            bin="$work/bundle.$k.$dopt"
            if link_rows "$bin" "$dopt" "$rows" "$@" && run_rows "$bin" "$linked"; then
                : >"$bin.pass"
            else
                printf 'exit %s\n%s\n' "${rc:-link}" "${out:-}" >"$bin.out"
                read -r first _ <<<"$rows"
                echo "bundle $k (-$dopt drivers) did not pass after ${SECONDS}s: exit ${rc:-link}, $(wc -w <<<"$rows" | tr -d ' ') objects from ${objs[$first]}"
            fi
        ) &
    done
done
wait; running=0
echo "bundles done after ${SECONDS}s"
retry=0
for k in "${!keys[@]}"; do
    if [ -f "$work/bundle.$k.O0.pass" ] && [ -f "$work/bundle.$k.O2.pass" ]; then
        for i in ${rows_of[$k]}; do echo pass >"$work/res.$i"; done
        continue
    fi
    retry=$((retry + 1))
    for i in ${rows_of[$k]}; do
        throttle
        check_single "$i" "$@" &
    done
done
wait; running=0
bundle_note=""
if [ "$retry" -gt 0 ]; then
    bundle_note="$retry of ${#keys[@]} bundles did not pass; their objects were checked one by one"
    # An error that only shows with the objects linked together must not turn into a pass.
    clean=1
    for i in "${!objs[@]}"; do
        verdict=fail
        if [ -f "$work/res.$i" ]; then read -r verdict <"$work/res.$i"; fi
        if [ "$verdict" = fail ]; then clean=0; fi
    done
    if [ "$clean" -eq 1 ]; then
        for k in "${!keys[@]}"; do
            for dopt in "${driver_opts[@]}"; do
                if [ ! -f "$work/bundle.$k.$dopt.pass" ]; then bundle_fail="$k.$dopt"; fi
            done
        done
    fi
fi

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
    read -r verdict <"$work/res.$i"
    case "$verdict" in
        pass) pass=$((pass + 1)) ;;
        skip) skip=$((skip + 1)); tail -n +2 "$work/res.$i" ;;
        *) fail=$((fail + 1)); tail -n +2 "$work/res.$i" ;;
    esac
done

if [ -n "$bundle_note" ]; then echo "$bundle_note"; fi
if [ -n "${bundle_fail:-}" ]; then
    fail=$((fail + 1))
    echo "FAIL bundle $bundle_fail: every object passes alone, but not linked together:"
    tail -n 20 "$work/bundle.$bundle_fail.err" "$work/bundle.$bundle_fail.out" 2>/dev/null
fi
echo "xcheck $triple: pass=$pass fail=$fail skip=$skip"
[ "$fail" -eq 0 ] && [ "$pass" -gt 0 ]
