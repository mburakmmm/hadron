# Hadron — Compiler Architecture

**Status:** Design baseline | **Authority:** compiler internals, SDK ABI, backend and execution-engine architecture | **Implementation status:** tracked exclusively in `ROADMAP.md`.

Hadron is a Zig-based, independent compiler infrastructure. It aims for QBE-inspired simplicity, Cranelift-class compile latency and LLVM -O2-class generated-code quality, not a claim of achieved performance. HIR is the public semantic contract. This document defines how to implement it; `AGENTS.md` governs development workflow. Read the applicable section only. No new design Markdown files are required. Machine-readable tables, public headers and tests are implementation artifacts, not competing design authority.

## Section index

| Task | Read |
|---|---|
| Repository, pipeline, ownership | §1–2 |
| HIR parser, builder, verifier, interpreter | §2–3 |
| Target layout and capability | §4 |
| Optimizer, mathematics and vectorization | §5–6 |
| MIR, instruction selection, register allocation | §7–8 |
| Platform ABI, GC, unwind, debug | §9 |
| Encoding, object emission, linking | §10 |
| Universal SDK, C ABI, CLI, agent tools | §11–12 |
| JIT, NFE, GPU | §13–15 |
| Concurrency, cache, correctness, performance | §16–17 |

## 1. System structure and dependency boundaries

```text
text / binary HIR / native builder (CLI or C ABI)
                |
        parse / construct / verify
                |
           canonical HIR
          /       |       \
 interpreter   optimizer   GPU-domain lowering
                  |                 |
          legalize + select        GIR
                  |                 |
                 MIR          SPIR-V / MSL / PTX / WGSL
                  |
        allocate / frame / layout
                  |
        encode + fixups + metadata
           /        |          \
     object/AOT    JIT      NFE composition*
```

`*` NFE also consumes verified HIR and a fragment plan before ordinary whole-function code generation; it shares target legality, ABI, encoding, relocation, metadata and executable-memory facilities, not necessarily the full MIR/allocator pipeline. Do not encode an AOT function and call it NFE. Interpreter may execute either original or optimized HIR. GPU uses shared HIR analyses only when valid for its execution domain. Backend-specific metadata does not mutate portable HIR's public meaning.

Proposed repository organization (create directories only when their first real task lands):

```text
src/
  root.zig              # library entry, explicit exports
  cli/                  # argument parsing, rendering, commands
  api/                  # C facade, handles, diagnostics, version
  core/                 # IDs, arenas, limits, errors, byte IO
  hir/                  # types, module, builder, parser, printer, verifier, serialization
  interp/               # reference execution and checked abstract memory
  analysis/             # CFG, dominance, use-def, effects, alias, loops, ranges
  opt/                  # pass manager, scalar passes, inline, vectorize, rewrites
  target/               # descriptors, layouts, features, cost and ABI contracts
  mir/                  # machine IR, legalization, selection interfaces, verification
  regalloc/             # liveness, intervals, scan, splitting/backtracking, copies
  codegen/              # frame, layout, machine emission orchestration
  targets/aarch64/      # selection, constraints, encoder, ABI variants, fixups
  targets/x86_64/       # same responsibilities, target-specific implementation
  object/               # shared image model, ELF, Mach-O, COFF, archive
  link/                 # staged internal linker
  runtime/              # minimal target helpers, explicit runtime integration
  jit/                  # loader, symbol resolver, executable memory, code cache
  nfe/                  # fragments, planner, composer, fallback, validation
  gpu/                  # GIR, resource ABI, structured CFG, output emitters
include/                # public C headers
schemas/                # opcode, target, rewrite and protocol tables as needed
tools/                  # generators and developer tools (optional, local)
tests/ benchmarks/ fuzz/ examples/
```

Dependency rules: `core` has no compiler-layer dependencies; `hir` depends on core and abstract layout descriptors, not MIR or execution engines. Analysis consumes HIR, optimization consumes analysis and HIR mutation interfaces. Target descriptors are independent of host runtime; target encoders consume machine instructions, not source text. Object writers consume an encoded image, not SSA. API/CLI are adapters over shared core entry points. No reverse dependency from core to CLI, C API, RTK, Graphify, SDK bindings, or platform-specific tooling. Shared abstractions must have actual consumers; no generic framework for hypothetical backends.

One pinned stable Zig version, recorded by bootstrap and CI. The compiler uses Zig standard library and explicitly approved dependencies only. Hadron's normal product pipeline has no external assembler or compiler backend dependency. Building Hadron itself requires Zig; distinguish Zig's implementation/toolchain from Hadron's own generated-code path. Do not advertise that Zig itself is LLVM-free. External linkers, SDKs, test references and GPU drivers are permitted only at documented boundaries. License Apache-2.0; record provenance and notices for any imported tables, algorithms or fixtures.

## 2. Core representation, ownership and transactions

- Use typed dense indices (`TypeId`, `FuncId`, `BlockId`, `InstId`, `ValueId`, `SymbolId`) instead of raw pointers into growable arrays. Internal width initially u32, reserve invalid sentinel, check capacity and conversion before growth. IDs are local to a documented owner; public handles never expose them as native addresses. No implicit ID reuse while a live reference exists. Tombstones/compaction require explicit remap and revision bump.
- Module owns symbol table, immutable interned types, globals, declarations, function bodies and source metadata. Use module arena for immutable strings/types; function-scoped storage for frequently edited values/instructions; pass scratch arena reset after pass; output bytes have separate ownership. Do not use a monotonic arena for indefinitely growing mutation state. Explicit allocator injection, OOM propagation and cleanup on every failure path.
- Separate logical block/instruction ordering from storage ID. Store opcode/type/result/operand spans in compact arrays; variable operands, multi-results and edge arguments in indexed pools. Start with straightforward dense arrays and move hot columns to structure-of-arrays only when measured. Keep debug names and source locations in cold side tables. No per-instruction heap object or ubiquitous hash map in hot traversal.
- Def-use records identify operand slots including edge arguments and call operands. Edge identity is distinct from predecessor block identity (parallel edges may differ). Maintain use lists through mutation primitives (`replaceUses`, `insert`, `erase`, `splitEdge`, `redirectEdge`, `addBlockParam`); forbid direct writes bypassing invariants. Removing an instruction requires no live results or explicit replacement. Edges carry simultaneous assignment, never sequential overwrite.
- Build mode may hold forward references and disconnected blocks. Freeze/verify publishes a revision; mutation invalidates relevant analysis and verified state. Compile uses an immutable verified snapshot or exclusive ownership. Public patch batches use a staged copy or undo log with validation and atomic publication; failed transactions preserve content, revision and live handles. Internal optimization may transiently violate SSA only within bounded mutation scope; restore validity before crossing pass boundaries.
- Deterministic symbol interning, iteration, printing, layout and merging. Never rely on hash iteration or pointer addresses for observable IDs/order. Use stable tie breaks. No global mutable compiler context; share immutable generated schema/target data only. Allocation failures and invalid user inputs are ordinary errors; assertions describe internal invariants, not public-input validation.

Single opcode schema under `schemas/`: mnemonic/ID, operand and result grammar, type constraints, effects/traps, capabilities, metadata and verifier hook. Generate compact lookup tables, opcode enums, builder metadata, schema exports, and consistency fixtures using Zig tooling or checked reproducible generated sources. Parser/printer and verifier share the schema. Semantics, selection and legality still require real code. Unknown opcode is an error; reserved capability is not executable. Never infer semantics from the opcode string alone. Keep generation deterministic and offline; fail on drift.

## 3. Front door and reference interpreter

