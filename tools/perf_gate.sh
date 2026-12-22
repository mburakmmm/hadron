#!/usr/bin/env bash
# M05P/P5.2 performance regression gate, end to end (development and CI tool).
#
#   tools/perf_gate.sh [-p PROFILE] [-l LEVELS] [-r ROUNDS] [-n RUNS] [-s SAMPLES] [-o OUTDIR] [-R] BASE_REF
#
# Builds BASE_REF (normally the previous commit, `HEAD~1`, or a PR's merge base) in a temporary
# detached git worktree and the current working tree, both ReleaseFast; runs `bench-runtime`
# ROUNDS times per side, interleaved base/current (default 2 rounds, levels o2,o3, 5 runs), and
# `bench-compile` once per side (7 samples); then `perf-gate` with benchmarks/perf_gate_policy.json
# and PROFILE (default `apple-m4`; CI uses `ci`; profiles are per host class). -R reports without failing. Exit: 0 pass, 1 regression,
# 2 setup error. Reports stay in OUTDIR (default: a fresh temporary directory, printed). Runtime
# benchmarking needs a macOS or Linux host; BASE_REF must already contain the bench tools (M05P).
# The worktree is created and removed by this script only; the working tree is never modified.
set -uo pipefail

profile=apple-m4
levels=o2,o3
rounds=2
runs=5
samples=7
out=""
report_only=""
while getopts "p:l:r:n:s:o:R" opt; do
    case "$opt" in
        p) profile=$OPTARG ;;
        l) levels=$OPTARG ;;
        r) rounds=$OPTARG ;;
        n) runs=$OPTARG ;;
        s) samples=$OPTARG ;;
        o) out=$OPTARG ;;
        R) report_only=--report-only ;;
        *) echo "usage: $0 [-p PROFILE] [-l LEVELS] [-r ROUNDS] [-n RUNS] [-s SAMPLES] [-o OUTDIR] [-R] BASE_REF" >&2; exit 2 ;;
    esac
done
shift $((OPTIND - 1))
[ $# -eq 1 ] || { echo "usage: $0 [options] BASE_REF" >&2; exit 2; }
for v in "$rounds" "$runs" "$samples"; do
    case "$v" in '' | *[!0-9]* | 0) echo "rounds/runs/samples must be positive integers" >&2; exit 2 ;; esac
done

repo=$(git rev-parse --show-toplevel) || exit 2
base_sha=$(git -C "$repo" rev-parse --verify --quiet "$1^{commit}") || { echo "unknown BASE_REF: $1" >&2; exit 2; }
[ -n "$out" ] || out=$(mktemp -d "${TMPDIR:-/tmp}/perf-gate.XXXXXX")
mkdir -p "$out" || exit 2
out=$(cd "$out" && pwd)
wt=$(mktemp -d "${TMPDIR:-/tmp}/perf-gate-base.XXXXXX")
rmdir "$wt"
cleanup() {
    git -C "$repo" worktree remove --force "$wt" >/dev/null 2>&1
    git -C "$repo" worktree prune >/dev/null 2>&1
}
trap cleanup EXIT
git -C "$repo" worktree add --detach --quiet "$wt" "$base_sha" || { echo "cannot create base worktree" >&2; exit 2; }
echo "perf-gate: base $base_sha, current $(git -C "$repo" rev-parse --short HEAD)$(git -C "$repo" diff --quiet HEAD -- && echo '' || echo ' + working-tree changes'); reports in $out"

bench() { # SIDE DIR STEP ARGS...
    local side=$1 dir=$2 step=$3
    shift 3
    (cd "$dir" && zig build "$step" -Doptimize=ReleaseFast -- "$@") >"$out/$side.$step.log" 2>&1 ||
        { echo "perf-gate: $step failed for $side (log: $out/$side.$step.log)" >&2; tail -n 20 "$out/$side.$step.log" >&2; exit 2; }
}

gate_args=()
for r in $(seq 1 "$rounds"); do
    bench base "$wt" bench-runtime --runs "$runs" --levels "$levels" --out "$out/rt_base_$r.json"
    bench cur "$repo" bench-runtime --runs "$runs" --levels "$levels" --out "$out/rt_cur_$r.json"
    gate_args+=(--runtime "$out/rt_base_$r.json:$out/rt_cur_$r.json")
done
bench base "$wt" bench-compile --samples "$samples" --out "$out/ct_base.json"
bench cur "$repo" bench-compile --samples "$samples" --out "$out/ct_cur.json"
gate_args+=(--compile "$out/ct_base.json:$out/ct_cur.json")

# `zig run` keeps perf-gate's own exit status (0/1/2); a `zig build` step would map both 1 and 2 to 1.
(cd "$repo" && zig run benchmarks/perf_gate.zig -- --policy "$repo/benchmarks/perf_gate_policy.json" --profile "$profile" "${gate_args[@]}" $report_only) 2>&1 | tee "$out/verdict.txt"
exit "${PIPESTATUS[0]}"
