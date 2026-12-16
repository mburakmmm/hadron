# Hadron — Development Roadmap

**Status:** Approved direction; implementation baseline unverified. **Scope:** sequencing, acceptance gates and progress only. **License:** Apache-2.0.

Authority: `AGENTS.md` governs work; `HIR.md` governs semantics; `ARCHITECTURE.md` governs implementation/API design. This roadmap does not override those contracts. All milestones below are planned, not claims of implemented features. Version numbers are proposed release gates, not dates or commitments.

## 0. Active task and handoff (read this first)

| Field | State |
|---|---|
| Current milestone | M05 — Vector engine, mathematics and concurrency (0.5) — exit gate passed, commit pending user approval |
| Active task | M05 exit gate (all V01–V06 rows DONE) |
| Status | DONE — see M05-EXIT in §7 |
| Dependencies | M01–M04 DONE; V01–V06 DONE |
| Verified implementation | M01–M04 complete (`o0`/`o1`/`o2-scalar`), plus V01–V05: fixed vectors/interpreter/legalizer, NEON + SSE2/AVX/AVX2/FMA backends, i128/f16/bf16/FMA math, atomics, and SLP + loop vectorizer (`src/opt/{vec_analysis,loop_vectorize,slp_vectorize,vectorize}.zig`, `VectorCostModel` in `src/target/cost.zig`), and V06 full `o0`/`o1`/`o2`/`o3`/`os`/`oz` pipelines (`src/opt/pipeline.zig` `LevelPolicy`) in CLI, C ABI and `schemas/capabilities.json`; auto-vectorization width capped at 128 bits (AVX2 256-bit auto-vectorization explicitly unsupported) |
| Last passing checks | `zig build fmt`, `zig build fmt-check`, `zig build`, `zig build test --summary all` (19/19 steps, 135/135 tests); `zig build xcheck` objects executed on aarch64-macos, aarch64-linux, x86_64-linux, x86_64-windows; `zig build bench-vec`/`bench-native -Doptimize=ReleaseFast` |
| Blockers | None (M05 commit waits for user approval) |
| Next task | Pending M05 commit (user approval), then M06/R01 |

**First session:** inspect working tree and existing files; do not overwrite user work. Check installed stable Zig, RTK and Graphify using local version/help; pin exact Zig version in build/CI, without global installation or unapproved migration. Use AGENTS.md workflow and scoped reads. If code already exists, reconcile task states against actual tests instead of rebuilding it. No work on later milestones until prerequisites pass; approved independent tasks may be selected explicitly. Maintain this table in place; do not append session diaries.

## 1. Execution and status rules

- Tasks are ordered by dependencies, not by desirability. First unblocked TODO in active milestone is default; a task may be split into smaller code changes without adding design documents. One complete vertical slice at a time.
- Status vocabulary: `TODO`, `IN_PROGRESS`, `PARTIAL`, `BLOCKED`, `DONE`. DONE requires actual implementation, relevant contract and mandatory tests passed. A blocked mandatory hardware/tool check is not a pass. Unsupported capability with correct rejection is not implemented capability.
- Update the task status in its row and record compact evidence in §7. Mark milestone complete only when all required tasks and exit gate pass. External optional tools may be skipped with explicit coverage notes; mandatory independent validation can use equivalent approved tooling.
- Use RTK for supported safe output filtering, Graphify for focused navigation; raw diagnostics, binary oracles and actual benchmark data are never filtered. See AGENTS §3. Neither tool is a product or CI dependency.
- At every milestone maintain reproducible format/build/test commands, deterministic seeds, minimized regressions, explicit feature flags and a truthful capability manifest. Do not introduce placeholder public features or broad dependency additions. No new design Markdown files.
- Avoid unstable public ABI promises: versioned C ABI starts in M01; additive evolution and compatibility checks start immediately; explicitly experimental interfaces remain negotiated until stabilized. HIR format versions and extension IDs are likewise explicit.

## 2. Milestone dependency map

| ID / release | Deliverable | Requires |
|---|---|---|
| M01 / 0.1 | HIR scalar foundation, interpreter, C ABI | — |
| M02 / 0.2 | ARM64 macOS direct Mach-O objects + execution | M01 |
| M03 / 0.3 | P0 x86-64 Linux/Windows, ARM64 Linux; cross-emission | M02 |
| M04 / 0.4 | Fast O1 and advanced scalar optimization | M03 |
| M05 / 0.5 | SIMD, mathematics, atomics, O2 | M04 |
| M06 / 0.6 | Runtime integration, JIT, universal SDK | M05 |
| M07 / 0.7 | Experimental NFE | M06 |
| M08 / 0.8 | SPIR-V compute and GPU reflection | M05; scheduled after M07 |
| M09 / 0.9 | Ecosystem, agent tools, portability and release candidate | M06–M08 |
| M10 / 1.0 | Stable CPU/SDK production release | M09 |
| L-series | Internal linking and archives, independently gated | M02 onward |
| X-series | Additional targets and advanced extensions | Relevant stable foundations |

L-series may progress alongside CPU work only if assigned explicitly; L01 and L02 are required before 1.0 (limited internal static linking, not full system linker replacement). NFE and GPU are separately versioned experimental capabilities at 1.0 unless their own maturity gates pass. Never delay useful AOT object emission until a full linker or GPU stack exists.

## 3. Implementation tasks and exit gates

### M01 — HIR foundation / 0.1
**Read:** HIR §§1–7, 9, 11–13 (implemented subset); Architecture §§1–5, 11–12, 16–17.

| ID | Work and acceptance evidence | Status |
|---|---|---|
| F01 | Pin stable Zig; bootstrap build.zig/build.zig.zon, module layout, CLI/SDK build and CI smoke test; format and test targets. Confirm offline core build with documented toolchain. | DONE |
| F02 | Dense typed IDs, arenas, context/module/function/block/value ownership, type interning, revisions and resource limits; failure cleanup tests. | DONE |
| F03 | Authoritative machine-readable opcode schema for enabled subset; derive metadata; canonical parser/printer, source spans, version/capability checks and bounded input. Round-trip and malformed-input tests. | DONE |
| F04 | SSA verifier: types, symbol/signature resolution, dominance, CFG/block arguments, terminators, legal unreachable/irreducible blocks; deterministic structured errors. | DONE |
| F05 | Reference interpreter: scalar ints through i64, bool, f32/f64, control flow, explicit conversions, checked/trapping arithmetic and exact HIR FP rules. Boundary tests before claiming each operation. | DONE |
| F06 | Target layouts, globals, pointer provenance and memory semantics, calls, effects and explicit host imports; initialized-byte and lifetime/trap tests, step/stack limits. | DONE |
| F07 | Versioned public C header and library: context, target, module, parse/builder, verify, interpreter result, diagnostics, ownership and disposal; static/shared builds; C consumer tests. | DONE |
| F08 | CLI verify/run/format/schema/target-info for enabled capabilities; diagnostic JSON, minimal fixtures and parser/verifier/interpreter fuzz harnesses. | DONE |