**Parser:** bounded lexer with byte-span tokens; recursive descent for module/type/attributes and schema-driven instruction parsing. Intern symbols and types, collect declaration shells, resolve forward references, then verify. Contextual literals are resolved by the HIR rules, not arbitrary default types. Errors use stable diagnostic codes, bounded recovery, no repeated unbounded parse attempts. Printer canonicalizes order only where semantically immaterial; preserves CFG/instruction semantics and exact bit literals where needed. Test parse-print-parse equivalence, not only textual snapshots.

**Verifier:** implement HIR §4 ordering: resource limits, symbols/types, CFG, dominance/use-def, instruction semantics, call/domain rules, extension/capability checks. Compute reachable CFG and reverse postorder; initially iterative immediate dominators with stable ordering, switch to a proven more scalable algorithm only if needed. Check same-block ordering and edge arguments at predecessor terminator. Dominance queries via tree intervals; recompute after CFG changes unless update correctness is established. All public entry paths converge on verifier; no public `skip_verify` for arbitrary input. Structural validity is not safety or equivalence. Report diagnostics with precise spans/symbols even on builder inputs lacking source text.

**Reference interpreter:** non-threaded initial implementation, explicit value slots indexed by SSA ID, call-frame stack, block argument temporary buffer, typed dispatch and target layout. Use independent, straightforward semantics rather than reusing machine-selection code. Model target integer widths, signless operations, FP rounding/NaNs, aggregate padding and abstract allocation/provenance/initialization per HIR §5–7; never reinterpret arbitrary target pointer as Zig host pointer. Use checked arithmetic for indices/ranges, enforce configurable steps, recursion, allocation and output limits. Defined HIR traps, invalid/unsupported behavior and resource limits have distinct results. Controlled foreign-call mocks or explicit allowlisted host callbacks only; no arbitrary host symbol access in untrusted mode. A defined-program oracle compares return bits, observable writes, traces/traps, and documented relaxed outcomes; tests with concurrency or foreign side effects require separate appropriate harness. Host IEEE hardware may be used only with equivalent semantics; add portable software routines when needed. Do not use interpreter speed as the native performance benchmark.

## 4. Target model and capability negotiation

Target is immutable, fully resolved compilation configuration: architecture, OS, ABI, object format, endianness, pointer layout per address space, CPU/features, deployment version, relocation/code model, execution domain and policy. Normalize target triples and aliases in one place. Host detection is explicit (`native`) and never used to fill missing cross-target settings. Object emitter, ABI classifier, legalizer, cost model and runtime helpers receive the same target instance. Validate target compatibility with HIR requirements at entry and again after lowering.

| Target family | Planned CPU capability | ABI/object |
|---|---|---|
| AArch64 macOS | baseline AArch64 + NEON + LSE + DotProd (present on every Apple silicon Mac), optional FP16/BF16/other supported features | Apple ARM64 / Mach-O |
| AArch64 Linux | base + NEON; optional LSE/SVE/SVE2/SME | AAPCS64 / ELF |
| x86-64 Linux | x86-64 baseline SSE2; optional SSE4, AVX, AVX2, FMA, AVX-512, AMX | SysV / ELF |
| x86-64 Windows | baseline SSE2; optional feature sets | Win64 / COFF |
| Later | ARM64 Windows, Intel macOS, Android/iOS, RISC-V/RVV, Wasm, BSD, bare metal | distinct ABI/format capabilities |

Exact rollout in ROADMAP.md. AArch64 macOS is the first native vertical slice, then P0 Linux/Windows combinations. AOT cross-emission, actual target execution, JIT, NFE, dynamic linking, unwind, SIMD and GPU each have separate support bits; do not collapse them into a `supported=true` claim. WebAssembly is a separate structured-stack-machine backend, not x86/AArch64 object encoding. Scalable vector/AMX/SME operations require explicit state/ABI contracts and OS support; hardware bit alone is insufficient. For x86 runtime detection include OS-enabled extended register state; do not issue unsupported vector instructions based on marketing model name.

Per type/op/ABI/feature define `native`, `expand`, `helper`, `unsupported` with reason. Feature closure must be validated; target-intrinsic fallback is legal only with documented equivalent semantics. Legalization includes aggregate decomposition, boolean/mask representation, odd vector widths, wider integer and FP operations, addressing and immediates. Split or scalarize fixed vectors when equivalent; scalable vectors need supported runtime lane contract, not fabricated fixed widths. Cross-platform HIR portability does not guarantee every instruction or external ABI is implementable. `target-info` exposes effective capabilities and availability by engine and optimization level, with native versus emulated distinction.

Target cost API estimates latency/throughput, code size, register pressure, memory access, branch, legalization/helper cost and vector width. Begin with conservative static costs, then calibrate against measurements; avoid pretending a single scalar score predicts every microarchitecture. Optimization legality is independent of profitability. No host-dependent auto-tuning in deterministic AOT unless supplied as explicit input.

## 5. Optimization engine

### 5.1 Pass manager and analyses

Function/module pass interfaces declare required and preserved analyses, mutation kind, budget and diagnostics. Revision-keyed analysis cache, explicit invalidation after edits; initially recompute on change, add incremental updates only with tests and benefit. Use sparse worklists with membership bitsets and stable traversal; enqueue affected users/defs, not entire module for each rewrite. Analyze CFG and dominance, use-def, ranges/known bits, loop forest, effects, alias information, and later internal Memory SSA. Irreducible control flow is legal CPU HIR; skip unsupported natural-loop transforms safely. Unknown external calls, pointer escapes, volatile/atomic accesses and unsupported effects are conservative barriers.

Alias analysis returns `NoAlias`, `MayAlias`, `MustAlias` only with a sound extent and lifetime proof. Track allocation/symbol identities, offsets, ranges, escape and provenance; numeric type is not a noalias proof. No unproved TBAA or inferred source-language ownership. Trusted contracts require explicit HIR policy. Memory SSA: represent live-on-entry, memory uses/defs and merge nodes (internal analysis, never public HIR syntax); use dominance and alias-aware clobber queries. MemorySSA is not a separate executor. Initial local forwarding/DSE may use bounded local analysis; later full analysis is validated on loops/joins/calls/atomics. Track possible trap and nontermination separately from read/write; pure is not automatically removable.

**Stack slots (`opt/promote.zig`, O1 and up, Os and Oz).** Front ends may keep every variable in a `stackalloc` and need no SSA construction of their own. The pass runs first, before tail recursion and inlining, and again on what inlining brought (results by address). A slot is a byte range of one allocation that is only read and written, always as the same scalar, pointer or fixed-vector type; fields and elements at constant places are slots of their own. The whole allocation stays in memory when its address goes to a call, to memory that itself stays, to a block parameter, through an integer (`ptrtoint`) or a non-constant index, or when an access is volatile or atomic. Slots that overlap or change their type stay as well. Block parameters are placed on iterated dominance frontiers and only where the value is still read; a read before any write is outside defined behavior and gives zero. O0 keeps slots in memory.

### 5.2 Optimization levels and pipeline

| Level | Policy |
|---|---|
| O0 | Required verification, legalization, codegen and ABI correctness only; cheap non-observable housekeeping |
| O1 | Stack slots to SSA values, bounded fast scalar simplification, SCCP, CFG simplify, local CSE/GVN, DCE, lightweight forwarding, loop vectorization (P6.R12) and backend combines |
| O2 (production target) | O1 + costed inlining, range/alias analysis, memory optimization, LICM, induction and loop simplification, SLP/loop vectorization and improved allocation |
| O3 | O2 + higher budgets for inlining, unrolling, specialization, vectorization and optional module-wide analyses |
| Os / Oz | Size-oriented cost model, restrict duplication/inlining/unrolling; Oz may accept more compile work to reduce bytes |

