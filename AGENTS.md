# Hadron — AGENTS.md

**Status:** Approved project rules | **Scope:** Entire repository

Hadron is an independent, cross-platform, agent-native compiler infrastructure written in Zig. It consumes HIR (Hadron Intermediate Representation) and exposes the `hadron` CLI and `libhadron` SDK. Its purpose is to serve other programming languages, not to become a source language or an AI-dependent compiler.

## 1. Non-negotiable goals

- Target LLVM `-O2`-class generated-code quality, Cranelift-class fast compilation, and QBE-inspired architectural simplicity. These are measured goals, not existing capabilities. Never sacrifice correctness to meet them.
- Use typed, block-parameter SSA; deterministic compilation; explicit semantics; first-class SIMD; target-aware legalization; and a shared compilation core for AOT, JIT and experimental NFE. Provide a reference interpreter for testing.
- Own native instruction encoding and relocatable object emission from the first native backend. Assembly text is optional output, never a required intermediate. Introduce an internal archive writer/linker in stages; platform linkers and SDKs may be used where necessary until supported internally.
- Provide a stable, versioned C ABI from the interpreter milestone onward. Foreign-language consumers must not need a Zig or Rust toolchain to use prebuilt SDK binaries. Support textual/binary HIR, native builders and embedded execution through the same core.
- Make modern CPU instructions, mathematics, concurrency, GC/ARC integration, GPU compute and later graphics possible without imposing a source language's runtime or memory management model. Implement only the capabilities assigned to the current milestone; do not claim unimplemented targets or features.
- No mandatory LLVM, Cranelift, GCC, Clang, NASM, GAS, Rust, AI service or third-party compiler dependency for Hadron's normal build/runtime, beyond the pinned Zig toolchain for building Hadron itself and documented platform requirements. Keep core dependencies minimal. License: Apache-2.0.

## 2. Read the right contract, not the whole repository

Only four maintained design documents are authorized:

| Document | Authority |
|---|---|
| `AGENTS.md` | Agent workflow, engineering rules and project constraints |
| `HIR.md` | HIR grammar, types, semantics, validation and target-independent contracts |
| `ARCHITECTURE.md` | Internal compiler architecture, native backends, API/ABI and execution engines |
| `ROADMAP.md` | Milestones, dependencies, acceptance criteria, current tasks and progress |

At session start, read this file and the active-task section of `ROADMAP.md`. Then locate only the relevant sections of `HIR.md` or `ARCHITECTURE.md`. Use heading searches, scoped ranges and symbol lookups. Read whole files only when genuinely required for correctness.

The HIR specification governs observable behavior; architecture governs implementation; roadmap governs sequencing. A test, comment, generated graph or existing implementation cannot override a normative contract. Do not resolve contradictory contracts by guessing. Report the conflict and seek a decision if it affects public semantics, ABI, safety or agreed architecture. Minor internal decisions within these constraints are autonomous.

During documentation bootstrap, some companion documents may not exist. Do not invent their contents or start an implementation dependent on an unspecified contract. Complete only an explicitly assigned bootstrap task until its required contracts exist.

Do not create additional design Markdown files, per-task reports, duplicate agent instructions or generated wikis. README, license and legal notices may be added only as distribution necessities; no additional design authority. Machine-readable schemas, tests, fixtures and source comments are encouraged. Keep progress in ROADMAP.md.

## 3. Token-efficient tools: RTK and Graphify

RTK and Graphify are development-only tools, never product, runtime or CI prerequisites. Prefer local execution; do not send repository contents to external analysis services without permission. Never install third-party hooks, overwrite global agent settings, enable telemetry or route model traffic through a proxy without approval.

### RTK (Rust Token Killer)

Official project: https://github.com/rtk-ai/rtk

At setup or when availability is unknown, check `rtk --version`, `rtk gain` and relevant help. If an automatic RTK hook is active, avoid double wrapping. Otherwise prefer supported RTK commands, e.g.:

```sh
rtk git status
rtk git diff -- src/ir/
rtk gain
```

- Use RTK for supported Git, navigation, build and test commands where filtering is safe. Do not assume the installed RTK has a Zig-specific filter; inspect its help/coverage. If unavailable or unsupported, use the original command with narrow output or a local log file.
- For Zig diagnostics, compiler crashes, wrong-code bugs, failing assertions, register allocation, relocations, ABI layout, fuzz reproducers and binary/disassembly inspection, preserve raw evidence. Use the original command or the installed version's documented unfiltered/bypass mode when necessary.
- Never hide a command's failure status with a pipe, `|| true`, filtering or truncation. Capture exit status, retain full logs locally when needed and read only relevant ranges. Do not rerun an expensive command solely to recover output that could have been retained.
- Never filter binary streams or inputs/outputs used as test oracles. `rtk gain` is a tool-reported savings estimate, not a compiler benchmark.

### Graphify (repository navigation)

Official project: https://github.com/Graphify-Labs/graphify

If installed, check its version/help and whether the local graph exists and matches the current source. Bootstrap the graph once using the supported local workflow (e.g. `/graphify .` in an integrated coding agent). Prefer focused queries from the repository root:

```sh
graphify query "Where is HIR dominance verified?" --budget 1000
graphify query "How does native relocation emission connect to the object writer?" --budget 1000
graphify update .
```

- Use scoped graph queries or symbol lookup before broad source searches for architecture questions. If supported, prefer `graphify def`, `graphify callers`, `graphify callees` and `graphify outline` for precise lookups.
- Inspect the actual relevant source and specification before editing. A graph is a navigation cache; inferred or stale edges are not proof of behavior.
- Refresh incrementally after structural changes or branch/pull updates as needed. Do not rebuild or relabel the full graph for every edit. Exclude build/cache directories, binaries, large generated tables, secrets and unrelated artifacts using the installed version's ignore configuration.
- Do not dump `graphify-out/`, full reports or graph JSON into context. Do not commit machine-local graph caches unless explicitly requested. Do not use paid/remote labeling by default.
- If missing, stale or inconclusive, fall back to scoped `rg`, `git grep` and direct file reads. Missing RTK/Graphify is not a blocker for Hadron development; report the fallback briefly.

## 4. Task execution protocol

1. Inspect working-tree status without modifying existing user changes. Locate the requested/active roadmap task and dependencies. If no explicit task is provided, select the first unblocked incomplete task in the current milestone.
2. Use Graphify or scoped search to locate symbols, tests and normative sections. Read enough context to establish invariants; no indiscriminate directory dumps.
3. Implement the smallest complete vertical slice, including negative cases. Reuse existing code. Do not start unrelated milestones, prematurely optimize or rewrite stable modules. Keep public and private interfaces distinct.
4. Format and run focused tests, then applicable integration/regression tests and milestone gates. Inspect exact failures, not just summaries. Fix root causes; preserve pre-existing failures and report them accurately.
5. Review the scoped diff, update the active task's status/evidence in `ROADMAP.md`, and refresh Graphify when structural changes warrant it. Do not mark a task done until its gates pass.
6. Report concisely: completed task; changed modules; tests/commands with outcomes; remaining blockers and next task. Continue without extra confirmation on routine approved work, but do not expand scope or make irreversible decisions without authorization.

## 5. Implementation discipline

- Zig is the sole core implementation language. Pin a stable Zig release at bootstrap and keep build, CI and SDK consistent. Do not silently migrate toolchain versions. Use `zig fmt`; follow existing module conventions. Prefer standard library, explicit allocators, small cohesive modules and clear ownership/lifetime boundaries.
- Prefer dense typed IDs, arena allocation where lifetime permits, compact data layouts and deterministic traversal. Measure before adding complexity. Avoid needless heap churn, global mutable state, hidden allocations, speculative abstractions and unbounded optimization work.
- Use one authoritative machine-readable opcode schema; derive parser/verifier/builder metadata, documentation and tests where appropriate. Semantics still require real implementation and tests. Avoid duplicated handwritten truth tables across backends.
- Maintain a single HIR semantic model and explicit lowering boundaries. Optimizers must preserve memory effects, traps, integer semantics, FP rules, atomics and ABI. No silent fast-math, alias assumptions, invented overflow facts or dropping observable effects. Invalidate analyses after mutations; verify after transformations in test/debug configurations.
- Backend capabilities must be explicit by target/CPU/feature/ABI. Legalize only when equivalent behavior is available; otherwise return a structured unsupported-feature error. Never silently emit incorrect, scalar-in-name-only or unsupported native instructions. Do not use host pointer sizes, endianness or calling conventions as target defaults.
- C ABI uses opaque handles, fixed-width ABI-safe types, version/capability queries, explicit memory ownership, stable error/status reporting and documented thread safety. Keep Zig internals private; no panics or language exceptions crossing FFI. Ensure allocator symmetry and validate public inputs.
- NFE is experimental native fragment composition: explicit inputs/outputs, register/flags clobbers, stack effects, relocations, traps and safe fallback to baseline codegen. Preserve register continuity only when proven legal. No claims of zero compilation cost or superior performance without evidence.
- GPU kernels use explicit execution/memory semantics and separate GPU lowering. Do not silently convert arbitrary CPU programs into GPU kernels. Honor device capabilities and validate target outputs.
- Never ship stubs as implemented features, fake output, TODO-only critical paths, hardcoded benchmark answers, test-specific logic or tests weakened to pass. An unsupported feature must fail clearly. Keep changes bounded and reviewable.

## 6. Correctness, security and reproducibility

Required testing strategy (apply the relevant subset to every change):

- HIR: parser/printer round-trip, positive/negative verifier tests, dominance, block arguments, type/operand checks, deterministic diagnostics.
- Optimizer: differential tests against the reference interpreter for defined behavior; edge cases (overflow, NaN, signed zero, shifts, traps, aliasing, side effects); rewrite proof/validation where supported. Fuzz tests are evidence, not proof of all inputs.
- Native backend: instruction encoding goldens checked against independent references, ABI interoperability, stack alignment, spills, calls, relocations, object-format validation and actual execution on supported hosts. Cross-emission is not equivalent to cross-execution.
- SDK: C compile/link/run smoke tests and independent FFI consumers; check allocation lifetimes, error handling, symbol visibility and ABI changes. Do not require consumer Zig tooling.
- JIT/NFE: same observable behavior as interpreter/AOT; relocation and lifetime tests, W^X, instruction-cache synchronization and platform restrictions. Verified HIR is not automatically safe to execute. Arbitrary native HIR is trusted-input only unless an actual isolation model is enforced; run untrusted tests in isolated workers with resource/time limits.
- GPU: validator checks and device execution against references when available. Report unavailable hardware and tools; never mark device tests passed by inference.