**Exit:** canonical round-trip and negative cases pass; independently calculated scalar/memory fixtures cover enabled operations; C client can parse, verify and run without Zig-specific API types. No native code advertised. External execution remains trust-boundary controlled. First benchmark harness records interpreter and parse/verify costs, not fabricated native comparisons.

### M02 — First native vertical slice / 0.2
**Read:** HIR §§3–9, 11, 13; Architecture §§4, 6–11, 17.

| ID | Work and acceptance evidence | Status |
|---|---|---|
| N01 | Immutable target resolution, ARM64 Apple ABI/layout and feature/legalization tables; MIR, explicit operands/constraints, block-parameter parallel copy lowering. | DONE |
| N02 | Declarative AArch64 selector and own machine-code encoder; scalar integer/FP/control/memory subset; independent instruction-byte goldens. | DONE |
| N03 | Fast linear-scan allocation, spills/reloads, parallel-copy cycles, frame layout, calls, callee-save and stack alignment; pressure fixtures. | DONE |
| N04 | Direct Mach-O relocatable object writer: text/data/zerofill, symbols, strings, required relocations, checked fixups and overflow rejection. Assembly listing optional. | DONE |
| N05 | Complete M01 scalar lowering on ARM64 macOS, including exact FP/trap handling or equivalent documented helpers; native differential fixtures, C calls both directions, multi-object linking with system linker. | DONE |
| N06 | C ABI emit-object and CLI build --emit=obj; prove object-only emission invokes neither assembler nor linker. Explicit platform link adapter; record dependencies and unsupported features. | DONE |

**Exit:** real independently inspected Mach-O objects link and execute on Apple Silicon; interpreter/AOT agree on enabled defined inputs; C interop and relocation stress pass. Cross-emission alone is insufficient. Use actual host/CI runner, not assumed hardware availability. O0 is honest baseline; do not publish complete O2 support.

### M03 — P0 portability / 0.3
**Read:** Architecture §§4, 7–11, 16–17; HIR layout/call contracts.

| ID | Work and acceptance evidence | Status |
|---|---|---|
| P01 | ARM64 Linux AAPCS64 and ELF64 writer with required sections, symbols and relocations; independent inspection and execution. | DONE |
| P02 | x86-64 encoder/selector, register/flag constraints, SysV ABI and ELF64 relocation support; execute scalar corpus on Linux x86-64. | DONE |
| P03 | Win64 ABI, shadow space, stack rules, COFF relocatable objects; Windows x86-64 C interop and native execution. | DONE |
| P04 | Host/target independence, explicit target triples/sysroots/SDKs; cross-object emission matrix, deterministic bytes, unsupported features/invalid CPU flag rejection. | DONE |
| P05 | Extend baseline PIC, global/external calls, data/relocation tests and SDK packages as applicable; record capabilities by target and engine. | DONE |

**Exit:** all four P0 combinations pass object inspection, native execution and C interop; at least two host architectures demonstrate cross-emission without host layout contamination. Separate supported, emitted-only and untested statuses. Platform linkers allowed explicitly.

### M04 — Optimizer / 0.4
**Read:** HIR §§5–8, 11, 13; Architecture §5, §§8, 16–17.

| ID | Work and acceptance evidence | Status |
|---|---|---|
| O01 | Revision-aware analysis manager, use-def, CFG/dominance, effect/trap/nontermination tracking and deterministic work budgets. | DONE |
| O02 | Exact folding, SCCP, CFG simplification, DCE, local CSE/GVN and scalar peepholes; O1 pipeline, per-pass differential fixtures. | DONE |
| O03 | Known bits/range/alias and escape analysis; Memory SSA, forwarding/DSE with conservative external/atomic/volatile handling. | DONE |
| O04 | Costed inlining, call graph/SCC effects, LICM, induction simplification and bounded loop transforms; irreducible CFG safe fallback. | DONE |
| O05 | Bounded e-graph for proven pure rewrites, deterministic extraction, checked rewrite corpus; optional solver validation, no mandatory solver dependency. | DONE |
| O06 | Improved interval splitting/backtracking allocation, target costs, machine combines, pass metrics and optimization remarks; scalar O2 subset explicitly labeled. | DONE |

**Exit:** O1 complete for enabled scalar subset; no known wrong-code; optimization budgets and analysis invalidation tested. All enabled transforms differential-tested; proof or precondition coverage recorded for rewrite families. Establish comparable Cranelift/QBE/LLVM baselines (§5). O2 not complete until M05.

### M05 — Vector engine, mathematics and concurrency / 0.5
**Read:** HIR §§3, 5, 7–9, 13; Architecture §§4–9, 17.

| ID | Work and acceptance evidence | Status |
|---|---|---|
| V01 | Fixed vector types, mask/shuffle/reduction/memory/conversion semantics and reference execution; odd-width split/scalar fallback and lane-boundary tests. | DONE |
| V02 | ARM64 NEON and x86-64 SSE2, feature-gated AVX/AVX2/FMA; ABI and CPU/OS feature validation; independent encoding/native vector tests. | DONE |
| V03 | i128, f16/bf16 and supported f64 math/legalization; bit ops, FMA and math intrinsics/helpers with explicit numerical contracts and dependency reporting. Reject reserved or unsupported precision/ops. | DONE |
| V04 | Atomic load/store/RMW/CAS/fences and supported orderings/scopes, target lowering and concurrent litmus tests; unsupported widths/scopes rejected. | DONE |
| V05 | SLP and loop vectorizer, dependence checks, cost models, tails, alias guards where legal and strict FP preservation; scalar/native differential tests. | DONE |
| V06 | Full O2 pipeline for implemented scope; O3/Os/Oz budget and cost policies, target-specific performance suite and capability listing. | DONE |

**Exit:** native NEON and SSE2 on applicable P0 hosts, AVX2 where hardware/OS supports it; actual vectors generated and correctness checked, not just scalar fallback. Representative math, physics-like kernels and atomics pass. Unsupported advanced features remain explicit. O2 performance measured against LLVM, with strict FP/NaN differences disclosed. **Status: passed (M05-EXIT, §7).**

### M06 — Runtime integration, JIT and SDK / 0.6
**Read:** HIR §§7, 9, 11–12; Architecture §§9, 11–13, 16.