Default production level O2; explicit O0/O1 for rapid iterations and startup-sensitive engines. Until O2 exists, report unavailable level or explicit implemented subset in capability information; do not label O1-only pipeline as completed O2. Higher levels never imply fast-math, UB assumptions or semantics relaxation. Pipeline is staged rather than fixed-point scanning everything:

1. Verify and normalize CFG/type representation; compute cheap analyses.
2. Fold exact constants, propagate sparse executable edges/values; simplify branches/block parameters, remove newly unreachable blocks, DCE preserving effects/traps/divergence.
3. Simplify arithmetic and compare/select; local CSE and dominance-scoped GVN; infer ranges, known bits and safe address facts. Repeat only affected worklist entries within limits.
4. At higher levels, costed direct inlining and interprocedural effect summaries (SCC call graph, conservative recursive/indirect cases). Respect ABI, traps, frame/lifetime and FP flags; do not inline a call with unsupported semantics. Re-run local cleanup on changed functions.
5. Use memory/loop analysis for redundant loads/stores, forwarding, LICM, induction simplification and bounded unroll/strength reduction. Require safe speculation and proven memory dependence/termination conditions. Version loops for runtime checks only if both paths preserve semantics.
6. At supported levels run SLP and loop vectorizer, re-clean scalar/vector IR, then target-aware lowering. A final verifier gate precedes machine IR. Machine peepholes are target-specific, separately checked against instruction/flag effects.

Bound pass work using deterministic counts (visits, rewrites, analysis work, growth, inlining depth, unroll factor and node count); time limits are operational cancellations, not silent nondeterministic output selection. Limits hold per function: the code of a function does not depend on how much work the functions before it took. On budget exhaustion keep the last valid equivalent IR; report optional optimization remark. Never skip required legalization or verification. OOM/error discards incomplete transaction or compilation, not silently partial output. Optimizer `explain` records compact stable pass IDs, counters and chosen/missed reason codes; full IR dumps opt-in and scoped.

### 5.3 Rules and bounded equality saturation

Start with classical passes and explicit rewrite rules (typed patterns, guards, result construction, legality facts, cost). Use one declarative rule description for matching/metadata where practical; complex memory/CFG rewrites remain code. Later introduce bounded e-graphs for pure, acyclic expression regions with explicit type/FP-mode/effect classes. Never merge across memory, control, traps or undefined assumptions unless a supported proof models them. Deterministic union/find, canonical IDs and bounded saturation/extraction; extract by target costs including use counts, sharing, code size and pressure approximation. Preserve the original expression as a legal candidate. E-graphs are not a prerequisite for O1.

Translation validation starts with integer bitvector local rules, including trap/checked behavior; exhaustive small-width and randomized wide tests, optional external SMT solver in development only. Return `proved`, `counterexample`, `unknown` for the declared domain. Timeout, unsupported theory or missing solver never equals proof. Do not ship agent-proposed semantic rewrites based solely on random tests or speed. Full memory, concurrency, FP, loops and program equivalence are not solved by a local validator; require independently reviewed preconditions and regression coverage. An optional solver is not a production compiler dependency.

## 6. Mathematics and SIMD

Implement HIR strict semantics first: fixed rounding, gradual underflow, deterministic arithmetic NaNs, explicit FMA and trapping conversions; fast-math only per HIR permissions. Hardware behavior must be checked for NaN payloads, signed zeros, denormals, min/max, conversion boundaries, shift/division corner cases. Emit guards, canonicalization, corrections or equivalent helpers where necessary. ABI boundary FP environment must be established/restored or otherwise handled equivalently (including foreign calls, thread entry and exported functions). Do not assume an application leaves MXCSR/FPCR in the required mode. Avoid redundant canonicalization only with proved non-NaN or equivalent results; measure the overhead honestly. Strict FP is a deliberate correctness/performance tradeoff.

Runtime helper registry: stable internal helper IDs, signatures, effects, target feature requirements, implementation version and provider. Prefer native operation, then inline expansion, then shipped target helper. Use namespaced private symbols (e.g. `__hadron_rt_*`) and explicit link dependencies. No silent host libm approximation for strict transcendental operations. HIR requires defined accuracy/special cases; correctly rounded routines or a verified equivalent provider are needed for strict forms. A relaxed ULP-bounded library is a separate semantic extension. If unavailable, reject the capability. Implement f16/bf16/f128, i128 and transcendental routines in stages; validate against independent high-precision references in tests. No promise of a complete math library at baseline. Matrix/quantized instructions are versioned extensions, not ad hoc opaque calls; support primitive math building blocks first.

**Vectorization:** keep logical HIR lane order independent of physical register width. Use SLP bottom-up grouping of independent same-shape operations; prove memory overlap/order and effect safety before grouping loads/stores. Loop vectorizer begins with simple counted, reducible, affine-address loops: analyze trip count, induction, dependencies, alignment, reductions, loop-carried values, trapping ops. Choose width by cost (vector instructions, scalar tails, masks, checks, pressure). For uncertain alias/alignment, emit guarded vector path and original scalar fallback only when guard itself is defined. Handle odd trip counts with scalar epilogue or safe masked tails; do not overread. Strict FP reduction order cannot be reassociated without HIR permission. Preserve per-lane trapping and masked inactive-lane behavior; reject vectorizing operations whose trap/effect order cannot be maintained. Gather/scatter overlap and masks follow HIR, not hardware defaults.

AArch64 NEON and x86 SSE2/AVX2 first; FMA/FP16/BF16 by capability. Fixed-width split legalization: one logical wide vector can use multiple physical registers or scalar lanes. Preserve lane order, memory layout and reduction semantics; bool vector storage is not hardware packed-mask layout. Scalable vectors/SVE/RVV, AVX-512 masks and matrix register extensions use distinct register classes and ABI only when their HIR extensions are enabled. Add target-specific intrinsics under versioned namespaces, never force frontend to use them for portable operations. Record vectorization remarks (accepted width, missed dependency, unsupported op, profitability) and compare native kernel tests to reference, not just assembly presence.

## 7. Machine IR and instruction selection

MIR is private, target-specific enough to express legal instructions and constraints, but not yet byte encoding. Use machine blocks, virtual registers with class/width, physical registers, immediates, memory/address operands, frame indices, symbols and relocatable labels. Instructions declare defs/uses (including implicit flags and clobbers), tied operands, early-clobber constraints, register masks, call/branch/terminator properties and memory/trap effects. Model subregister overlap and lane aliases explicitly. Calls include ABI argument/result locations and clobber masks; do not infer them from mnemonic. Pseudos have explicit expansion phase; no unresolved pseudo reaches encoder. Keep source mapping, safepoint IDs and unwind markers as metadata attached to stable instruction labels.

Legalizer converts verified optimized HIR into supported types/operations and target layout. `opt.expand` does the type- and operation-level part on HIR, first in every pipeline (O0 included), so the optimizer and the selectors only see forms the target has; `codegen.type_matrix` checks every opcode with every operand type against the interpreter. Maintain value-to-machine-part mapping for split integers, vectors, aggregates and multi-results. Expand only with equivalent semantics; preserve order of effects and guards. Run ABI classification before lowering calls/returns and establish argument materialization. Use flags directly for comparisons when legal, materialize canonical bool when crossing storage/ABI. Make copies and conversions explicit; do not use host representation as target representation.