Prefer deterministic seeds, bounded fuzzing and minimized reproducers. Add a regression for each confirmed bug. Never expose secrets in logs or fixtures. Treat external tools, generated IR and inputs as untrusted; validate sizes, indices and integer arithmetic before allocating or accessing memory. Avoid UB, use-after-free and unchecked executable-memory writes.

Use the build targets actually defined in `build.zig`; the intended baseline is `zig build`, `zig build test` and formatting checks. Do not claim missing build targets were executed. If external assemblers, LLVM, platform validators or system linkers are used as test references, keep them outside mandatory core dependencies; document optional coverage.

## 7. Performance and compatibility gates

Measure compile latency, generated-code runtime, memory, binary size and cold startup independently. Record target/CPU/features, optimization level, benchmark input, tool versions, sampling and whether results include parsing, linking or cache hits. Compare equivalent semantics and comparable compilation scope with LLVM/QBE/Cranelift. Never present targets or estimates as measured results.

O0/O1 prioritize build latency, O2 balances compile speed and high code quality, O3 trades more compilation work for runtime gains; Os/Oz target size. Keep optimization budgets bounded. Add representative scalar, branch-heavy, call-heavy, SIMD/math, memory, runtime and GPU workloads as milestones permit. Track NFE startup and steady-state separately. Agent efficiency is tested by token count, first-pass validity, semantic accuracy and repair effort, not by assuming fewer tokens means correctness.

Do not silently break HIR versions, binary serialization or the public ABI. Evolve versions/capability flags deliberately and test compatibility. Preserve deterministic output for identical supported inputs/options, including parallel compilation where possible.

## 8. Repository and completion rules

Keep code under `src/`, public headers under `include/`, tests under `tests/`, fuzzers under `fuzz/`, benchmarks under `benchmarks/`, schemas under `schemas/`, examples under `examples/`, developer scripts under `tools/`. Follow the detailed architecture as it becomes available. Generated artifacts and caches must be reproducible and excluded from normal source control unless required as reviewed fixtures.

A task is **done** only when its implementation is real, relevant contracts hold, applicable tests pass, diagnostics are meaningful, no regressions are known, and ROADMAP.md records concise evidence. Use `BLOCKED`/`PARTIAL` when a mandatory check cannot run or a dependency is missing; report skipped checks explicitly. Never invent results. Avoid new design decisions hidden in source; escalate changes to approved public semantics, ABI, dependency policy, license, scope or execution safety.

Preserve user edits; no destructive Git commands, force pushes, unsolicited commits, deployments or external publication. Do not add new dependencies or globally modify the user's tools without approval. Correctness > compatibility > performance > implementation convenience > token savings.

## Zig Toolchain Policy

- Required Zig version with zvm use : 0.17.1 (exact).
- Pin the toolchain in CI and local builds.
- Set minimum_zig_version in build.zig.zon.
- Reject unsupported Zig versions during builds.
- Never use nightly/master Zig builds.
- Never upgrade Zig without explicit approval.
- Use version-specific Zig documentation.
- Preserve C ABI compatibility with consumers
  built using older Zig versions.


## Mandatory agent tooling: Graphify and RTK

Owner decision: both tools are mandatory for agent work in this repository. They stay development-only, never product, runtime or CI prerequisites. §3's raw-evidence rules still win.

- **Graphify first.** The local, code-only graph lives at `graphify-out/graph.json`. It is gitignored and built by AST, with no LLM or API.
  - Before the first grep, search or source read for a codebase question, run `graphify query "<question>" --budget 1000`, `graphify explain "<symbol>"` or `graphify path "<A>" "<B>"`.
  - Read raw files only at lines the graph or an earlier read located. Put this rule in every subagent prompt that explores code.
- **Keep the graph current.** After structural code changes, run `graphify update .`. Git hooks (post-commit, post-checkout, post-merge, post-rewrite) refresh it automatically.
  - If the graph is missing, run `graphify extract . --code-only && graphify cluster-only . --no-label --no-viz`.
  - Never use paid or remote labeling.
  - A graph is a navigation cache, not proof: inspect the source before editing.
- **RTK always.** The global Claude Code PreToolUse hook (`rtk hook claude`) rewrites supported commands to `rtk …`. Do not add a second project-level RTK hook, which would double-wrap.
  - Use `rtk` explicitly for supported commands the hook does not rewrite.
  - Use `rtk bypass <cmd>` or the raw command only for §3 exceptions: Zig diagnostics, panics, wrong-code evidence, disassembly, binary streams and test oracles.