| ID | Work and acceptance evidence | Status |
|---|---|---|
| R01 | ABI completion for supported C scalar/aggregate/vector/indirect calls, varargs where specified, custom internal convention, tail-call legality; C round-trip fixtures. | TODO |
| R02 | TLS, PIC/shared-library interoperability, unwind/debug metadata for advertised P0 capabilities; stack maps, explicit safepoints and GC relocation/update contracts; ARC/GC mock-runtime integration. | TODO |
| R03 | JIT memory service: checked relocations, symbol resolution, W^X, cache synchronization, publication/reclamation and platform permission diagnostics. | TODO |
| R04 | Native JIT API, callable function handles, lifetime/quiescence and error paths; differential against interpreter/AOT on actual supported hosts. | TODO |
| R05 | Stable-version core C API manifest, bulk builders, allocator/callback ownership, cancellation and independent contexts/thread rules; failure-path ABI tests. | TODO |
| R06 | Prebuilt host SDKs, header/static/shared binaries, C/C++, Zig, Rust, Go and Python smoke examples; build/run consumers without Zig installed, with their own required toolchains only. | TODO |

**Exit:** production-oriented runtime metadata tested with actual consumers, JIT on advertised OS/CPU combinations, negative W^X/lifecycle tests, cross-language SDK interop. AOT support does not imply executable-memory permission; iOS or restricted environments are not promised JIT/NFE support. No mandatory language-specific wrapper runtime.

### M07 — Native Fragment Execution / 0.7 (experimental)
**Read:** HIR §11; Architecture §§7–8, 13–14, 17.

| ID | Work and acceptance evidence | Status |
|---|---|---|
| E01 | Fragment descriptors and native template generation from shared encoder; live-ins/outs, registers/clobbers, stack, traps, fixups, ABI/features and versioned metadata. | TODO |
| E02 | Deterministic bounded planner/composer, direct chaining, relocation and executable publication via JIT service; whole-function baseline fallback with explicit reasons. | TODO |
| E03 | Register continuity and bridge/copy resolution across CFG and calls; metadata and machine-state checks, spill and register-cycle regressions. | TODO |
| E04 | Bounded semantic fusion with validated preconditions, strict FP/effect preservation, differential and adversarial fixtures. | TODO |
| E05 | Relocatable plan cache, invalidation, telemetry counters, cold/warm benchmarks vs baseline JIT, interpreter, AOT and copy-and-patch where comparable. | TODO |
| E06 | Opt-in CLI/API, at least ARM64 macOS and x86-64 Linux evaluated where permitted; report fragment coverage, fallback rates and unsupported engines independently. | TODO |

**Exit:** actual native fragments execute, not a renamed JIT. All enabled operations and fallback agree with reference semantics; lifecycle, stack and fixup tests pass. Publish measured costs and fallback rates even if slower. Experimental status persists if §5 performance goals are missed. No claim of novelty or universal speed advantage without evidence.

### M08 — GPU compute / 0.8 (experimental)
**Read:** HIR §10; Architecture §§4, 15, 17.

| ID | Work and acceptance evidence | Status |
|---|---|---|
| G01 | Explicit kernel/device domain, GIR, address spaces, resource layout, invocation IDs, uniformity and barrier checks; reject CPU-only or unsupported operations. | TODO |
| G02 | Structured control lowering and direct SPIR-V binary emission for selected Vulkan environment; independent validation, deterministic IDs and capability negotiation. | TODO |
| G03 | Reflection metadata and host adapter example: bindings, workgroup sizes, buffer layout and synchronization; no driver required for emission. | TODO |
| G04 | Actual device tests: vector arithmetic, reductions, memory and barrier/atomic cases within negotiated scope; compare independent CPU references and record device/driver. | TODO |
| G05 | CLI/API GPU emit/reflection, malformed kernel diagnostics, feature/limit checks; no unsupported strict FP/trap behavior silently relaxed. | TODO |

**Exit:** validated SPIR-V compute binaries and reference-checked execution on at least one supported device; other devices remain untested until run. GPU graphics, MSL/PTX/WGSL and vendor machine code are X-series extensions. Drivers and platform shader toolchains may remain required for execution or final device compilation.

### M09 — Ecosystem and agent-native toolchain / 0.9
**Read:** HIR §12; Architecture §§11–12, 16–17.

| ID | Work and acceptance evidence | Status |
|---|---|---|
| A01 | Versioned binary HIR serialization, bounded decoder, deterministic canonical bytes, compatibility/unknown version tests and fuzzing. | TODO |
| A02 | Complete machine-readable schema, grammar, diagnostic codes, scoped inspect/explain, transactional structural patch and rollback; stable identifiers within declared revision scope. | TODO |
| A03 | Compare/reduce/benchmark tools: bounded differential checks and explicit proof scope; minimized regressions. No claim that testing arbitrary programs proves equivalence. | TODO |
| A04 | Bounded parallel compilation, deterministic merge, content-addressed cache and dependency invalidation; cold/warm/serial comparisons, corruption/cancellation tests. | TODO |
| A05 | End-to-end small frontend through C API plus textual CLI frontend; demonstrate independent language integration. Test Nox/Flint/Onyx adapters if their repositories and compatible versions are available; record actual coverage. | TODO |
| A06 | Agent benchmark: identical programming tasks, pinned model/tokenizer/prompt budgets, first-pass verification, semantic tests, repair turns/tokens and latency. Compare with LLVM IR where semantics match. | TODO |

**Exit:** all supported ingestion paths use same HIR core, patch errors roll back, clean consumer SDK integration works, repeatability verified across cache/thread settings. External project migration is not a precondition for compiler stability; lack of access is reported, not guessed as compatibility.

### M10 — Production CPU release / 1.0

| ID | Work and acceptance evidence | Status |
|---|---|---|
| S01 | Full P0 capability matrix by host, target, ABI, engine, optimization and feature; CI regression on actual P0 execution hosts and cross-object combinations. | TODO |
| S02 | Freeze documented HIR/core ABI version; compatibility fixtures, public header and export manifest; release packages, checksums, Apache-2.0 notices and dependency inventory. | TODO |
| S03 | Sustained fuzz/differential, security and resource-limit campaign; resolve every known release-blocking miscompile, crash, memory corruption and ABI incompatibility. | TODO |
| S04 | Run pinned performance suite (§5), investigate regressions, publish per-case results, coverage and exceptions. Meet CPU release thresholds or obtain explicit revised scope/approval. | TODO |
| S05 | Verify L01/L02 and minimal distribution examples, offline core build, installed SDK consumers, reproducible output and clean capability errors. | TODO |

**Exit:** all mandatory CPU, API, compatibility, security and measurement gates pass; no unresolved release-blocking defects. P0 baseline and O2 scope explicit. NFE/GPU experimental by default; their functionality gates must pass as scheduled, but speed/maturity claims remain independently gated. Do not imply full LLVM feature parity, full system-linker parity or full runtime portability.

## 4. Independent tracks