Instruction selector starts with deterministic per-op patterns and bounded local combines over single-use DAGs. Declarative patterns specify semantic opcode/type, required features, operand/immediate constraints, cost, resulting instruction(s), clobbers and legal preconditions. Generated matcher tables may replace hand-written dispatch when measured; not a general-purpose pattern compiler dependency. Select cheapest legal candidate with stable tie break; fallback to legalization/helper or structured error, never unchecked opcode substitution. AArch64 fixed instruction widths and immediate/address forms, x86 prefixes/operand sizes/addressing and condition flags have separate encoders/constraints. Maintain target-specific tests for legal and illegal forms. Preserve strict FP and trap behavior before considering FMA fusion, strength reduction or speculative machine scheduling.

MIR may initially retain machine SSA for vregs; explicitly lower block parameters to parallel edge copies, splitting critical or multi-edge paths where required. No sequential overwrite of simultaneously assigned values. Track phi-equivalent incoming uses on edges for liveness until lowered. MIR verification: CFG and labels, class/width, use/def or documented non-SSA form, constraints, instruction capability, implicit clobbers, frame indexes, unresolved pseudos, call signatures and metadata. After allocation verify absence of virtual registers, legal locations, stack alignment, preserved registers, valid copies/branches and encoder legality. At O2 introduce bounded local scheduling over data/memory/control dependencies only if beneficial; never move operations across observable barriers or incompatible exception/trap boundaries.

## 8. Register allocation and frame layout

**Shared groundwork:** build CFG and deterministic block order; compute live-in/live-out using bitsets and reverse worklist, edge copies included; construct intervals with holes and use positions, loop-weighted spill cost, fixed intervals for physical regs, call clobbers and instruction operand constraints. Register banks: GPR, FP/SIMD, masks, flags and later scalable/tile registers, with alias units for overlapping subregisters. Reserve stack/frame/platform/special regs per target. Account for x86 partial-register semantics, AArch64 W/X and V/Q overlap; do not allocate aliases simultaneously for independent live values.

**Fast path O0/O1:** linear scan with active/inactive sets, fixed-register interference and next-use heuristic. Split around calls or constraints when needed, spill to aligned frame slots; rematerialize cheap constants/address forms only when equivalent. Start with a simple correct spill policy and enhance measured hot cases. Handle tied/early-clobber instructions, fixed operands and multi-register values explicitly. Never use arbitrary hardcoded scratch registers that may be live; reserve or scavenge with preservation.

**Size of the work:** liveness and interference must not take time or memory for every pair of block and value; front ends put whole programs into one function. Liveness walks from uses to definitions value by value and is kept as runs of neighbouring blocks; interference questions go to an index by program point.

**Quality path O2/O3:** interval splitting and bounded priority/backtracking allocator with coalescing, hotness-aware spill placement, interference checks, eviction and retry budget. Can share interval and spill infrastructure with linear scan. No requirement to build a global graph-coloring engine. On exhausted budget restart allocation from a valid pre-allocation MIR snapshot using fast path; do not carry incomplete assignments. Quality path is optional until correctness and benefit proven. Os/Oz select allocation strategy by measured size. Register allocation decisions use deterministic ties and function-local scratch.

Parallel copies use a graph-based resolver: emit acyclic moves in safe order; break cycles with a legal scratch reg or spill slot; support reg-reg, reg-stack, stack-reg and stack-stack via scratch, with correct width/class. Treat copies involving subregisters as overlapping locations. Remove redundant copies only with preserved live state. Verify live ranges, call preservation, spills, all use locations and no clobbered live values. Property tests generate interference, cycles and impossible constraints; impossible constraints are errors rather than wrong code.

Frame builder owns locals, addressable allocations, spill slots, saved registers, outgoing args, alignment, dynamic stack rules, return address/link register and metadata. Resolve frame indices only after allocation and ABI requirements; support large-offset expansion and large-frame stack probing as required by platform. Do not assume red zone is universal or use it across incompatible calls/interrupt contexts. Frame-pointer omission only where unwind, debugger, runtime and target rules allow. Prologue/epilogue generated together with unwind records. Tailcall requires compatible return ABI, frame teardown, stack argument relocation and no live frame-dependent storage or cleanup. Fall back to ordinary call only for an optimization candidate, not explicit HIR guaranteed tailcall (reject if impossible).

## 9. ABI and runtime interoperability

Two distinct contracts: public host `libhadron` C ABI (§11) and compiled target ABI (`cc(c)`/`cc(hir)` in HIR). Cross compiler host pointer sizes never determine target ABI. ABI classifier emits typed locations for parameters/results, split/indirect aggregates, hidden sret/by-reference args, alignment, extension rules, stack slots and preserved/clobbered state. Use same classifier for caller and callee, but test against independent C implementations to avoid shared bugs. `opt.aggregates` takes struct values apart before all other passes and marks the pieces that belong together; the classifier then gives such a group registers or stack slots as a whole. Internal `cc(hir)` is private/versioned; default use target register conventions with explicitly defined internal multi-result handling, not public ABI. `cc(c)` only supports representable target signatures; multi-result HIR needs explicit wrapper. No unverified vararg promotion or C++ mangling/exception ABI promise.

| Target | ABI obligations (not exhaustive) |
|---|---|
| AArch64 Linux | AAPCS64, x0–x7 and FP/SIMD arg/result classification, HFA/HVA, indirect result conventions, platform x18 policy, SP alignment, callee-save subsets |
| AArch64 macOS | Apple ARM64 ABI variants, x18 reserved, platform stack argument layout/extension rules, distinct variadic treatment, platform symbol decoration |
| x86-64 Linux | SysV AMD64 eightbyte classification, INTEGER/SSE/MEMORY classes, stack alignment, sret, vararg vector count where applicable, eligible red zone |
| x86-64 Windows | Win64 argument slots, shadow space, nonvolatile GPR/SIMD rules, aggregate passing, vararg FP duplication, stack probing and SEH unwind |

Normative platform sources are listed in §17; table is a checklist, not a replacement for specifications. Pin reviewed versions and fixtures as each target lands. Start scalar calls, stack args, indirect calls and simple globals, then aggregates, varargs, tailcall, TLS, debug and unwind. C interoperability includes independently compiled caller/callee, negative mismatches, many args, caller/callee-save, struct alignment/padding, mixed types, function pointers, shared-library visibility and platform symbol names. Run actual target tests; cross object inspection is insufficient.

**Runtime neutrality:** no mandatory language runtime/GC. Explicit HIR runtime calls support manual/ARC/non-moving GC; never discard destructors, free/retain/release or callbacks based on name. Minimal compiler helpers are target-specific and linked only when needed. Runtime extensions require complete HIR contracts before enablement (HIR §9.2). **Stack maps:** the type of a call with `roots` says so (`types.internSafepoint`); its last operands and results are the roots, so passes that copy a call keep them. The selectors store the roots into frame slots shared by all calls of the function (`mir/roots.zig`), put the slots on the call as operands and load the results from them; a reference that goes from call to call stays in its slot. No root is ever in a register at a safepoint. The emitters record frame size, place of the return address and slot offsets, all from the stack pointer at the call; `codegen/stack_map.zig` writes one versioned chunk per object: ELF `hadron_gcmap` (tied to its code by `SHF_LINK_ORDER`, so `--gc-sections` keeps both or none), Mach-O `__TEXT,__hadron_gcmap` (live support), COFF `.hgcm$m`. The return addresses are relative to the record, so the section is read-only and needs no work by the loader. The frames can be walked with this section alone. `include/hadron_gcmap.h` is the public description and a reader; Hadron's own static linker defines the marks around the section that it asks for. The measurement backend (`targets/x86_64/codegen.zig`) refuses roots. NFE/JIT code metadata must live as long as executable code and be registered/unregistered with runtime before entry/after quiescence.