| ID | Dependency | Deliverable and gate | Status |
|---|---|---|---|
| L01 | M02 | Own deterministic archive reader/writer, symbol indexes and malformed archive tests for advertised formats. | TODO |
| L02 | M03, L01 | Own constrained ELF64 static linker on at least x86-64 Linux; sections, symbols, archive extraction, relocation overflow checks, freestanding executable with explicit entry; independent inspection/execution. | TODO |
| L03 | L02 | Extend internal static linking to other P0 formats/targets with their own gates; no blanket cross-platform claim. | TODO |
| L04 | L03 (per target) | Dynamic/shared linking, loader metadata, TLS/imports/exports/weak rules and platform signing/deployment needs; system link adapter remains explicit fallback. | TODO |
| X01 | M03, M06 | Windows ARM64, Intel macOS, Android/iOS ARM64 AOT with real SDK/ABI/deployment tests. | TODO |
| X02 | M05 | AVX-512, SVE/SVE2, RVV, AMX/SME, FP128, quantized/matrix features; specify reserved semantics before enabling and test each target/OS feature. | TODO |
| X03 | M03 | RISC-V64, Wasm, BSD and bare-metal as distinct backends/ABIs; target-specific object or module validation and execution. | TODO |
| X04 | M08 | MSL/PTX/WGSL; GPU graphics, texture/sampler, subgroups, cooperative matrices and later ray/mesh shader extensions. Each needs domain, environment and device gates. | TODO |
| X05 | M04, M09 | Broader translation validation, optional SMT development oracle, agent-proposed rewrite verification, profile-guided/LTO research with explicit inputs and deterministic budgets. | TODO |

X-series are not 1.0 CPU release prerequisites. Internal linking expands independently; platform SDK, runtime, loader or driver requirements are not violations of the no-mandatory-external-compiler policy. Never enable an extension based only on schema/parser support.

## 5. Benchmark and release thresholds

These numbers are proposed engineering targets operationalizing the approved vision, not existing measurements. Runtime and compile throughput ratios are reference time divided by Hadron time (higher is better). Compare equivalent defined behavior, target, CPU flags, ABI, optimization scope and output kind. Use pinned releases, inputs and harness versions. If strict HIR FP/trap semantics cannot be matched by a reference, report separately; do not count incompatible cases as wins or silently drop failures.

| Metric | Proposed 1.0 CPU target / gate |
|---|---|
| O1 cold backend compile throughput vs Cranelift | geometric mean ≥ 1.00× |
| O2 cold backend compile throughput vs Cranelift | ≥ 0.70× |
| O2 cold backend compile throughput vs LLVM -O2 | ≥ 3.00× |
| O2 native runtime throughput vs LLVM -O2 | ≥ 0.90× overall, ≥ 0.80× within each primary workload group |
| O3 native runtime throughput vs LLVM -O2 | ≥ 0.95× aspirational; disclose cost and regressions |
| Explicit SIMD/math kernels O2 vs LLVM -O2 | ≥ 0.90× on common supported vector features, strict-equivalent scope |
| Os/Oz | report code bytes, compile time and runtime; no blanket size advantage claim |
| Memory / code size | report peak RSS and section/object bytes; establish baselines at M02–M05 |
| NFE cold time-to-first-result vs baseline JIT | aspirational ≥ 1.25× throughput on small eligible kernels |
| NFE steady state vs baseline JIT | aspirational ≥ 0.90× throughput; separately report fallback/bridge costs |
| Agent suite | target ≥ 20% fewer output tokens than LLVM IR on paired tasks, with semantic accuracy and first-pass validity no lower; experimental comparison, not CPU release blocker |

First four CPU rows and explicit SIMD row are proposed numeric release gates; missed gates require documented investigation and explicit approval to revise claims or scope, not benchmark manipulation. O3, NFE and agent thresholds are research goals. Report tail cases (including any >2× runtime regression), workload group and platform breakdown; aggregates never hide a broken case. QBE is an additional comparator on supported scalar workloads, not a mandatory SIMD/GPU baseline.

**Measurement protocol:** use at least 5 representative cases per primary group (scalar/bitwise, control/branches, calls, memory, loops, FP/SIMD), plus separately labeled compile-heavy generated functions and runtime/atomic cases. Commit reproducible HIR and semantically equivalent reference input/generator; include real application-like kernels (matrix/physics, array transforms, parser-like loops). Freeze suite membership before final measurements, retain unsuccessful cases and publish exclusion reasons. Warm execution: ≥ 10 timed repetitions or calibrated repeated batches; cold compile/startup: ≥ 10 independent samples; record median, dispersion, hardware, OS, toolchain, target flags, CPU frequency/power context, thread count, caches and exact commands. Consume outputs to prevent dead-code elimination. Compare backend-to-backend from prepared equivalent IR where possible; separately report parse/verify, optimize, lower/allocate, encode, object/link and whole frontend timings. Do not compare cached Hadron to cold references. Agent benchmark uses paired tasks and fixed seeds/settings where supported, counting input/output tokens separately and assessing execution tests; disclose model nondeterminism and tokenizer differences.

**Correctness/compatibility gates (every release):** all applicable mandatory deterministic fixtures pass; zero known wrong-code or unresolved critical/high release-blocking defects in advertised scope. Native differential tests cover traps and defined behavior, not arbitrary undefined host memory use. Run at least 1,000 seeded generated cases per changed implemented semantic family at milestone exit where generator applies; 1.0 adds ≥ 100,000 cumulative generated cases across supported families and ≥ 60 minutes per core fuzz target (parser, binary decoder if enabled, verifier, encoder/relocations, enabled linker reader and API sequences), with seeds/corpus, platform and actual counts logged. These are minimum evidence budgets, not proof. Add minimized regression for each confirmed failure. Independent encoding, ABI and format validation plus real execution are mandatory where capability is advertised. Use isolation, resource limits and trusted native fixtures; fuzz untrusted inputs without unrestricted native execution.

## 6. CI, target and feature evidence

Keep a machine-readable capability manifest under the existing schema/tooling structure; roadmap records compact milestone evidence only. Required P0 execution matrix: ARM64 macOS, ARM64 Linux, x86-64 Linux, x86-64 Windows. AOT object, external linking, internal linking, SIMD, runtime metadata, JIT and NFE have separate states (`unsupported`, `implemented_unverified`, `verified`); distinguish CPU baseline vs feature-specific hardware and actual host vs target. Cross-emission/format inspection never counts as target execution. GPU rows additionally specify environment/device/driver. No hardware inferred from a marketing name.

Bootstrap expected build targets `zig build` and `zig build test`; introduce focused checks, fuzz/benchmark targets and SDK smoke scripts only when implemented. Actual command names follow build.zig. Run format checks and focused tests every task; core regression at milestone exit; native/ABI checks on appropriate runners. External reference compilers, validators and SDKs can be installed in designated CI/test environments, never mandatory core/runtime dependencies. Keep full logs/results as local or CI artifacts, not duplicated Markdown. Build/SDK must not depend on RTK, Graphify, network services or model providers. Do not promise unavailable runners or pass missing evidence.

## 7. Compact evidence ledger (maintain in place)

Use one short row per completed/blocked task, replace stale entries when rerun. Record command or artifact path, actual result, target and commit/revision as available. Full logs and benchmark tables belong in test artifacts (JSON/CSV), not this file. Keep only concise handoff and significant gate history; no per-session reports or extra MD files.

| Task | State | Evidence / blocker | Revision / target |
|---|---|---|---|
| F01 | DONE | `zig build fmt-check`, `zig build`, `zig build test` (15/15 steps, 6/6 tests: Zig unit + static/shared C11 smoke), CLI `--version`/`--help`/`--unknown`, Zig 0.16.0 rejected, standalone `cc` static+shared smoke passed; `.github/workflows/ci.yml` added (remote CI not run) | zig 0.17.1 / aarch64-macos |
| F02 | DONE | `zig build fmt-check`, `zig build`, `zig build test --summary all` (15/15 steps, 20/20 tests: dense IDs, limits, `StringInterner`, `Context` busy guard, `TypePool` dedup/limits, `Module`/`Function` ownership, `checkAllAllocationFailures` OOM cleanup) | zig 0.17.1 / aarch64-macos |
| F03 | DONE | `zig build fmt-check`, `zig build`, `zig build test --summary all` (17/17 steps, 28/28 tests: `gen_opcodes` build-time generation from `schemas/hir_opcodes.json`, `DiagnosticBag`, canonical `parse->print->parse->print` round-trips, malformed/version/capability/limit rejections, OOM cleanup) | zig 0.17.1 / aarch64-macos |
| F04 | DONE | `zig build fmt-check`, `zig build`, `zig build test --summary all` (17/17 steps, 31/31 tests: module symbol/global validation, RPO + Cooper-Harvey-Kennedy idom, irreducible CFG, unreachable flag, dominance/edge/type/literal/switch diagnostics, OOM cleanup) | zig 0.17.1 / aarch64-macos |
| F05 | DONE | `zig build fmt-check`, `zig build`, `zig build test --summary all` (17/17 steps, 35/35 tests: i8..i64 wrapping/checked/trapping/saturating, div/rem traps, shifts/rotates/bitops, exact FP NaN/signed-zero/roundeven/FMA, conversions, parallel edge swap, step limit) | zig 0.17.1 / aarch64-macos |
| F06 | DONE | `zig build fmt-check`, `zig build`, `zig build test --summary all` (17/17 steps, 39/39 tests: target triple/layout, checked abstract memory, pointer provenance/tags, initialized-byte/bool/readonly/overlap/use-after-free checks, direct/indirect calls, allowlisted host imports, stack/step limits) | zig 0.17.1 / aarch64-macos |
| F07 | DONE | `zig build fmt-check`, `zig build`, `zig build test --summary all` (17/17 steps, C ABI unit + static/shared `c_abi_smoke.c` covering options validation, busy guard, target, parse/print/verify, diagnostics, builder, interpreter/trap) + standalone `cc -std=c11` static/shared and `c++ -std=c++17` static consumer tests | zig 0.17.1 / aarch64-macos |
| F08 | DONE | `zig build fmt-check`, `zig build`, `zig build test --summary all` (19/19 steps; 3,000 seeded parser/verifier/interpreter-diff cases + `std.testing.fuzz`), CLI `--json` fixture checks (`sum`, `memory_struct`, `fp_rules`, `invalid_dom`, `--engine=jit` exit 3), `zig build bench -Doptimize=ReleaseFast` (`parse` 15542ns, `verify` 4666ns, `print` 2042ns, `interp sum(1000)` 416208ns median) | zig 0.17.1 / aarch64-macos |
| N01 | DONE | `zig build fmt-check`, `zig build`, `zig build test --summary all` (19/19 steps, 49/49 tests: `AArch64Features`/legalization, Apple ARM64 `x18` reserve + sub-8B stack packing + `cc(c)`/`cc(hir)` classifier, `MFunction`/`verifyMir`, 500-case parallel-copy simulator + critical edge split) | zig 0.17.1 / aarch64-macos |
| N02 | DONE | `zig build fmt-check`, `zig build`, `zig build test --summary all` (19/19 steps, 52/52 tests: own binary AArch64 `CodeBuffer`/encoder with 65+ clang/objdump-verified instruction-byte goldens and negative range/alignment checks, declarative scalar integer/FP/conversion/memory/`stackalloc`/call/control `selectFunction`, unsupported `i128` rejection) | zig 0.17.1 / aarch64-macos |
| N03 | DONE | `zig build fmt-check`, `zig build`, `zig build test --summary all` (19/19 steps, 57/57 tests: fast linear-scan `allocateLinearScan` with >30 GPR / >32 FP pressure spills, `x18` protection, call callee-save selection, parallel-copy cycles & indirect calls, 3-input spilled insts, 16-byte aligned AArch64 `buildFrameLayout`/`emitPrologue`/`emitEpilogue` with >4096B frames, end-to-end `@sum`/`@caller` pipeline) | zig 0.17.1 / aarch64-macos |
| N04 | DONE | `zig build fmt-check`, `zig build`, `zig build test --summary all` (19/19 steps, 60/60 tests: checked `ByteWriter` + `EncodedImage.validate()`, direct Mach-O 64 ARM64 `writeObject` with `__TEXT,__text`/`__const`, `__DATA,__data`/`__bss` (`S_ZEROFILL` `offset==0`), sorted `nlist_64` + decorated `_` strtab, `ADDEND`/`BRANCH26`/`PAGE21`/`PAGEOFF12`/`GOT_LOAD_*`/`UNSIGNED` relocations, negative range/bounds/target rejection, verified on Apple Silicon with `/usr/bin/otool -hv -l -r`, `/usr/bin/nm`, and `/usr/bin/cc` native link + execution) | zig 0.17.1 / aarch64-macos |
| N05 | DONE | `zig build fmt-check`, `zig build`, `zig build test --summary all` (19/19 steps, 62/62 tests: `smulh`/`umulh`, full M01 scalar lowering in `selector.zig`, AArch64 `emitFunction`, `compileModuleToImage`/`compileModuleToObject`, differential interpreter-vs-native ARM64 execution across loops/`bitops`/`checked_sat`/`switch_mem`+`memcpy`/`fp_ieee`/NAN/`SIGTRAP`, bidirectional 10-arg C interop, and 2-object Mach-O linking via `/usr/bin/cc`) | zig 0.17.1 / aarch64-macos |
| N06 | DONE | `zig build fmt-check`, `zig build`, `zig build test --summary all` (19/19 steps: 55+1+3+5 tests + static/shared `c_abi_smoke.c` with `hc_emit_object` negative unverified/`-O2`/x86_64 and Mach-O checks), `src/link/platform_link.zig` (`buildLinkArgv`, `UnsupportedCrossLink`, `LinkerNotFound`), `PATH="" ./zig-out/bin/hadron build --emit=obj` (`otool -hv` verified) + `build --emit=exe` (`42`), standalone `cc -std=c11` static/shared `libhadron` checks; **M02 exit gate passed** | zig 0.17.1 / aarch64-macos |
| P01 | DONE | `zig build fmt-check`, `zig build`, `zig build test --summary all` (19/19 steps: `src/object/elf.zig` ELF64 `ET_REL`, AAPCS64 `/usr/bin/objdump`, `hc_emit_object` & CLI `--target=aarch64-unknown-linux-gnu`), plus static `zig cc -target aarch64-linux-musl` + OrbStack `alpine:3.22` (`Linux 7.2.12 aarch64 Linux`) native execution across 22 scalar/ABI/C-interop/`SIGTRAP` checks | zig 0.17.1 / aarch64-macos + orbstack aarch64-linux |
| P02 | DONE | `zig build fmt-check`, `zig build`, `zig build test --summary all` (19/19 steps, 71/71 tests: `src/targets/x86_64/abi.zig` SysV ABI classifier, `src/targets/x86_64/encoder.zig` with 25 clang-verified instruction-byte goldens, `src/targets/x86_64/codegen.zig` scalar O0 SysV codegen + `bitrev` shift-count regression fix, `EM_X86_64` ELF64 relocations `R_X86_64_{64,PC32,PLT32,GOTPCREL}`, `hc_emit_object` & CLI `--target=x86_64-unknown-linux-gnu` + `objdump`), plus WSL2 `Linux MelihBurak 6.6.114.1 x86_64 GNU/Linux` (`cc 15.2.0` PIE link & native execution across 22 scalar/ABI/C-interop/trap checks) | zig 0.17.1 / aarch64-macos + wsl2 x86_64-linux |
| P03 | DONE | `zig build fmt-check`, `zig build`, `zig build test --summary all` (19/19 steps, 75/75 tests: `src/object/coff.zig` PE/COFF x86-64 writer `.text`/`.rdata`/`.data`/`.bss`/long strtab/`ADDR64`/`REL32`, Win64 positional ABI + 32B shadow space + `xmm4..5`/`r10` volatile scratches + >=4096B guard-page probe, `/usr/bin/objdump` `coff-x86-64`, `hc_emit_object` & CLI `--target=x86_64-pc-windows-msvc`), plus native Windows x86-64 (`melihburak`, `zig cc` link & execution across 24 checks incl. mixed positional args, large frame, C interop & `0xC000001D` traps) | zig 0.17.1 / aarch64-macos + win64 x86_64 |