Unwind support: emit correct platform frame/unwind metadata (DWARF CFI, compact unwind where applicable, Win64 pdata/xdata), separate basic stack walking from language exception handling. The emitters record how the frame changes from instruction to instruction (`codegen/unwind.zig`); one table per function is written by default and left out with `--no-unwind-tables` or `HC_EMIT_NO_UNWIND_TABLES`. On Mach-O ARM64 only functions without saved registers fit the compact form, the others get DWARF. `invoke`, personalities and exception-state syntax remain reserved until HIR defines them. No language exception crossing non-unwind boundaries. Unwind/callsite tables finalized after code layout, relocatable object records or JIT registration as applicable. Line tables: a module with `loc` (HIR §2) gets them by default; `--no-line-tables` and `HC_EMIT_NO_LINE_TABLES` leave them out. The location is an id beside each HIR instruction (`Function.inst_locs`) and each MIR instruction (`MFunction.locs`), both allocated only for modules that use it; passes name the instruction they work for (`workFor`, `madeFor`). `codegen/lines.zig` writes DWARF 4 for ELF and Mach-O, CodeView for COFF. An instruction without a location counts to the one in front of it in its block. Variable locations and inlining metadata are planned optional non-semantic outputs; keep valid through relocation/optimization or mark unavailable, not fabricated locations. Custom CC, TLS models, coroutine switches, patchpoints and inline assembly must have explicit target ABI/clobber/state contracts and HIR extension gates. Inline assembly is not an excuse to introduce a mandatory external assembler; internal supported parser/encoder or clear rejection.

## 10. Direct encoding, object writers and linker

### 10.1 Encoder and image model

Own binary instruction emission from the first native backend; assembly printer/disassembler is optional diagnostics only. Target encoder receives fully allocated legal MIR plus symbolic fixups and emits target bytes. Test against ISA manuals and independent assembler/disassembler goldens in development, not in product pipeline. AArch64: pack checked instruction fields, signed/scaled immediates, branches and literal/address materialization; x86-64: bounded prefix/REX/VEX/EVEX as enabled, opcode, ModRM/SIB, displacement/immediate, legal register/size forms, branch length. Reject reserved/unsupported encodings. Never emit a placeholder encoding for an unavailable instruction.

Shared `EncodedImage`: sections (kind/name/flags/alignment/bytes or zero-fill size), symbols (ID/name/binding/visibility/section/offset/size), fixups (section/offset/kind/target/addend/width/pair identity), function ranges, source/unwind/stackmap metadata. Explicit target endianness and checked arithmetic for section/file offsets; no serializing Zig struct memory. Resolve only fixups proven local and safe; retain relocations for linker/loader. ISA-specific fixup types define signedness, bit fields, PC basis, scaling, legal addend range and paired rules; format adapter maps to native relocations or rejects unsupported combinations. Handle external calls/data via target relocation/PIC model, not guessed absolute addresses.

Layout order: stable function/block/section order, alignment, branch sizing, constant pools and jump tables; iterate bounded relaxation to convergence, use conservative long branches/veneers/islands when necessary and supported. Never truncate out-of-range relocations or assume arbitrary proximity. Layout changes update labels and metadata; perform final check before writing. For unsupported huge images, fail clearly rather than output broken binary. Object and JIT use same encoded/fixup machinery, with different relocation resolution policies.

### 10.2 Relocatable objects

| Writer | Required baseline | Later extensions |
|---|---|---|
| Mach-O 64 | Header/load commands, segments/sections, symbol/string tables, ARM64 relocations, text/data/zerofill, external symbols | GOT/TLV, unwind/debug, additional relocations/architectures |
| ELF64 | ELF header, section headers, shstrtab/strtab/symtab, target relocation sections, text/rodata/data/bss, symbol ordering | TLS, GOT/PLT, groups, unwind/debug, extended indexing |
| COFF | File/section headers, relocation and symbol/string tables, long names, section flags, external definitions | COMDAT, import libraries, unwind/debug, bigobj if needed |

First native milestone must emit actual relocatable object bytes directly; first target Mach-O ARM64, then ELF/COFF in P0. Object writes via shared bounded byte writer with alignment, endian, patch and size-check helpers. PIC and relocation capabilities advertised separately; static/absolute baseline may be restricted. Code for an ELF shared library is an emission option (`--pic`, `HC_EMIT_PIC`): addresses of exported and extern symbols come from the GOT; replacing an exported definition from outside is not supported. Mach-O and COFF code needs no option. Distinguish local/extern/export binding, target symbol decoration and visibility. Section permissions avoid executable data by default. Golden fixtures inspect independently (e.g. platform `otool`, `readelf`, `llvm-readobj` when available), link with native system tools and execute; test unresolved symbols, addends, overflow, local/external pairs, empty/BSS sections and multiple objects. Optional reference tools must not be mandatory normal build dependencies.

### 10.3 Linking progression

- Stage A: Hadron emits relocatable objects; explicit platform linker adapter with configured executable/sysroot/SDK/args. No shell interpolation of user values; capture exit/diagnostics. `--emit=obj` never invokes linker or assembler. If platform linker missing, object output still usable; executable request fails with actionable diagnostic. Link command lines and dependencies inspectable. Do not discover host SDK for unrelated target without explicit configuration.
- Stage B: own archive writer/reader with deterministic member metadata and target symbol indexes; begin internal static linker for constrained supported format/target: read validated sections/symbols/relocs, archive extraction, symbol resolution, section layout, relocation application, executable headers and minimal entry/startup contract. Reject unsupported weak/COMDAT/TLS/dynamic features until implemented. No arbitrary execution of input objects while linking. Support freestanding images or explicit runtime/startup files; object alone does not provide libc/startup.
- Stage C: expand dynamic/shared linking by platform, imports/exports, GOT/PLT or equivalent, dynamic relocations, loader records, TLS, section GC, visibility/weak rules, platform signing/deployment constraints. Not a promise of full ld/lld parity. Platform linkers remain supported for unimplemented features, explicitly selected or policy-controlled with visible reporting. No hidden fallback in object-only or dependency-free mode. Internal linker advances independently of P0 native code quality; don't block compiler usefulness on replacing every OS linker feature.

Every linker reader validates input sizes, indexes, string termination, section overlaps, relocations, archive recursion and resource budgets; reject malformed inputs before allocation/write. Never apply unchecked fixups. Deterministic build IDs/timestamps if emitted. Preserve exact runtime helper dependency list. SDKs/system libraries, signing, OS loader and GPU driver may still be required; no blanket claim of universal zero dependencies.

## 11. Universal SDK and public C ABI

Public API is first-class from the interpreter milestone. Build CLI plus `libhadron` static/shared artifacts and C headers from one Zig core. Host SDK binaries contain the supported core; consumers do not need Zig, Cargo, LLVM or an assembler installed. Ordinary host C runtime/OS dependencies are documented per artifact. Public header is valid C (C11 baseline) and C++ with `extern "C"`; fixed-size integer/status types, opaque pointers, explicitly versioned structs and callbacks. No Zig slices/errors/optionals, language-specific layout, exported generics or native exceptions. Public symbol prefix `hc_`, types `hc_*_t`; one export list per platform. ABI independent from HIR file version and compiler release. Internal Zig modules remain private.

### 11.1 Lifetime, ownership, version and thread safety

- Context owns allocator, limits, error collection/config and child handles; module owns HIR; target immutable and context-associated; builder is module-associated; output/image/code handles have explicit ownership. Distinguish borrowed input slices (only for call unless documented) and owned outputs; no client frees Hadron memory with arbitrary `free`. Lengths in bytes, UTF-8 names/diagnostics with explicit length. Use uint64_t lengths at ABI boundary and checked conversion to host sizes. Buffer copy-out or owned handle/accessor/release, one rule per output. No returned borrowed pointer to transient stack data.
- Create/destroy pairs; success publishes valid handle, failure clears output and rolls back. Destroying context with live children returns busy (or explicit documented teardown policy; choose busy baseline). Destroy modules only after dependent builder/snapshot handles released. Public API requires live handles from correct library instance; raw dangling/forged C pointers are caller violations, not promise of arbitrary-pointer validation. Validate null, kind/owner, revision and sizes for valid handles; stale logical IDs rejected. Do not dereference unknown handles just to claim memory safety.
- Status is signed fixed-width code, `0` success, named error constants for invalid input, verification, unsupported feature/target, OOM, resource limits, busy/stale, I/O and internal errors. HIR trap is execution result category distinct from API failure. Diagnostics per operation or context-owned snapshot with explicit lifetime and deterministic ordering. Avoid global last-error state. Zig error unions map at boundary; input failure never panics. Internal fatal bugs must not masquerade as success or recoverability. Callbacks must not throw/panic/longjmp across ABI.
- ABI major/minor query and runtime feature/capability query; options structs start `struct_size` and version, fixed layout/field types, zero defaults, forward-tail handling specified. Validate known prefix and required fields. Append compatible fields/functions only; never reorder fields or change signatures within a stable major. Pre-1.0 ABI is versioned but may break only with explicit bump/migration. Once 1.0 stable, compatibility tests and symbol manifests gate releases; library SONAME/install name/DLL policy tracks ABI major. `hc_get_abi_version` and basic error API remain minimal bootstrap surface.
- Independent contexts usable concurrently. Baseline mutable handles are thread-confined or externally synchronized; no same-context concurrent mutation/compile until specified. Immutable snapshots may be shared internally with lifetime retention. Reentrant callbacks prohibited on same active context unless explicitly safe. Allocator callbacks include user data, size/alignment and paired free; allocation failure handled. Define callback threading, reentrancy and lifetime in header. No global mutable allocator. Public API does not rely on TLS last-error for correctness.

### 11.2 API shape (design, not existing symbols)

```c
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif

typedef int32_t hc_status_t;
typedef struct hc_context hc_context_t;
typedef struct hc_module hc_module_t;
typedef struct hc_target hc_target_t;
typedef struct hc_buffer hc_buffer_t;
typedef struct hc_diagnostics hc_diagnostics_t;

typedef struct {
    uint32_t struct_size;
    uint32_t version;
    uint64_t max_input_bytes;
    uint64_t max_ir_values;
    /* ... every limit of core/limits.zig, see include/hadron.h */
} hc_context_options_t;

uint32_t hc_get_abi_version(void);
hc_status_t hc_context_create(const hc_context_options_t *opts, hc_context_t **out);
hc_status_t hc_context_destroy(hc_context_t *ctx);
hc_status_t hc_module_parse(hc_context_t *ctx, const uint8_t *bytes,
    uint64_t len, hc_module_t **out, hc_diagnostics_t **diag);
hc_status_t hc_module_verify(hc_module_t *mod, hc_diagnostics_t **diag);
hc_status_t hc_target_create(hc_context_t *ctx, const uint8_t *triple,
    uint64_t len, hc_target_t **out);
hc_status_t hc_emit_object(const hc_module_t *mod, const hc_target_t *target,
    uint32_t opt_level, hc_buffer_t **out, hc_diagnostics_t **diag);
hc_status_t hc_buffer_view(const hc_buffer_t *buf, const uint8_t **data, uint64_t *len);
void hc_buffer_destroy(hc_buffer_t *buf);
void hc_diagnostics_destroy(hc_diagnostics_t *diag);
hc_status_t hc_module_destroy(hc_module_t *mod);
void hc_target_destroy(hc_target_t *target);

#ifdef __cplusplus
}
#endif
```

Illustrative minimal naming/layout; finalize actual complete header with tests at assigned milestone, no claim these functions exist. `hc_get_abi_version` packs major in high 16 bits/minor in low 16. `diag` optional out handle (caller initializes/release existing before reuse); views valid until owner released. Add diagnostics enumeration, status names, target/features, typed builder (create function/block/value, append schema-checked op, finalize), format/serialize, interpreter execution, optimize and embedded JIT/NFE/GPU interfaces in compatible increments. Keep ergonomic one-call text path and bulk builder APIs to avoid per-op FFI overhead. No public dependence on internal IDs' layout. Native builder, parser and binary decoder use same verifier and semantics. `hc_emit_object` should consume a verified snapshot or verify on entry; optimization on private copy by default, explicit optimize operation returns/publishes a new revision.

SDK distribution: `bin/hadron`, `include/hadron.h` (+ domain headers as implemented), `lib/libhadron.{a,so,dylib}` or Windows `.lib/.dll`, schemas/examples, license and machine-readable capability manifest. Provide ready-built host/arch packages and checksums. Minimal official binding examples for C, Zig, Rust, Python, Go, C++ and later other FFI consumers; no hand-maintained divergent semantic APIs. Generate wrappers from public header where practical; binding-specific packaging cannot become core prerequisite. Test C/C++ and at least one independent foreign consumer early, then Zig/Rust/Go/Python across P0. Static and dynamic linking smoke tests, no consumer Zig toolchain. FFI is universal where a language has a compatible native C interface; restricted environments can use CLI/text/binary protocol rather than promise every VM loads native libraries.

## 12. CLI, agent protocol and serialization

CLI is thin shared-API/core client; no second compiler implementation. Stable command families as capabilities become available: `verify`, `format`, `run --engine=interpreter|jit|nfe`, `build --emit=obj|exe|asm|hir|...`, `optimize`, `inspect`, `explain`, `compare`, `reduce`, `schema`, `targets`, `target-info`, `cpu-features`, `benchmark`. Explicit `--target`, `--cpu`, feature policy and optimization level. Text output human-readable; `--json` versioned structured envelopes, no ANSI, deterministic ordering; stdout reserved for requested data, diagnostic stderr/structured error policy documented. Binary output never mixed with logs. Exit status nonzero on error; distinguish verification, unsupported, trap and resource cancellation. Help/schema reports implemented capabilities, not design backlog. No automatic network, AI service, tool installation or shell invocation beyond explicitly selected platform link adapter.

Agent workflow: `schema` filters by op/type/domain/target, exports JSON grammar constraints, examples and semantic references; `inspect` scoped function/block/value/use-def/effects/capability; `explain` pass remarks/cost and missed reasons; `format` canonical text; `compare` structural diff or explicit semantic validator mode (not interchangeable); `reduce` bounded failure-preserving minimization with reproducible seed/oracle. Default outputs bounded; support pagination or explicit limits for large modules. Stable diagnostics include HIR §12 fields and actual capability errors. Suggestions not silent fixes to signedness, provenance, FP or ABI. CLI commands and SDK return consistent diagnostic codes. No MCP or model required; optional integration can wrap same interfaces later.