| P04 | DONE | `zig build fmt-check`, `zig build`, `zig build test --summary all` (19/19 steps, 78/78 tests: `src/target/features.zig` `parseCpuAndFeatures` + `TargetFeatures` cross-arch/invalid/M05 rejection, `src/link/platform_link.zig` `-isysroot`/`--sysroot=`/`/LIBPATH:`, `src/cli/main.zig` `targets`/`--cpu`/`--features` exit 3 checks, `src/codegen/aot.zig` 4-target deterministic matrix), plus identical SHA-256 across `aarch64-macos` (`hadron`) and `x86_64-windows` (`hadron.exe`) hosts for all 4 P0 targets | zig 0.17.1 / aarch64-macos + win64 x86_64 |
| P05 | DONE | `zig build fmt-check`, `zig build`, `zig build test --summary all` (19/19 steps, 79/79 tests: `schemas/capabilities.json` + `zig-out/share/hadron/schemas/` SDK install, additive `hc_target_get_capabilities` + `HC_CAP_*` flags, `.data` pointer-table `addr(@sym)` + local/extern/indirect PIC test executed natively on `aarch64-macos`), standalone `/usr/bin/cc -std=c11` static/shared `zig-out/` SDK smoke (`STANDALONE_SDK_OK`); **M03 exit gate passed** | zig 0.17.1 / aarch64-macos |