Patch protocol: versioned JSON envelope with module identity, base revision and canonical content hash, ordered bounded operations and stable locators (function/block/value/instruction or handle+revision). Operations include add/remove/replace instruction, rewire use/edge, insert/split block, add/change block args as appropriate. Typed operands and attributes follow schema, not arbitrary source snippets or code execution. Resolve all references and apply transaction on staged module; reject stale revisions, bad refs, resource limits or invalid final verification; return structured diagnostics and unchanged original. Successful commit publishes new revision/hash and remap of changed IDs. Structural verification never proves semantic equivalence: `compare --semantic` only claims supported-domain validation, with unknown separate. Agent rewrite evaluation uses proofs or reviewed preconditions plus differential tests and benchmark; no arbitrary generated code executed on host without isolation.

Binary HIR: canonical little-endian encoding independent of host, explicit magic/version/semantic version, extension set and target constraints, section lengths/IDs, bounded tables for strings/types/symbols/functions/blocks/inst/operands/metadata. Exact wire header/sections finalized before enabling format, per HIR §12. No Zig pointers, raw struct dumps, unsafe memory mapping or unstable hashes. Canonical order and stable opcode IDs; decode validation before publication; unknown required section/version reject, optional non-semantic section may skip by length. Fuzz decoders, truncation/overflow/duplicate refs, compatibility fixtures. Binary cache is versioned separately from external SDK ABI.

## 13. JIT and executable-memory services

JIT uses ordinary verified HIR -> selected/allocated MIR -> EncodedImage, then an in-memory loader instead of object/link pipeline. Initial host-only, single architecture, no speculative profiling or tiering requirement. Resolve symbols through explicit resolver with signature/CC contract; missing symbols fail before publication. No automatic process-wide lookup in restricted mode. Allocate sections with appropriate permissions/alignment, check and apply relocations, resolve branch range via supported thunks or reject, synchronize instruction cache and publish immutable entrypoint only after complete success. Code handle retains imports, runtime metadata and memory until all executions quiesce; never free or modify live code. Separate code/data pages and maintain W^X (write then executable, never permanently RWX); use OS-supported JIT mechanisms, e.g. Apple MAP_JIT and required entitlements/thread write protection where applicable, Windows protection/cache APIs, POSIX mmap/mprotect. Exact platform policies and hardened runtime checks are capabilities, not optional security bypasses. iOS and other restricted environments may support AOT only. No foreign-architecture native execution.

Entry interface: typed compiled function handle with signature metadata, explicit invocation wrapper for supported C ABI types, optional raw entry pointer for trusted embedders with lifetime and exact ABI contract. Raw pointer cannot be an untrusted execution API. Traps need documented engine/runtime handling; no universal safe recovery via arbitrary signal handling or longjmp across frames. Use controlled invocation stubs, explicit result/trap protocol or process isolation as supported. Untrusted HIR: bounded interpreter with no arbitrary FFI or isolated worker with OS-enforced resource limits and restricted permissions; verifier alone is not sandboxing. JIT cache keyed on verified HIR/target/options/ABI and resolver/runtime identity. No cached raw process addresses across sessions. Code publication is atomic, cache eviction retains live handles, code size bounded. Tiering and patchpoints are optional later extensions with safe synchronization and metadata support; no mandatory profiling warm-up.

## 14. NFE — Native Fragment Execution (experimental)

NFE aims to minimize startup/compilation latency using pre-encoded native fragments and bounded composition without profiling-based warm-up, while executing native code with preserved register continuity. Related copy-and-patch/stencil techniques are prior art; originality and performance must be demonstrated, not asserted. NFE is an alternative native execution path, not a new HIR semantic mode, not zero work at runtime, and in implementations that emit executable code at runtime it is a form of JIT-family compilation. No obligation to outperform ordinary baseline JIT before measured evidence.

### 14.1 Fragment library and contract

Build versioned fragments offline/at SDK build using Hadron's own legalizer/selector/encoder or explicit reviewed native templates, not external compiler required at execution. Start with simple integer/branch/call operations on host AArch64, then x86-64 and vector capabilities as validated. Every variant describes semantic opcode or bounded pattern, supported types/features/FP modes, byte template, input/output register and stack locations, alias units, scratch/clobbered regs and flags, live-through values, stack delta/alignment, relocation/patch slots (field/width/range/kind/PC basis), effect/trap behavior, branch/exit kinds and metadata obligations. Fragments are immutable data, not arbitrary externally supplied native code. Validate generated tables, patch fields, encoding and target compatibility. No raw user-specified patch offset accepted. Use stable fragment IDs, version and content hashes.

### 14.2 Planner, continuity and fusion

1. Verify HIR, normalize supported patterns, run cheap analyses (CFG, liveness, uses, effects, target legality) and optional bounded O1-like cleanup; retain correct original semantics and defined traps.
2. Select legal fragments in deterministic order using target feature, semantic mode, operand shape and a bounded cost model (bytes, copies, spills, branches, setup). Choose a small set of pre-encoded register variants, not exponential permutations. Partition into basic-block or bounded straight-line regions; loops and joins use explicit contracts.
3. Assign registers with a lightweight local planner plus explicit boundary locations. Keep a value in its existing physical register when compatible with next fragment's input and no intervening clobber; otherwise legal parallel moves/spills/reloads. Track live-through values and overlapping register units, flags, stack slots, call clobbers and stack alignment. At joins choose canonical incoming locations, split edges if necessary; loop backedges reconcile state. Calls/safepoints/fallback boundaries use ABI and runtime contracts, not implicit preservation.
4. Fuse only prevalidated patterns or shared selector-generated bounded regions with explicit equivalence proof/preconditions (e.g. arithmetic and comparison chain). Fusion must preserve strict FP rounding, canonical NaN, traps, effects, memory order and provenance. Never fuse into FMA without permission or treat trap instructions as pure. Use deterministic budget; unsupported fusion remains ordinary fragments.
5. Layout chosen templates, bridges and entry/exit stubs; copy bytes to writable buffer, apply checked fixups, direct-chain control transfers within range, or use validated thunk/indirect transfer. Resolve external calls via common loader; no runtime dispatch per operation where direct chaining is legal. Patch before executable publication; maintain W^X and cache sync through §13. No unsafe self-modifying code.
6. Validate composed machine state contracts, branch/fixup targets, stack balance and metadata. Publish only complete executable code. Fall back to ordinary baseline native codegen when unsupported region/feature or budget prevents correct composition. Start with whole-function fallback (simpler correctness); mixed fragment/compiled region fallback requires explicit live-in/out mapping and metadata. Report fallback frequency and reason; do not silently call everything NFE when most code was compiled normally. If neither path supports semantics, return structured error.

Cache only relocatable fragment plans/images and versioned descriptors across runs, not raw host pointers. Cache key includes fragment library version/hash, compiler/HIR semantic version, normalized target/CPU features, options, ABI and runtime contract. Resolved symbols rebound at load. Reclaim executable memory only after quiescence. Measure cold process startup, parse/verify, planning, copying/fixups, publication, first invocation, repeated runtime, peak memory, code bytes, native fragment coverage, bridge/spill rate and fallback rate. Compare interpreter, baseline JIT, copy-and-patch reference if available, AOT and NFE using equal input/semantic scope. Differential tests cover cross-fragment register cycles, calls, branches, traps, vector splits, relocations, unsupported fallback and lifecycle. NFE is opt-in experimental until these gates pass. No native safety claim beyond actual execution isolation.

## 15. GPU pipeline and device interoperability

GPU input is explicit HIR kernel/device domain (HIR §10); no automatic arbitrary CPU offload. Lower through GIR: typed SSA with address spaces, resource handles, invocation IDs, memory scope/order, barriers, uniformity, structured control-flow information and device capability. Reuse target-independent analysis only where SIMT semantics permit. Do not hoist memory ops across barriers or speculate divergent effects. Separate CPU vector lanes from SIMT invocation/subgroup lanes. Run dominance/CFG, resource-layout and domain verification; transform reducible control flow into legal structured regions with merge/continue targets; reject unsupported irreducible control rather than fabricate semantics. Uniformity analysis conservative; no divergent barrier insertion. Address-space conversion and resource bindings explicit, no host pointers as GPU buffer handles.

SPIR-V compute first: emit binary words directly using versioned Khronos grammar tables, deterministic result IDs, types/constants, entry point/execution modes, decorations/bindings and layout, capabilities/extensions, memory model, functions and structured control. Validate against selected Vulkan environment (not generic SPIR-V alone), negotiated device features, descriptor layout, limits, alignment/stride, FP and atomic semantics. Produce compact resource reflection (entry, binding/group, access, size/alignment/layout, workgroup size, capabilities and specialization constraints); host runtime uses it to validate dispatch and manage synchronization. No driver dependency to emit SPIR-V; actual execution requires appropriate runtime/driver. Optional SPIRV-Tools validator and device tests are development gates, not core library dependency. Use independent CPU reference kernels for valid data-parallel cases and device comparison with HIR-defined error model; concurrency/barrier correctness needs specialized cases.

MSL, PTX, WGSL later output source/IR with explicit environment contracts, not pretend vendor native binaries. Apple Metal compiler, CUDA driver/toolchain and WebGPU implementation may perform final device lowering. GPU execution API may begin as emission/reflection only; device allocation, upload, dispatch, synchronization and ownership belong to explicit host adapter or user's runtime. No hidden GPU initialization during compiler API usage. Subgroups, image/texture/sampler, graphics stages, cooperative matrices, low precision, ray tracing and mesh shaders are extensions with semantic and device tests before enabling; strict HIR FP/traps unsupported by device must be rejected or equivalently legalized, never silently relaxed. GPU graphics and native vendor ISA emission remain separate longer-term work, not prerequisites for CPU backend.

## 16. Parallel compilation, caching and budgets

Start serial, deterministic function-local compilation. Later freeze module-wide types/symbols/effect summaries and distribute independent verified function snapshots to bounded worker pool; each worker has private scratch allocator, result image and diagnostics. Inlining/interprocedural passes run on coherent module revisions before parallel lowering or explicit dependency scheduling. Merge functions, sections, symbols, metadata and diagnostics in canonical order independent of scheduling. No global mutable pass state; cancel/join workers and clean up on failure. Thread count configurable, no oversubscription; compare one-thread and multi-thread output bytes.

Content-addressed function cache uses canonical HIR body plus relevant global/type/signature/layout, external contracts, inlining dependencies, runtime helper versions, compiler/schema/ABI, target/CPU/features and optimization options. Do not key only on function text. Cache relocatable encoded function images or verified IR, never raw pointers or process-local code. Validate version, lengths, digest and trust boundary before reuse; untrusted native cache content must not execute simply because hash matches. Local cache opt-in or explicitly configured, bounded size/eviction and atomic writes. Cache misses correctness-equivalent; stale entries invalidated. Measure cold and warm separately; parallelism and caching never hide baseline compile latency. Incremental module invalidation follows dependencies, not timestamp alone.

The limits on a module (`core/limits.zig`) can all be set, by `hc_context_options_t` and by `--max-<limit>=<N>`, and what exceeds one says its name and value (`HIR-E010`, `HIR-E001` for the input): the structure that refuses to grow records which (`limit_hit`, read with `Module.limitHit`), also inside a pass. Resource limits configurable per context: input bytes, nesting, IR values/blocks/types, vector lanes, allocations, pass work/growth, emitted image bytes, relocations, diagnostic count and interpreter steps. Checked arithmetic before allocation/offset; errors distinct from HIR traps. Stable resource limits form part of compile options when relevant. Avoid unbounded recursion, adversarial hash collision cost and pathological optimization. Fuzz parser, decoder, verifier, encoder/relocation writer, linker reader and public API sequences. No global installation or network needed to build/test core.

## 17. Acceptance and performance methodology

Architecture gates complement HIR §13 and AGENTS.md; actual tasks, thresholds and status live in ROADMAP.md. No module advertised complete merely because its interface exists.

| Component | Minimum evidence before capability is advertised |
|---|---|
| Core / interpreter | Round-trip, negative verifier, defined arithmetic/memory/trap fixtures, target layout and resource limits |
| Optimizer | Differential tests, explicit edge cases, no weakened semantics, bounded growth, pass timing, proof status where applicable |
| Native CPU | Independent encoding goldens, actual execution, register allocation stress, C ABI both directions, stack/frame/relocation tests |
| Object/link | Independent format inspection, successful external linking and execution, malformed input and overflow rejection, cross-emission distinct from cross-execution |
| SDK | C/C++ and foreign FFI smoke tests, static/shared artifacts, ownership/errors/ABI manifests, no consumer Zig requirement |
| JIT/NFE | Engine differential tests, permission and cache synchronization, metadata and lifetime/fallback correctness, measured cold/warm latency |
| GPU | Environment validation, resource/domain tests, hardware execution where available; unavailable hardware reported rather than inferred passed |
| Agents | Schema consistency, patch rollback, diagnostic stability, token/validity/semantic accuracy and repair measurements on same task set |

Measure compile latency and throughput (parse/verify, optimize, legalize/select, allocate, encode, object/link separately), CPU runtime, peak memory, emitted bytes, startup and JIT/NFE phase breakdown. Benchmark representative scalar, branches, calls, memory, loops, SIMD/math, concurrency/runtime and GPU as support lands; include compile-heavy large generated functions and tiny scripting tasks. Pin target/features, semantics, versions, flags, input, cache state, thread count, timing scope and hardware. Compare LLVM -O2, Cranelift and QBE only for equivalent supported workloads/semantics; distinguish strict NaN/trap overhead and any permitted FP relaxations. Use repetitions, median and dispersion, report per-case results and aggregate ratios with stated method (geometric mean of positive normalized ratios where appropriate). No cherry-picked single kernel or unsupported-target extrapolation. O1 Cranelift-class and O2 LLVM-class quality are engineering objectives; actual numeric release gates specified in ROADMAP.md, never measured claims without runs. Prefer simple measurable algorithms before advanced optimizations. Preserve reproducible fixtures and minimized wrong-code regressions.

### Platform reference register (external specifications, not mandatory dependencies)

Use authoritative target specs at implementation time; pin exact revision in source/tests or machine-readable target data. These are reference starting points, not a declaration that all variants were reviewed or implemented.

- Arm ABI specifications (AAPCS64, AAELF64, related ABI documents): https://github.com/ARM-software/abi-aa/releases
- Apple ARM64 ABI: https://developer.apple.com/documentation/xcode/writing-arm64-code-for-apple-platforms
- AMD64 System V psABI: https://gitlab.com/x86-psABIs/x86-64-ABI
- Microsoft x64 calling convention: https://learn.microsoft.com/en-us/cpp/build/x64-calling-convention
- Microsoft PE/COFF format: https://learn.microsoft.com/en-us/windows/win32/debug/pe-format
- Khronos SPIR-V registry/spec and Vulkan environment: https://registry.khronos.org/SPIR-V/ and https://registry.khronos.org/vulkan/

Do not copy externally licensed tables or code without checking license compatibility and notices. For additional target/ISA, object-format, unwind, memory-model and OS executable-memory specifics, consult and pin authoritative specifications when the corresponding milestone begins. A reference link is not a substitute for conformance tests.