| O01 | DONE | `zig build fmt-check`, `zig build`, `zig build test --summary all` (19/19 steps, 84/84 tests: `src/opt/effects.zig`, `src/opt/cfg.zig` CSR + Euler dominance + Hecht-Ullman irreducibility, `src/opt/use_def.zig` CSR + `replaceAllUses` verifier check, `src/opt/budget.zig` deterministic `WorkBudget`/`RemarkLog`, `src/opt/analysis_manager.zig` revision-keyed cache/invalidation + nontermination detection) | zig 0.17.1 / aarch64-macos |
| M03.1 | DONE | MSVC `lld-link`/`link.exe` `/OUT:` fix (`src/link/platform_link.zig`), consolidated CI (`macos-suite` + `ubuntu-24.04-arm` vs `ubuntu-latest` cross-host determinism), `zig build bench-native -Doptimize=ReleaseFast` O0 baseline on `aarch64-macos` (`sum_loop(1M)` compile medians: `19,916ns` macOS/`12,667ns` aarch64-linux/`5,042ns` x64-linux/`3,958ns` win64; native exec median `873,000ns`) | zig 0.17.1 / aarch64-macos |
| O02 | DONE | `zig build fmt-check`, `zig build`, `zig build test --summary all` (19/19 steps, 90/90 tests: `src/opt/fold.zig` exact folding + safe scalar peepholes, `src/opt/sccp.zig` Wegman-Zadeck SCCP, `src/opt/cfg_simplify.zig`, `src/opt/dce.zig` effect/trap/nontermination-preserving DCE, `src/opt/gvn.zig` dom-scoped commutative GVN, `src/opt/o1.zig` bounded `O1` pipeline differential-tested vs interpreter across loops/`-0.0`/`NaN`/traps; `-O1` wired in `src/cli/main.zig`, `src/api/c_api.zig`, `tests/c_abi_smoke.c`, `schemas/capabilities.json`; CLI `-O1` `o1_e2e_v3.hir` emitted `372B` Mach-O vs `492B` at `-O0`, natively executed `compute(12)=64`, `-O2` exit `3`) | zig 0.17.1 / aarch64-macos |
| O03 | DONE | `zig build fmt-check`, `zig build`, `zig build test --summary all` (19/19 steps, 95/95 tests: `src/opt/known_bits.zig` `KnownBits`/`IntRange` + `simplifyKnownComparisons` loop-safe, `src/opt/alias.zig` provenance/escape `AliasAnalysis` w/o TBAA, `src/opt/memory_ssa.zig` internal `MemorySSA`/IDF `MemPhi`/`getClobberingAccess`, `src/opt/mem_opt.zig` store-to-load forwarding + dom RLE + conservative DSE preserving `volatile`/traps/escaping aliases, wired into `src/opt/o1.zig` & `src/root.zig` with interpreter differential tests) | zig 0.17.1 / aarch64-macos |
| O04 | DONE | `zig build fmt-check`, `zig build`, `zig build test --summary all` (19/19 steps, 99/99 tests: `src/opt/call_graph.zig` CSR CallGraph + Tarjan SCC bottom-up effect summaries, `src/opt/inliner.zig` bounded costed RPO split-and-clone inliner skipping recursion/`stackalloc`/oversized, `src/opt/loops.zig` natural loop forest + pure/non-trapping LICM + invariant/duplicate affine IV simplify + safe irreducible CFG fallback, wired into `src/opt/o1.zig` & `src/root.zig` with interpreter differential tests) | zig 0.17.1 / aarch64-macos |
| O05 | DONE | `zig build fmt-check`, `zig build`, `zig build test --summary all` (19/19 steps, 101/101 tests: `src/opt/egraph.zig` bounded deterministic `EGraph` union-find/hashcons/rebuild/acyclic cost extraction + pure integer block rewrites verified & differential-tested vs interpreter with trap/FP/memory preservation, `src/opt/rewrite_validator.zig` 28-rule corpus exhaustive w=4/8 + wide w=64 proofs + negative counterexamples, exported in `src/root.zig`) | zig 0.17.1 / aarch64-macos |
| O06 | DONE | `zig build fmt-check`, `zig build`, `zig build test --summary all` (19/19 steps, 106/106 tests: `src/target/cost.zig` `TargetCostModel`, `src/mir/regalloc.zig` priority/backtracking allocation w/ loop weights & linear-scan fallback, `src/targets/aarch64/combines.zig` self-copy + `mul+sub -> msub` fusion, `src/opt/pipeline.zig` (`o0`/`o1`/`o2-scalar`), `src/codegen/aot.zig` `AotOptions`, `hadron explain --json` & `-O2` CLI/C ABI/`capabilities.json` (`partial_scalar_only`) + `-O3` exit `3`, native `compute(12)=64`), `zig build bench-native -Doptimize=ReleaseFast` (`sum_loop(1M)` on `aarch64-macos`: `o0` compile `14,250ns`/exec `872,000ns`, `o1` `38,542ns`/`791,000ns`, `o2-scalar` `38,125ns`/`776,000ns` vs Apple clang 21 `-O0` `3,699,000ns`/`-O2` `<=1,000ns` closed-form); **M04 exit gate passed** | zig 0.17.1 / aarch64-macos |
| V01 | DONE | `zig build fmt-check`, `zig build`, `zig build test --summary all` (19/19 steps, 110/110 tests: `schemas/hir_opcodes.json` opcodes `130..153`, `tools/gen_opcodes.zig` `vector`/`simd` support, `src/hir/{module,parser,printer,verifier}.zig` `requires [simd]` + §5/§8 vector lifting/verifier + negative volatile/shuffle/mask checks, `src/opt/{effects,inliner,fold}.zig` & `src/target/features.zig`, `src/interp/{value,interp}.zig` lane-wise/checked/conversion/bitcast/shuffle/vselect/strict-FP-left-fold/`vload.masked`/`vstore.masked`/`gather`/`scatter` + `invalid_lane` & inactive-lane no-fault checks, `src/target/vec_legalize.zig` odd-width split/scalar fallback across NEON/SSE2/AVX2) | zig 0.17.1 / aarch64-macos |
| V02 | DONE | `zig build fmt-check`, `zig build`, `zig build test --summary all` (19/19 steps, 114/114 tests: `src/target/features.zig` `x86-64-v3`/`+avx`/`+avx2`/`+fma` & `CPUID`+`XGETBV` OS YMM check, `schemas/capabilities.json` `"simd"` flags, `src/mir/{mir,parallel_copy,regalloc}.zig` `vec128` 16B spill & call-clobber rules, `src/targets/aarch64/{abi,encoder,selector,emit}.zig` NEON 128-bit w/ clang-verified goldens & `brk 1` bounds-checked lane ops, `src/targets/x86_64/{abi,encoder,codegen}.zig` SSE2 128-bit & feature-gated VEX AVX/AVX2/FMA 256-bit w/ clang-verified goldens, 256->128 split fallback & `vzeroupper`, `src/codegen/aot.zig` native `aarch64-macos` `<arm_neon.h>` Mach-O execution matching interpreter bit-for-bit + `SIGTRAP` + `x86_64` ELF64/Win64 COFF `objdump` VEX/`!fma`/Win64 ABI checks) | zig 0.17.1 / aarch64-macos |
| V03 | DONE | `zig build fmt-check`, `zig build`, `zig build test --summary all` (19/19 steps, 118/118 tests: `src/target/math_helpers.zig` exact IEEE RNE/single-rounding `f16`/`bf16` conversions + `__hadron_rt_*` registry/`PrecisionContract`/`DependencyReport` rejecting `f128`/`fma` without `+fma`/reserved strict transcendentals, `src/interp/{value,interp}.zig` + `src/opt/fold.zig` + CLI/C API full `i128`/`f16`/`bf16`/`fpconvert` & `f128` `.unsupported` checks, `src/target/features.zig` legalization, AArch64 `adc`/`sbc`/`fcvt` + `i128` pair/`f16`/`bf16` lowering & clang goldens, x86-64 `adc`/`sbb` + `i128` stack-slot/`bf16`/scalar `+fma` lowering, `schemas/capabilities.json`, `src/codegen/aot.zig` native Apple Silicon Mach-O C interop execution differential-checked against interpreter incl. double-rounding trap & FMA cancellation + x86-64 ELF64/Win64 COFF emission & negative rejections) | zig 0.17.1 / aarch64-macos |

| V04 | DONE | `zig build fmt-check`, `zig build`, `zig build test --summary all` (19/19 steps, 125/125 tests: `schemas/hir_opcodes.json` opcodes `154..168` + `tools/gen_opcodes.zig` `atomic`/`atomics`, `src/hir/{module,parser,printer,verifier}.zig` `requires [atomics]`, orderings/CAS-pair rules, natural alignment, non-`system` scope & `i128`/`f64` rejections, `src/opt/{effects,alias,call_graph,memory_ssa,mem_opt,inliner}.zig` atomic barriers, `src/interp/interp.zig` reference atomic/fence semantics + misaligned trap, `src/target/features.zig` `legalizeAtomicOp`, AArch64 ARMv8.0-A `dmb`/`clrex`/`ldar`/`stlr`/`ldxr`/`stxr` LL/SC lowering + entry-ABI fixed-PReg live-range fix in `src/mir/regalloc.zig`, x86-64 `mfence`/`xchg`/`lock xadd`/`lock cmpxchg` SysV & Win64 lowering, `schemas/capabilities.json` `"M05-V04"`, `src/codegen/aot.zig` native Apple Silicon Mach-O O0 & O2 `pthread` MP/4-thread RMW+CAS/SB `seq_cst`+`fence` litmus tests + x86-64 ELF64 `objdump`/Win64 COFF emission) | zig 0.17.1 / aarch64-macos |

| V05 | DONE | `zig build fmt-check`, `zig build`, `zig build test --summary all` (19/19 steps, 130/130 tests: `src/opt/loop_vectorize.zig` counted single-latch loops w/ affine `ptrindex` loads/stores, lane-wise int/FP ops, wrapping int add/mul/and/or/xor reductions, exact same-base dependence-distance test, provenance `no_alias` or `ptrtoint` range-guarded vector path with scalar loop kept as tail/fallback, strict FP reductions rejected; `src/opt/slp_vectorize.zig` consecutive-store-seeded bottom-up trees w/ load/store reordering + trap/effect barriers; `src/target/cost.zig` `VectorCostModel` pricing NEON `mul.2d`/SSE2 `pmulld` expansions, 128-bit cap; `src/opt/vectorize.zig` driver + interpreter differential (n=0..37, 7 overlap offsets, -0.0/inf/NaN) + negative/no-mutation/budget tests; `src/codegen/aot.zig` native Apple Silicon Mach-O (`.4s`/`.16b`/`.2d`/`addv`) execution of vectorizer-only and `o2-scalar`+vectorizer builds matching interpreter, x86-64 ELF64/Win64 COFF `objdump` `paddd`/`psubd`/`mulps`/`divps`) | zig 0.17.1 / aarch64-macos |

| V06 | DONE | `zig build fmt-check`, `zig build`, `zig build test --summary all` (19/19 steps, 132/132 tests: `src/opt/pipeline.zig` `OptLevel` `o0..oz` (stable `HC_OPT_*` numbering) + deterministic `LevelPolicy` (O2: O1 cleanup -> e-graph -> rescalar -> loop+SLP vectorizer -> DCE; O3: larger inline/e-graph/guard budgets; Os/Oz: small inline limits, SLP only, no loop duplication) + `runWithFeatures`; `src/opt/o1.zig` budget/inline knobs; CLI `-O3/-Os/-Oz`, `--opt=Os/Oz`, `explain --cpu/--features` + `loops_vectorized`/`slp_groups` metrics; `hc_emit_object` O3/Os/Oz + C smoke; `schemas/capabilities.json` `"M05-V06"` `aot_o2..aot_oz` + per-target `vectorizer` block, cross-checked against `VectorCostModel` by a unit test (`+avx2` stays 128-bit); pipeline interpreter differential on aarch64-macos/x86_64-linux for every level + byte-identical determinism + Os/Oz < O2 size; native Apple Silicon Mach-O execution of O1/O2/O3/Os/Oz builds matching interpreter (`.4s`/`.16b`/`.2d`/`addv` at O2/O3); x86-64 ELF64/Win64 COFF emission at every level), `zig build bench-vec -Doptimize=ReleaseFast` vs Apple clang 21 `-O2 -ffp-contract=off` (N=4099 x 4000, bit-checked; Hadron/clang time at O2: `vadd_u32` 3.32x, `dot_u32` 3.10x, `fmap_f32` 1.78x, `bytes_u8` 3.59x; O2 vs O1 speedup 3.8–15x; compile median O2 `245µs`; O3 = O2 on these kernels (no unroll/interleave yet); Os/Oz `868B` vs O1 `788B` objects — size policy not yet better than O1). Not run: x86-64 native execution (no x86 host here) | zig 0.17.1 / aarch64-macos |

| M05-EXIT | DONE | `zig build fmt-check`, `zig build`, `zig build test --summary all` (19/19 steps, 135/135 tests). HIR §5.2 NaN canonicalization in native backends: `src/target/fp_canon.zig` plans canonicalization only for NaN-producing f32/f64 results with bit-observing uses (stores, returns, calls, block args, bitcasts, sign ops, lane moves); AArch64 `fcanon`/`vfcanon` MIR ops (`fcmp`+`fcsel`, `fcmeq`+`dup`+`bsl`; clang-verified `fcmeq` goldens), x86-64 slot canonicalization (`ucomis`/`jnp`, `cmpunordps/pd`+`pand`/`pandn`/`por`; clang-verified goldens). Also fixed: AArch64 `fminnum/fmaxnum` returned NaN for signaling inputs (now selects numeric operand); x86-64 scalar `fmin/fmax/fminnum/fmaxnum` added, `ffloor/fceil/ftrunc/froundeven` via SSE4.1 `roundss/sd` (SSE2 baseline rejects with `UnsupportedInstruction`, `capabilities.json` `fp_integral_rounding: sse4_1_feature_gated`). Fixtures `tests/fixtures/{nan_canon,atomics_litmus,avx2_vec}.hir` + C oracles, `src/codegen/xcheck.zig` + `zig build xcheck`. Cross-host execution of every fixture × O0/O1/O2/O3/Os/Oz × CPU profile: aarch64-macos 18/18 (Apple Silicon), aarch64-linux 18/18 (OrbStack `Linux 7.2.12 aarch64`, static musl), x86_64-linux 54/54 (WSL2 `Linux 6.6.114.1`, gcc 15.2.0), x86_64-windows 54/54 (Windows NT 10.0.26300, COFF linked with zig cc 0.16.0 as C driver toolchain only), host CPU Intel i5-12450H (AVX2: `vmulps/vdivps/vpmulld/vsqrtpd` ymm executed); NaN oracle 1438 checks/build; pre-fix AArch64 run of the same oracle failed 681/1438. `bench-vec` (aarch64-macos, quiet machine, Apple clang 21 `-O2 -ffp-contract=off`, bit-checked): O2 Hadron `vadd_u32` 3.10–3.33 ms, `dot_u32` 2.29–2.37 ms, `fmap_f32` 3.32–3.39 ms, `bytes_u8` 0.81–0.83 ms = 2.5–3.6x / 3.1x / 2.0–2.2x / 3.5x clang time; O2 3.7–15x faster than O1; NaN canonicalization cost on `fmap_f32` ≈ +6%; `bench-native` `sum_loop(1M)` O2 exec median 765 µs. Not covered: x86-64 performance measurement (no Zig 0.17.1 build on the x86 host), dedicated physics kernels beyond FP map/dot/madd/sqrt fixtures | zig 0.17.1 / aarch64-macos + win64/wsl2 x86_64 + orbstack aarch64-linux |

**Next action:** Request user approval for the pending M05 commit (V01–V06 + M05-EXIT, excluding `interoperabilityclaude.md`); then M06/R01.
