# Hadron — HIR Core Specification

**Status:** Design baseline for implementation | **IR version:** 0.1 (pre-stable) | **Authority:** HIR observable semantics, syntax and validation

HIR (Hadron Intermediate Representation) is Hadron's language-independent, typed, block-parameter SSA. It is a low-level compiler IR, not a source language, VM bytecode, sandbox, or particular language's runtime. The same HIR semantics apply to the reference interpreter, AOT, JIT and experimental NFE. GPU kernels use an explicitly restricted execution domain. Read only the sections relevant to the current task; see `AGENTS.md` for engineering rules, `ARCHITECTURE.md` for implementation and ABI lowering, `ROADMAP.md` for actual feature availability.

## Section index (read selectively)

| Task | Sections |
|---|---|
| Parser, builder, verifier | §2–4, §12 |
| Arithmetic, conversions, constant folding | §5, §11 |
| Memory, aliases, effects, atomics | §6–7 |
| SIMD and vectorizer | §5, §8 |
| ABI, calls and language runtime | §3, §9 |
| GPU | §10 plus applicable core rules |
| Agent tooling, interchange, tests | §12–13 |

## 1. Design contract and capability tiers

- One canonical textual form, deterministic parse/print, explicit operations, local type inference, no implicit conversions or hidden allocations. Block parameters replace phi nodes.
- No `undef`, `poison`, implicit overflow assumptions, implicit fast-math or optimizer-invented alias guarantees. Legal HIR is not necessarily memory-safe or safe to execute on a host.
- Prefer a small orthogonal opcode vocabulary parameterized by type and semantic modifiers. The initial design budget is approximately 96 core opcode families, not a hard cap or a promise that all extensions ship together. Target intrinsics must not pollute portable operations.
- CPU scalar/vector semantics are portable across supported targets. Layout, ABI, machine features, native address width and endianness are explicit compilation context. Never specialize to the build host accidentally.
- Distinguish **core**, **extension** and **target capability**. Core is the baseline contract; extensions have versioned semantics and may require legalization or runtime helpers. A recognized operation can be unavailable on a particular target or release. Reject unsupported features with a structured diagnostic; never silently substitute inequivalent behavior.
- Initial implementation subset: scalar integers through i64, bool, f32/f64, basic control flow, calls, globals, pointers and memory. Later milestones implement wider numbers, SIMD, atomics, runtime metadata, GPU and other extensions. This document specifies the design, not current implementation status.
- An extension whose detailed semantics are not yet specified is reserved, not executable. Neither a parser accepting a token nor a placeholder in a schema constitutes support. Add normative semantics and tests to this document/schema before enabling it. No additional design Markdown files.

## 2. Textual syntax and modules

### 2.1 Canonical syntax

```hir
hir 0.1
module @example

func @sum(%n: i64) -> i64 {
entry:
    jump loop(0, 0)
loop(%i: i64, %acc: i64):
    %more = icmp.ult %i, %n
    branch %more, body, exit(%acc)
body:
    %next = add %i, 1
    %total = add %acc, %i
    jump loop(%next, %total)
exit(%result: i64):
    ret %result
}
```

- UTF-8 input; identifiers are ASCII initially: `[A-Za-z_][A-Za-z0-9_.$]*`. `@` names module symbols, `%` names SSA values, `^` is not used. Block labels are bare identifiers in function scope. Generated names are ordinary valid identifiers. Keywords are case-sensitive; identifiers following sigils may match keywords.
- `;` starts a comment outside a quoted string and ends at newline. Newlines and indentation aid readability; whitespace does not change semantics. Instructions have schema-defined arity and operand grammar, so line endings are not needed to disambiguate valid instructions. Optional attributes and variable lists use explicit delimiters.
- `hir MAJOR.MINOR` is mandatory and first. `module @name` is mandatory. Optional `requires [feature, ...]` declares IR extensions; optional `target "triple"` constrains compilation to a target, not a host default. CPU feature constraints are separately supplied by the target configuration. An incompatible explicit target is an error.
- Declarations include named types, globals, external declarations, functions and kernels. No textual macro expansion, includes, preprocessor or arbitrary code execution in the parser. Source frontends may implement those features independently.
- Symbol definitions may be referenced forward. Local SSA forward references are permitted syntactically but must satisfy dominance. Name collisions in each namespace are errors; do not overload global symbols by signature. Functions, globals and kernels share a symbol namespace. Named types use a separate namespace.
- A function signature defines parameter and result types. `void` means zero results; multiple results are written `(i64, bool)`. Multiple SSA results are written `%value, %flag = ...` and multiple return operands `ret %value, %flag`. No implicit tuples or hidden structure return semantics at the HIR level.
- Attributes use brackets after the signature or declaration, or at the end of an instruction if the opcode schema permits them: `[cc(c), export]`, `[align(16)]`. Unknown semantic attributes are errors. Non-semantic metadata is schema-versioned and cannot change execution behavior. The printer orders attributes canonically.
- Integer literals: decimal or `0x` hexadecimal, optional leading `-`. A literal must fit the context width (negative values use signed range; nonnegative values use unsigned range); it denotes that bit pattern. No silent truncation. `true`/`false` are bool literals. Floating literals are decimal with a decimal point or exponent, `inf`, `-inf`, `nan`, or `bits<T>(0x...)` for an exact representation. Decimal conversion uses correctly rounded nearest-even at the contextual FP width; preserve signed zero. `nan` denotes the canonical quiet NaN. `null` requires pointer context. Explicitly typed constants use `const.T literal`.
- Literal types are inferred only from the consuming instruction's fixed signature, a typed operand, a destination block/function signature, or explicit type parameter. Ambiguous literals are rejected. `%r = add 1, 2` is invalid; `%one = const.i32 1` then `%r = add %one, 2` is valid. No numeric promotion or pointer/integer coercion.

### 2.2 Structural grammar (EBNF outline)

The authoritative machine-readable opcode schema defines instruction-specific operand layouts, type parameters, attributes and result counts. This grammar defines the outer structure; do not implement a permissive catch-all operand parser.

```ebnf
module      = "hir" version "module" global-id [ requires ] [ target ] { declaration } ;
requires    = "requires" "[" feature { "," feature } "]" ;
target      = "target" string ;
declaration = file-decl | type-decl | global-decl | extern-decl | function | kernel ;
file-decl   = "file" number string ;
type-decl   = "type" global-id "=" type ;
global-decl = "global" global-id ":" type [ attributes ] "=" initializer ;
extern-decl = "extern" "func" global-id ( signature | variadic ) [ attributes ]
            | "extern" "global" global-id ":" type [ attributes ] ;
function    = "func" global-id signature [ attributes ] "{" block { block } "}" ;
kernel      = "kernel" global-id "(" [ params ] ")" [ attributes ] "{" block { block } "}" ;
signature   = "(" [ params ] ")" "->" results ;
variadic    = "(" [ params "," ] "..." ")" "->" results ;
params      = param { "," param } ;
param       = local-id ":" type [ abi-ext ] ;
result      = type [ abi-ext ] ;
results     = "void" | result | "(" result "," result { "," result } ")" ;
abi-ext     = "[" ( "signext" | "zeroext" ) "]" ;
block       = identifier [ "(" params ")" ] ":" { instruction } terminator ;
edge        = identifier [ "(" operand { "," operand } ")" ] ;
instruction = [ local-id { "," local-id } "=" ] opcode schema-operands [ attributes ] ;
terminator  = "jump" edge | "branch" operand "," edge "," edge
            | "switch" operand "," edge "," "[" cases "]"
            | "ret" [ operand { "," operand } ] | "trap" trap-code
            | tailcall | invoke ;
attributes  = "[" attribute { "," attribute } "]" ;
```

**Source locations.** `file N "name"` declares a source file under a number of 1 or more, unique in the module; the name has 1 to 4096 bytes and no control characters, with `\\` and `\"` as the only escapes. The function attribute `loc(file, line, column)` says where a function starts. Every instruction and terminator takes `loc(line, column)`, in the file of its function, or `loc(file, line, column)`, last among its attributes: `%q = udiv %a, %b [loc(11, 9)]`. Lines are 1 to 16777215, columns 0 (unknown) to 65535. An undeclared file, or the short form in a function without `loc`, is an error; the declaration may follow the use. Locations are not semantic: they never change results, diagnosed errors or one byte of machine code. A transformation keeps the location of the instruction whose work it does; what stands for instructions from several places has none. An unknown location is never replaced by a guess.

`tailcall` and `invoke` are extensions defined in §9. `switch` cases have syntax `literal: edge`, separated by commas; duplicates after bit-pattern normalization are errors. `schema-operands` is a placeholder for concrete per-opcode grammar, not a token in source. Canonical printing has four-space instruction indent, no trailing commas and one instruction per line. Normalize type spellings, literal spellings and attribute ordering; preserve block order and names unless explicitly normalizing. Stable printing must never depend on hash-table iteration order.

### 2.3 Module symbols and constants

```hir
hir 0.1
module @globals

type @Pair = struct<i32, i64>
global @counter: i64 [align(8)] = 0
global @label: array<3, i8> [readonly] = [65, 66, 0]
extern func @puts(%s: ptr) -> i32 [cc(c)]

func @main() -> i32 [cc(c), export] {
entry:
    %p = addr @label
    %status = call @puts(%p)
    ret %status
}
```

Global initializer forms: scalar literal, `zero` (defined zero/null fields recursively), array/vector `[literal, ...]`, struct `{initializer, ...}`, or `addr(@symbol)` for a compatible pointer relocation. `addr(@symbol, offset)` is the address `offset` bytes behind the start of a global, for example of the text behind the header of a string object: a signed integer literal that fits in 32 bits, also negative or behind the end; the rules of §6.1 for pointer arithmetic outside an object hold for the result, and a platform linker may not be able to represent an address outside the program image. The address of a function takes no offset (`HIR-E021`). Nested aggregate initializers must match exact shape. No implicit dynamic initializer. Padding bytes in static aggregate storage are zero-filled. `readonly` forbids writes; `export` exposes symbol to external linking; default defined symbols are module-local, external declarations are unresolved imports. A global with the attribute `tls` has one instance per thread, which starts with the value of the initializer; `addr` gives the instance of the running thread, valid until that thread ends. Such an address is no constant: `addr(@x)` of a `tls` global in an initializer is a verifier error (`HIR-E021`). A target may limit the alignment (macOS: 16 bytes) and rejects more before emission. Alignment is explicit power-of-two bytes where supplied. An exported global also gets the alignment that C compilers of the target assume for data of another object, where that is more (x86-64: up to 16 bytes). Function/global symbol addresses are distinct typed values (§3). External linker resolution, weak symbols, section placement, visibility extensions and platform name decoration belong to the architecture/ABI contract.

## 3. Types and representation

| Type family | Canonical spelling | Semantics / support |
|---|---|---|
| Boolean | `bool` | Exactly true/false; no implicit integer conversion |
| Integers | `i8`, `i16`, `i32`, `i64`, `i128` | Signless fixed-width bitvectors; signedness belongs to operations |
| FP | `f16`, `bf16`, `f32`, `f64`, `f128` | Binary IEEE-style formats (bf16: 8 exponent/7 fraction bits); f128 is binary128, not x87 extended |
| Pointer-sized integer | `isize` | Target pointer-width bitvector for default data space; resolved before target-dependent legalization |
| Data pointer | `ptr`, `ptr<global>`, etc. | Opaque pointee, explicit memory address space; `ptr` aliases `ptr<host>` |
| Function pointer | `fnptr<(i32, ptr)->i64, c>` | Signature and calling convention included, not interchangeable with data pointer |
| Fixed vector | `vec<4, f32>` | N lanes of one scalar int/FP/bool type; lane order logical 0..N-1 |
| Scalable vector | `svec<4, f32>` | Extension: runtime lane count N times target vscale (§8) |
| Array | `array<16, i32>` | Fixed element count; aggregate, not vector |
| Struct | `struct<i32, f64>` | Ordered fields; target layout with padding |
| Packed struct | `packed<i8, i32>` | No padding between fields; alignment 1; extension |
| Named type | `@Pair` | Structural type alias; no nominal distinction; no recursive by-value types |
| Void | `void` | Zero function results only; never an SSA value or storage type |

Types are immutable, internable and structurally comparable after alias resolution. Aggregate values are immutable SSA values, not implicit references. No zero-lane vectors; vector element type cannot be an aggregate or pointer in baseline. Support any positive fixed lane count within configured limits, legalizing or rejecting by capability rather than rounding the logical width. Array length may be zero. Reject recursive aliases and sizes that overflow target layout limits. All dimensional counts and offsets must be checked before allocation.

### 3.1 Target layout

- Target layout supplies endianness, pointer size/alignment per address space, scalar/vector storage alignment, aggregate layout, ABI and object format. No universal hardcoded x86 layout. HIR layout queries `sizeof.T`, `alignof.T` and `offsetof.T field` return `isize`; they are target-dependent constants, not host-size queries.
- Integer storage is exactly width/8 bytes. `bool` occupies one byte in addressable storage (0 or 1, other bit patterns invalid for a bool load); it may use flags or a mask in registers. FP storage is the format's bit representation. Vectors store lanes in index order with per-element endianness; fixed vectors have no inter-lane padding; aggregate alignment/tail padding comes from target layout. Boolean vector memory uses byte lanes. Internal packed mask registers do not alter storage semantics.
- Arrays use the element's allocated size as stride. Unpacked structs align each field to its target alignment and round allocated size up to struct alignment. Packed structs have byte alignment; unaligned fields require matching memory access alignment. Padding is not an SSA field. Aggregate loads/stores are fieldwise semantically; no observation of indeterminate padding through aggregate values. Raw byte copies may copy padding as initialized bytes only under the memory contract; do not assume padding equals zero in ordinary runtime objects.
- `extract`, `insert` for aggregates use compile-time field/index values. Aggregate values need not map to registers; by-value ABI and copy lowering are separate. No implicit deep copy of pointed-to storage or ARC/GC actions.
- `bitcast.T` preserves bits between equal-size scalar numeric values or fixed vectors of scalar numeric elements; it excludes pointers, bool and aggregates. Vector/scalar bit mapping follows target endianness of the packed lane storage. `ptrtoint`, `inttoptr`, and pointer address-space casts are separate operations. `bitcast` cannot be used to bypass pointer provenance or address-space rules.

## 4. SSA, control flow and verification

- Function parameters are definitions in entry scope, dominate all reachable blocks, and are not block parameters. Entry is the first block, has no block parameters and no incoming edges. Each other block may have zero or more parameters with types.
- A value has exactly one definition in its function (function parameter, block parameter or instruction result). Every use must be dominated by the definition, including the use of edge arguments in the predecessor terminator. Within a block, a definition precedes its use. A block parameter dominates that block and its dominated successors.
- Each block has exactly one final terminator; no instructions after it, implicit fallthrough or implicit return. Each edge supplies exactly the destination parameter count and types. Parallel assignment: all edge arguments are evaluated in the predecessor before assigning destination parameters. Multiple edges from the same predecessor may carry different arguments.
- All blocks must be reachable from entry in public verified HIR. Builders may temporarily create disconnected blocks but must repair or remove them before verification/publication. Internal transforms can use transient invalid states within a transaction; no executable or serialized output until restored and verified.
- `branch` consumes scalar bool only; `switch` consumes a scalar integer, uses bit-pattern equality and always has a default edge. `ret` matches result arity/types. `trap CODE` terminates the current execution path with a defined trap, never a hint that execution is impossible.
- Do not expose unchecked `unreachable`, speculative `assume`, or `nsw`/`nuw` poison flags in core HIR. A proved fact may exist in compiler analyses. Trusted external contracts (§7) are distinct from proof. A runtime assertion uses `guard %condition, CODE`, which traps if false.
- Loops are CFG cycles, not a mandatory structured syntax. Irreducible CFG is legal for CPU; GPU structured-control lowering may reject irreducible graphs until supported. Divergence and nontermination are observable; no removal of a potentially nonterminating call merely because its return value is unused.

Verifier checks in a deterministic order: lexical/grammar/version/limits; symbol and type resolution; block/terminator/edge structure; dominance and use-def; per-opcode arity, types, immediate ranges and attributes; function/call/return signature rules; extension/domain restrictions; statically checkable contracts; optional target capability checks. Verify module before optimization and emission, and after mutations in debug/test mode. Structural verification is not semantic equivalence checking, race detection, memory safety, or proof of arbitrary contracts.

## 5. Scalar instruction families

`T` denotes an explicit type parameter in the mnemonic, for example `load.i32`; typed operands otherwise determine result type. Schema records exact grammar for each family. Operations with no result omit assignment; all other results must be named (unused names are allowed). The following groups define semantics, not a required implementation order.

### 5.1 Integer and boolean

| Opcode | Signature / rule |
|---|---|
| `const.T` | Typed literal to T |
| `add`, `sub`, `mul`, `neg` | Modulo 2^W on W-bit integers; no signed overflow UB |
| `add.checked.s/u`, `sub.checked.s/u`, `mul.checked.s/u` | Wrapping value plus bool overflow flag for stated interpretation |
| `add.trap.s/u`, `sub.trap.s/u`, `mul.trap.s/u` | Exact result if representable; trap `integer_overflow` otherwise |
| `add.saturating.s/u`, `sub.saturating.s/u`, `mul.saturating.s/u` | Clamp exact result to signed/unsigned representable bounds |
| `sdiv`, `udiv`, `srem`, `urem` | Trap `division_by_zero` on zero divisor. Signed quotient truncates toward zero, remainder has dividend sign; signed MIN / -1 and MIN % -1 both trap `integer_overflow` |
| `and`, `or`, `xor`, `not` | Bitwise integer or logical bool, eager evaluation, matching types |
| `shl`, `lshr`, `ashr` | Shift amount is same-width integer interpreted unsigned; trap `invalid_shift` when amount >= W; no implicit masking. Left shift discards high bits |
| `rotl`, `rotr` | Rotation amount modulo W; no shift trap |
| `popcnt`, `clz`, `ctz`, `bswap`, `bitrev` | Same integer result width; clz/ctz of zero return W; bswap reverses bytes, bitrev reverses bits |
| `icmp.eq/ne/slt/sle/sgt/sge/ult/ule/ugt/uge` | Matching integer operands; bool result; eq/ne compare bits |
| `select` | Scalar bool, two same-type SSA operands; chooses value, never lazily evaluates producer instructions |
| `guard` | `guard %condition, CODE`; no result, false traps |

Integer checked/saturating/trapping variants always spell signedness. No ambiguous `add.checked`. The `.s/u` notation in this table lists two suffixes, not literal syntax. A verifier may reject a malformed immediate but a well-typed division by literal zero is a valid trapping program, not necessarily a compile error.

### 5.2 Floating point

Baseline FP model: fixed round-to-nearest ties-to-even, gradual underflow, no flush-to-zero, no dynamically observable FP status flags or FP traps. Arithmetic uses each operand's type and rounds each result to that format; no implicit promotion, excess precision or FMA contraction. Runtime engines must establish/maintain the required mode at ABI boundaries or use equivalent lowering. Dynamic rounding and fenv access are reserved extensions, not silently emulated by the core.

| Opcode | Rule |
|---|---|
| `fadd`, `fsub`, `fmul`, `fdiv`, `fsqrt` | Correctly rounded IEEE arithmetic; FP zero division yields IEEE infinities/NaN, not HIR integer trap |
| `fneg`, `fabs`, `fcopysign` | Bit-level sign operation, preserve other bits including NaN payload |
| `fma` | Single rounding of a*b+c; not equivalent to fmul followed by fadd |
| `fmin`, `fmax` | If either operand NaN, return canonical quiet NaN; for zeros min prefers -0 and max +0 |
| `fminnum`, `fmaxnum` | If exactly one operand is NaN, choose numeric operand; if both NaN canonical NaN; same zero rule |
| `fcmp.oeq/one/olt/ole/ogt/oge/ord` | Ordered predicates, false if either NaN; ord true when neither NaN |
| `fcmp.ueq/une/ult/ule/ugt/uge/uno` | Unordered predicates true on NaN or corresponding comparison; uno true on any NaN |
| `fisnan`, `fisinf`, `fisfinite`, `fsignbit` | Bool classification; signbit observes sign including zero/NaN |
| `ffloor`, `fceil`, `ftrunc`, `froundeven` | Integral FP result in same format; preserve signed zero, infinities; NaN normalized |

Except bit-level sign operations, bitcast, load/store, select and other bit-preserving transfers, FP operations that produce NaN return the format's canonical positive quiet NaN (all exponent bits one, top fraction bit one, other fraction bits zero). Signaling NaNs are treated as NaNs with no observable exception flags. This intentional deterministic choice may require legalization on hardware with different NaN payload behavior. Do not optimize a NaN-producing arithmetic instruction into a bit-preserving transfer unless equivalent for all allowed inputs. Comparisons follow ordinary numeric ordering (+0 equals -0).

Transcendental extension: `fsin`, `fcos`, `ftan`, `fexp`, `fexp2`, `flog`, `flog2`, `fpow`, `fatan2` and related families have explicitly specified accuracy and special-case contracts. Initial strict form targets correctly rounded results (use an equivalent helper or reject unavailable capability, not an undocumented libm approximation). A relaxed form may declare a documented ULP bound and special-case rules; these per-operation contracts must be added before enabling them. No implicit dependence on errno, host libm behavior or host FP environment. Math runtime implementations and testing are architecture/roadmap concerns.

Fast-math extension: per-instruction attributes `[fp(contract)]`, `[fp(reassoc)]`, `[fp(nsz)]`, `[fp(arcp)]` permit respectively FMA contraction, reassociation, treating zero signs as interchangeable, and explicitly bounded reciprocal approximation. They are opt-in, not implied by O2/O3. `contract` requires permission on the participating operations; `reassoc` relaxes intermediate rounding and may change NaN/overflow/underflow outcomes. `arcp` requires a specified error contract before enabling. Do not infer no-NaN/no-Inf from these flags; do not add trusted unsafe FP promises to core. Preserve strict operations and their observable outcomes outside the permitted transformation. Interpreter is the strict reference; relaxed comparison uses an explicit tolerance/allowed-outcome oracle, not bit equality.

### 5.3 Explicit conversion

| Opcode | Rule |
|---|---|
| `trunc.T` | Integer low bits; destination narrower |
| `zext.T`, `sext.T` | Integer extension; destination wider, zero/sign extension respectively |
| `isize` conversions | `zext`/`sext`/`trunc` may convert between `isize` and a fixed-width integer. Because `isize` is 32 or 64 bits, a form is valid only if it is valid for both widths: `zext`/`sext` to `isize` and `trunc` from `isize` need a fixed-width side of at most 32 bits; `trunc` to `isize` and `zext`/`sext` from `isize` need at least 64 bits. When the widths are equal on the target, the conversion is the identity. Other `isize` widths/forms are rejected (HIR-E021) |
| `booltoint.T` | false=0, true=1 |
| `inttobool` | Zero=false, nonzero=true |
| `sitofp.T`, `uitofp.T` | Convert signed/unsigned integer, nearest-even |
| `fptosi.T`, `fptoui.T` | Truncate toward zero; trap `invalid_conversion` for NaN, infinity or truncated result outside target range |
| `fptosi.saturating.T`, `fptoui.saturating.T` | Truncate then clamp; NaN=0; infinities clamp to appropriate bound |
| `fpext.T`, `fptrunc.T` | Wider/narrower FP format; round nearest-even, canonicalize NaNs; width alone does not imply format superset |
| `fpconvert.T` | Other FP format conversions (e.g. f16 to bf16); same rounding/NaN rules |
| `bitcast.T` | Exact bits subject to §3.1 |
| `ptrtoint.T`, `inttoptr.T`, `addrspacecast.T` | Explicit target-sensitive pointer conversions, §6 |

No implicit narrowing, widening or conversion through `call`, `ret`, `select`, edge arguments, memory ops or mixed scalar/vector operands. Conversion instructions are vectorizable only as defined in §8.

## 6. Memory and pointer provenance

### 6.1 Abstract memory model and defined-behavior boundary

HIR is a low-level IR with a defined-behavior subset. It intentionally has no optimizer-facing poison/undef values, but unsafe memory operations still have preconditions. A verified module can violate them dynamically. Preserve the behavior of defined executions; do not promise arbitrary raw native accesses will trap reliably.

- A live allocation denotes an identity, base, extent, address space, alignment, access permissions and lifetime. Pointer values logically carry an address and provenance (allocation identity or externally supplied authority). Native code need not materialize provenance metadata; the reference interpreter tracks it for checked execution.
- Stack slots, globals, heap allocations supplied by the runtime, and imported foreign memory may supply provenance. An address numerically matching a live allocation does not by itself establish authority in portable HIR. A function parameter may refer to caller-owned storage; its valid extent is a caller contract, not inferred from pointer type.
- `null` is a distinguished non-dereferenceable pointer. A pointer may be one-past the allocation; no load/store there. Pointer arithmetic outside [base, one-past] loses usable provenance; may compare or convert to integer but must not be used for memory access or regain provenance via subsequent arithmetic. Pointer arithmetic is modulo address width; address wrap also loses usable provenance. No implicit object bounds checks in native code.
- `ptrtoint.isize` (or another integer type; a narrower one keeps the low bits) exposes the numeric address; `inttoptr.ptr` forms a raw address. **Raw addresses are ordinary HIR and need no attribute**: a native access through one is defined when the address lies in a live object whose address was exposed, by `ptrtoint`, by leaving the function (stored, passed, returned) or because the object is visible outside the module. How the number was computed does not matter: tag bits in the address of aligned data, compressed pointers, headers in front of an object, foreign allocators and MMIO are possible this way. Optimizers must therefore assume that a raw address may point to every exposed object, and must not infer no-alias or a base object from integer arithmetic. An object whose address was never exposed is not reachable: a program that guesses the address of such a slot is outside of defined behavior. Lifetime, alignment, race and permission rules hold unchanged, and native execution is trusted-input only. The interpreter has no memory behind numbers: an access through a raw data address is a `memory_violation`, never fabricated data.
- `ptrtoint` and `inttoptr` also take function pointers (`inttoptr.fnptr<(i64)->i64, c>`), so that closures and tables can keep code addresses as numbers. The way back gives the same function, callable with its own signature and calling convention; 0 is `null`; calling any other number, or with another signature, is outside of defined behavior. The interpreter refuses a number that names no function, and a call with another signature, as unsupported. Arithmetic is possible on the number only, and nothing is promised about its low bits: at Os and Oz functions may start at odd addresses.
- Equality compares addresses in the same address space; distinct live allocations may have equal one-past/base addresses. Ordered pointer comparison is allowed only within the same live allocation and compares offsets; use integer address comparisons explicitly for platform-specific ordering. Function pointers compare equality only, with matching signature/CC; no pointer arithmetic on function pointers.
- `addrspacecast.T` is allowed only for a documented target mapping preserving access authority; reject unsupported casts. Never assume GPU and CPU pointers or distinct address spaces have the same representation.
- Access must be within a live object, aligned to its declared access alignment, permitted, initialized on read, and race-free unless correctly atomic. Violations are outside defined native behavior (memory contract violations), not guaranteed HIR traps. Reference interpreter reports `memory_violation` for detected violations. Explicit traps/guards and checked operations retain defined trap behavior independently of this boundary.
- Memory is byte-addressable for CPU. No C-style strict aliasing from load type: accesses of different numeric types may overlap, subject to validity of representations and provenance. Load/store of pointers and function pointers preserve provenance via compatible typed storage; complete byte copies of a pointer representation preserve its abstract tag only when copying all bytes unchanged from a valid representation, including memmove. Partial overwrites or arbitrary integer fabrication invalidate the tag. External ABI memory with legitimate pointer representations is trusted input; interpreter must model/register it explicitly. No assumption that a byte pattern alone is a valid pointer.
- Padding/uninitialized bytes have no readable value. No undef value is synthesized. Use explicit initialization where bytewise access is needed. Allocating storage does not zero it by default. Object lifetime is independent of SSA liveness; aliases become invalid when an allocation ends. No GC, ARC, destructor, finalizer or ownership operation occurs implicitly.

### 6.2 Memory instructions

| Opcode and syntax | Contract |
|---|---|
| `%p = addr @global` | Data pointer to defined/imported object; `addr @func` yields typed fnptr |
| `%p = stackalloc.T count` | Function-lifetime allocation of count elements; count is isize, unsigned; optional `[align(N)]`; uninitialized; distinct live allocation on each execution; allocation failure traps or is platform resource failure |
| `%q = ptradd %p, %offset` | Byte displacement (same address-width integer, two's-complement signed), same space; rules above |
| `%q = ptrindex.T %p, %index` | Signed index times allocated size of T, then pointer addition; mathematical offset checked for provenance before reducing address bits |
| `%q = fieldaddr.T %p, field` | Address of constant struct field with target offset |
| `%v = load.T %p [align(N)]` | Read T; omitted align means 1 byte; explicit N is a precondition, not a request to fix pointer |
| `store %p, %v [align(N)]` | Write value of inferred T; same alignment rule |
| `memcpy %dst, %src, %len` | isize byte count, nonoverlap required, valid initialized source bytes; zero length touches neither pointer |
| `memmove %dst, %src, %len` | Same, overlap allowed, copy as if snapshot source |
| `memset %dst, %byte, %len` | Byte is i8, length is isize; zero length touches no pointer |
| `ptrcmp.eq/ne/lt/le/gt/ge` | Same-space pointer comparisons as above |
| `lifetime.end %p` | Optional stack lifetime extension; requires allocation base, no future access to that lifetime; no implicit destructor |

`stackalloc` alignment defaults to natural target alignment of T. It is not an implicit heap allocator; frontend/runtime supplies heap allocation/free through calls. Zero-sized allocation may return a non-dereferenceable distinct identity; addresses are not required distinct for zero extent. Stack storage ends on return, trap or unwind; escaping pointer is not kept alive. Dynamic stack allocation support, probing and resource limits are target capabilities. Stack allocation failure need not be recoverable from OS exhaustion.

Volatile memory: `load.T %p [volatile, align(N)]`, `store %p, %v [volatile, align(N)]`. Volatile accesses are observable, must occur with the specified access width and order relative to other volatile accesses on the execution path, and cannot be combined, eliminated or split unless the target contract explicitly allows it. Volatile is not atomic or synchronization; use target-specific MMIO intrinsics where device ordering is needed. Volatile/atomic aggregate accesses are not core. Non-volatile loads/stores may be reordered or eliminated only if all defined observations, traps and synchronization remain equivalent.

## 7. Effects, alias facts and concurrency

### 7.1 Effects and contracts

Compiler infers conservative effects: memory `read`, `write`, `allocate`, `free`, `atomic`, `io`, `trap`, `unwind`, `diverge`, `unknown`. Regions/address spaces may refine effects internally. `unknown` includes all effects unless narrowed by a valid contract. Reads of volatile/atomic memory are observable. External calls are unknown by default. Memory SSA is an internal derived analysis, not public HIR syntax.

- `[effects(none)]` on a definition claims no listed effect, including trap/unwind/diverge. It must be validated by a sound analysis or rejected as unproven; no trust merely because an agent wrote it. The same applies to a stated subset such as `[effects(read)]`. Omit effects if inference cannot prove the desired contract. Ordinary pure functions may still diverge or trap; keep those effects distinct.
- Optimizer may infer alias, alignment, non-null, range, lifetime and no-overflow facts from semantics, verified guards, analysis and established ABI contracts. A guard is executable and cannot be removed solely because its asserted property is desired.
- Trusted foreign declarations may carry `[trusted, effects(...)]` and ABI attributes such as parameter nonnull/noalias via an explicitly versioned extension. They are caller/provider assertions, not verifier proofs. A compiler invocation must explicitly permit trusted contracts; otherwise reject or conservatively ignore only advisory effects where doing so is semantically safe. Trusted attributes on ordinary definitions do not bypass verification. Define precise alias extent/duration and permitted accesses before implementing noalias/readonly parameter contracts. Do not expose vague `noalias` hints with unspecified meaning.
- Trap semantics: `trap`/failed `guard`/checked failures terminate execution with a stable trap category. Preserve effects before a trap and trap reachability/order when distinguishable. Never speculate a trapping op onto a previously nontrapping path. Trap location is diagnostic metadata, not an observable semantic identity; trap code is observable. OS-level memory faults are not a replacement for defined trap checks. Resource exhaustion is outside ordinary equivalence guarantees.

### 7.2 Atomics and memory ordering (extension)

Use a C/C++-style data-race-free model: sequenced-before within each thread, happens-before via synchronization, per-location atomic modification order, and a single order for sequentially consistent operations consistent with happens-before and relevant modification orders. Conflicting accesses to overlapping bytes in different threads, at least one write and at least one non-atomic, require happens-before; otherwise behavior is outside the contract. Concurrent atomic accesses to overlapping but nonidentical storage ranges are invalid. No promise of arbitrary racy behavior or full global sequential consistency for relaxed operations.

| Order | Meaning |
|---|---|
| `relaxed` | Atomicity and per-location coherence, no acquire/release synchronization |
| `acquire` | Acquire of a release or its release sequence on observed value |
| `release` | Publishes preceding effects to corresponding acquire |
| `acq_rel` | Both, for read-modify-write/fences |
| `seq_cst` | Appropriate acquire/release plus SC order |

```hir
%old = atomic.load.i64 %p [order(acquire), align(8)]
atomic.store %p, %new [order(release), align(8)]
%prior = atomic.rmw.add %p, %delta [order(acq_rel), align(8)]
%observed, %ok = atomic.cmpxchg %p, %expected, %desired [success(acq_rel), failure(acquire), align(8)]
fence [order(seq_cst)]
```

- Atomic load orders: relaxed/acquire/seq_cst. Store: relaxed/release/seq_cst. RMW: all five. Fence: acquire/release/acq_rel/seq_cst. Compare-exchange failure order: relaxed/acquire/seq_cst, no stronger than success (relaxed→relaxed; acquire→relaxed/acquire; release→relaxed; acq_rel→relaxed/acquire; seq_cst→relaxed/acquire/seq_cst). Strong compare-exchange in core atomic extension; optional `.weak` may fail spuriously. Failure is read-only; returned observed value always reflects the operation's observation. Success compares bits and writes desired atomically. RMW returns old value; supported families xchg/add/sub/and/or/xor/min.s/min.u/max.s/max.u.
- Initial atomic types are i8/i16/i32/i64; exact natural size alignment required, or stronger. Pointer atomics and i128 are extensions requiring provenance-preserving/legal ABI implementation. No silent non-atomic fallback. Lock-based fallback only when explicitly allowed by target/runtime policy and preserving interoperability; expose lock-free capability queries. CPU scope is system; GPU scopes are separate (§10). No consume order in baseline.
- Release sequences include subsequent atomic RMWs in modification order until a non-RMW write interrupts. Release/acquire fences synchronize only through appropriate atomic read/write chains; an isolated fence does not magically publish ordinary memory. Thread creation/join, locks and TLS runtime semantics are supplied by the host/runtime. The formal concurrency oracle must be extended with litmus tests; a single-thread interpreter does not prove concurrent correctness. Adopt the chosen C++20 atomic/fence model as the detailed reference for permitted executions of these operations, excluding unsupported features. Document any intentional deviation before enabling atomics.

## 8. SIMD and vector semantics

Vectors are first-class SSA values, not arrays or opaque hardware registers. Fixed vectors denote exactly their declared lane count regardless of physical register width. CPU legalization may split, combine or scalarize them without changing observable behavior. A wider hardware register does not authorize reading extra memory. SIMD availability and profitability are separate target capabilities.

```hir
hir 0.1
module @simd
requires [simd]

func @add4(%a: ptr, %b: ptr, %out: ptr) -> void {
entry:
    %x = load.vec<4, f32> %a [align(4)]
    %y = load.vec<4, f32> %b [align(4)]
    %z = fadd %x, %y
    store %out, %z [align(4)]
    ret
}
```

| Family | Contract |
|---|---|
| Scalar arithmetic / logical / comparison | Lift applicable §5 opcodes lane-wise to matching vectors; comparison yields `vec<N, bool>` |
| Checked arithmetic | Returns value vector and bool overflow mask; trapping ops trap if any active lane traps; no per-lane side effects |
| `splat.T` | Replicate one scalar to vector type T |
| `extractlane`, `insertlane` | Dynamic integer lane index interpreted unsigned; out-of-range traps `invalid_lane`; insert returns a new vector |
| `shuffle` | Two equal-type input vectors and constant index list `[i, ...]`; output lane count is list length, each index selects concatenated input lanes; no undef lanes |
| `vselect` | `vec<N, bool>` mask and two identical vector values; lane-wise selection; producers remain eager |
| `reduce.add/mul/and/or/xor`, `reduce.min.s/u`, `reduce.max.s/u` | Integer fold in logical lane order; boolean and/or/xor supported |
| `reduce.fadd/fmul/fmin/fmax` | Strict left fold from lane 0; FP operations obey §5.2; tree reduction only with explicit applicable relaxation |
| `reduce.any`, `reduce.all` | Scalar bool for mask |
| `vload.masked.T` | Base pointer, bool mask, passthrough vector; inactive lanes return passthrough and do not access memory |
| `vstore.masked` | Base pointer, vector, mask; inactive lanes do not access memory |
| `gather.T` | Base pointer, vector of signed byte displacements (address-width ints), mask, passthrough; active lanes load element T's scalar type |
| `scatter` | Base pointer, vector displacements, value vector, mask; active lanes store in ascending lane order; overlapping lanes permitted with this order |

Vector conversions operate lane-wise with unchanged lane count; integer overflow, FP NaNs, FP rounding and conversions retain scalar semantics. Vector shift/rotate amounts are same-width vector operands; use splat for scalar broadcast. No automatic scalar-to-vector promotion. `select` with scalar bool may select an entire vector. `vselect` and masked memory require bool vector masks, not arbitrary integer values. Masked arithmetic with suppressed traps is not implied by a later `vselect`; explicit predicated arithmetic is a future extension. Gather/scatter/masked memory alignment applies to every active lane; default 1. Atomic and volatile vector accesses are not core. If all mask bits are false, no memory access or address derivation is required.

Advanced SIMD extensions: widening/narrowing multiply, fused multiply-add, integer dot product, fixed-point, quantized INT8/INT4 operations, compress/expand, interleaved loads, polynomial/crypto and matrix/tile instructions. `i4` is not a core storage type; packed INT4 layouts and arithmetic need explicit extension semantics. Matrix shapes, accumulation precision and overflow policy must be specified before enabling a matrix intrinsic. Portable arithmetic remains available independent of these accelerators. Never make NEON/AVX/SME/AMX semantics implicit in portable HIR.

Scalable vectors (`svec<N,T>` extension) have N times an execution-defined positive integer `vscale`; the target provides the legal range and guarantees consistency within a function invocation. Fixed and scalable vectors cannot mix implicitly. Storage sizes/lane bounds depend on vscale; no scalable types in globals, fixed aggregate layouts or foreign ABI without an explicit target contract. Predicate masks, scalable loop operations, dynamic size queries and scalable calling conventions must be specified before this extension is enabled. Do not treat `svec` as a fixed-size vector selected by the compiler host.

## 9. Calls, ABI and language-runtime interoperability

### 9.1 Functions and calls

```hir
extern func @foreign_add(%x: i32, %y: i32) -> i32 [cc(c)]

func @wrapper(%x: i32, %y: i32) -> i32 [cc(c), export] {
entry:
    %r = call @foreign_add(%x, %y)
    ret %r
}
```

- `cc(hir)` is the default internal Hadron convention. Its machine representation is private to a compatible compiler/runtime build; never assume an external C function uses it. `cc(c)` selects the target platform C ABI, not the host ABI. Additional conventions (`sysv`, `win64`, fast/custom) are explicit versioned capabilities. The exact ABI lowering and interoperability test matrix are defined in ARCHITECTURE.md.
- `call @f(args)` and `call.indirect %fn(args)` require exact signature, result count, and function-pointer calling convention. `addr @f` obtains a typed fnptr; null or invalid callee is outside defined behavior. No implicit ABI conversion, varargs promotion or ownership transfer. `cc(c)` only accepts types with a supported platform ABI mapping; unsupported signatures fail before codegen. Cross-language aggregate ABI must be tested against independent C consumers; HIR layout alone is not a proof of C source compatibility.
- Narrow-integer (`i8`/`i16`) ABI extension attributes `[signext]` and `[zeroext]` may be attached to individual function/`extern` parameters, results, and `fnptr` signature entries (e.g. `%x: i8 [signext]`, `-> i16 [zeroext]`, `fnptr<(i8 [signext])->i8 [signext], c>`). They are rejected by the verifier on any type other than `i8` or `i16`. At C ABI boundaries — `extern` or `export` functions with `cc(c)` and `fnptr<(...)->..., c>` types — `[signext]` or `[zeroext]` is **mandatory** on every `i8`/`i16` parameter and result (missing attribute is a verifier error, `HIR-E021`). On internal (non-`extern`, non-`export`) functions and `cc(hir)` signatures the attribute remains optional (unannotated defaults to zero-extension). Because HIR integers are signless, `[signext]`/`[zeroext]` supply the C signedness required at calling-convention boundaries: on Apple ARM64 `cc(c)`, callee returns and caller register arguments extend to 32 bits per the attribute; on x86-64 SysV `cc(c)`, caller arguments extend to 32 bits per the attribute (matching GCC/Clang callee expectations); on AAPCS64 Linux and Win64 the attribute is validated and accepted as a no-op. Function pointer equality includes these attributes (`addr @f` preserves them). Internally in HIR values remain signless and narrow integers are kept zero-extended.
- Internal multiple results are ordinary SSA results. C ABI multi-result signatures require explicit wrapper or ABI-supported aggregate representation, never an invented portable tuple ABI. Exported symbols require a supported externally documented calling convention. Function pointers are not interchangeable between calling conventions, even if a target happens to encode them identically.
- Variadic C calls: `extern func @f(%fixed: T, ...) -> R [cc(c)]`; each argument after the fixed ones carries its type, `T:value` (`call @printf(%fmt, i32:%n, f64:1.5)`). `addr @f` has the type `fnptr<(T, ...)->R, c>`, which differs from the one without `...` and is called the same way. The frontend performs the default argument promotions of C: `bool`, `i8`, `i16`, `f16`, `bf16` and `f32` are verifier errors (`HIR-E021`) after the fixed arguments, though not inside a struct. Only declarations with `cc(c)` are variadic. Callee varargs extraction (`va_start`, `va_arg`, `va_end`, `va_copy`) is reserved pending target ABI semantics. No varargs for arbitrary custom conventions in baseline.
- `tailcall @f(args)` or `tailcall.indirect %fn(args)` is a terminator: the callee takes the place of the caller and answers to the caller's caller, so a chain of tail calls of any length runs in constant stack at every optimization level and in the interpreter. The callee has the calling convention, result types and result extensions of the caller (`HIR-E021`). The frame of the caller ends before the callee starts, as at a `ret`: an access to its `stackalloc` storage afterwards is outside defined behavior. A target that cannot make the transfer rejects the function before emission, never with a normal call instead: stack arguments must fit into the stack arguments the caller received, and no argument may need a copy in the caller's frame (by-value types that the ABI passes by address). A normal call followed by ret is not a guaranteed tail call; optimizer may use a tail call when proven legal.
- Ordinary functions are non-unwinding unless declared `[may_unwind]`. Foreign declarations are also non-unwinding boundary contracts by default; foreign exceptions must be caught by the frontend/runtime wrapper before crossing that boundary. With the unwind extension enabled, `[may_unwind]` explicitly opts into a supported unwind ABI. A call to a potentially unwinding callee must be in a potentially unwinding caller or use `invoke`. Until unwind support exists, reject `[may_unwind]` declarations and calls requiring that capability. Violating a declared non-unwinding boundary is outside defined behavior.

### 9.2 Unwind and runtime metadata

Emitted functions come with the unwind tables of the platform, so that debuggers, profilers and crash reports find the callers of every instruction; they are no part of the semantics and can be left out. They do not make a function `[may_unwind]`: an exception that crosses an ordinary function stays outside defined behavior.

Unwinding, exceptions, GC and custom stack manipulation are explicit extensions. Their initial semantic contract is independent of source language exception classes or GC algorithm:

- `invoke` is a terminating call with normal and exceptional successors. Normal edge receives call results; exceptional edge receives runtime exception state. Exact edge syntax, exception-state type, cleanup/resume semantics and supported personality ABI must be added before enabling it; reserved in grammar until then. Do not compile it as an ordinary call. No implicit stack cleanup of source-language objects; frontends emit cleanup control flow.
- **Safepoints and roots.** `[roots(%a, %b)]` on `call` or `call.indirect` makes the call a safepoint and names the references that stay alive across it: `%r, %a2, %b2 = call @alloc(%n) [roots(%a, %b)]`. In front of `loc`, if both are there. Each root is a `ptr` value or `null`; the same value may stand there twice. Behind the results of the callee the call has one result of type `ptr` per root, in the same order: what the runtime left there, or the root itself when it changed nothing (always so in the interpreter). `roots()` is a safepoint without references. `tailcall` takes no roots.
  - While the callee runs, the runtime may read and write every root of every frame below it. After the call the old value of a root is an address that may be stale: using it is outside defined behavior unless the front end knows that the object did not move. Nothing else keeps an object alive or up to date: a reference that is not listed, one in `stackalloc` storage or in a global, is the business of the front end and its runtime.
  - Addresses inside an object are no roots. The front end computes them again from the new base.
  - A call that may reach a collection must have `roots`, if need be empty; a call without it promises that no collection starts below it. A function whose last action is a call with `roots()` may be missing from the walk of the stack, and so may one that was inlined; no other function between a safepoint and the entry into HIR code is.
  - There is no implicit poll. A loop that must be interruptible contains a load, a branch and a call with roots, written by the front end.
  - The optimizer never moves a use of a root across the call, never lets an old value replace a new one, and inlines a callee of a call with roots only when no safepoint would come with it. The records are described in ARCHITECTURE.md §9; `include/hadron_gcmap.h` reads them.
- ARC and manual management are explicit runtime calls or equivalent frontend-emitted operations. Every call to them keeps its place relative to other calls and to memory accesses that it may affect. Optimizer must preserve destructor ordering and observable lifetime/effects. No general retain/release cancellation without a verified runtime-specific effect/lifetime contract. Ownership checking and source-language borrow checking remain frontend responsibilities.
- Coroutine stack switching, patchpoints, deoptimization, custom calling conventions, debug metadata beyond source locations (§2), external runtime symbols and inline assembly are planned capabilities. Inline assembly requires explicit input/output types, register/flags clobbers, memory effects, control-flow and target constraints before enablement. Never accept an unknown instruction as an opaque pure call. Debug/source metadata does not affect execution semantics.

## 10. GPU execution domain (versioned extension)

GPU support is explicit, not automatic offload of arbitrary CPU HIR. GPU kernels are entry points in a separate execution domain lowered through GIR. They have no ordinary CPU function-pointer representation and cannot be invoked by CPU `call`. A host runtime dispatches a kernel with validated resources, workgroup sizes and synchronization. Backend-specific ABI/resource layouts belong to the target contract; no raw host pointer is silently converted to a GPU buffer.

### 10.1 Address spaces and execution

| Space | Contract |
|---|---|
| `host` | CPU memory; inaccessible from baseline GPU kernels |
| `global` | GPU device buffer/storage, shared across invocations subject to synchronization |
| `constant` | GPU read-only resource memory |
| `workgroup` | Shared within a workgroup; lifetime limited to workgroup execution |
| `private` | Invocation-local memory, not accessible by other invocations |

Resource binding and access qualifiers are explicit kernel parameter metadata. `binding(set, slot)` selects a logical binding; `access(read/write/readwrite)` constrains accesses. These attributes describe the external resource contract, not a universal platform descriptor layout. GPU `isize` follows the configured default device data-pointer width; pointer arithmetic uses each space's address width. No implicit cross-space casts; unsupported target resource models are rejected. For logical-address backends, `ptrindex`/`fieldaddr` are preferred to arbitrary byte pointer reconstruction. `stackalloc` in kernels is restricted to statically bounded private storage and returns `ptr<private>`.

```hir
hir 0.1
module @compute
requires [gpu]

kernel @vector_add(
    %a: ptr<global>, %b: ptr<global>, %c: ptr<global>, %n: i32
) [workgroup_size(64, 1, 1)] {
entry:
    %i = gpu.global_id.x
    %valid = icmp.ult %i, %n
    branch %valid, body, exit
body:
    %idx = zext.isize %i
    %pa = ptrindex.f32 %a, %idx
    %pb = ptrindex.f32 %b, %idx
    %pc = ptrindex.f32 %c, %idx
    %x = load.f32 %pa [align(4)]
    %y = load.f32 %pb [align(4)]
    %z = fadd %x, %y
    store %pc, %z [align(4)]
    jump exit
exit:
    ret
}
```

For this illustrative kernel, the target has a 64-bit default GPU pointer width and 64-bit global-space pointer width; a 32-bit pointer target uses the matching-width index directly rather than a widening conversion. The index domain must fit the signed byte-offset contract and the buffers must cover the dispatched accesses. Resource bindings may be supplied by the dispatch/compiler interface; a target requiring explicit shader bindings must reject unresolved bindings. No implicit out-of-bounds clamping or robustness behavior is assumed.

`gpu.global_id.{x,y,z}`, `gpu.local_id.{x,y,z}`, `gpu.workgroup_id.{x,y,z}`, `gpu.workgroup_size.{x,y,z}`, `gpu.num_workgroups.{x,y,z}` return i32 bit patterns representing nonnegative indices/sizes. Launch geometry must fit their unsigned range; otherwise dispatch fails. Workgroup size attribute is three positive constants within target limits. `gpu.global_id` equals workgroup_id * workgroup_size + local_id in that dimension. Kernel `ret` has no operands and ends the invocation. Helper functions in device domain are separately declared `[domain(gpu)]`, can be called only by compatible device code; recursion, indirect calls, dynamic allocation and unsupported traps/unwind must be rejected or legalized with a documented equivalent contract. No silent substitution of CPU calls.

### 10.2 Synchronization and capability boundaries

- GPU synchronization is scoped. A workgroup barrier is a rendezvous of all participating invocations in that workgroup, and memory ordering depends on declared scope/semantics. `gpu.barrier [scope(workgroup), order(acq_rel), spaces(workgroup)]` is the baseline form; all invocations must reach corresponding dynamic barriers uniformly. Divergent barrier use is invalid; reject statically provable violations. Uniformity that cannot be proven requires an explicit validated/trusted dispatch contract or rejection by strict mode. Workgroup barriers do not synchronize unrelated workgroups.
- GPU atomics extend §7 with `scope(invocation/subgroup/workgroup/device/system)` and legal memory spaces. Scope pairs must include participating agents to synchronize. Start with device/workgroup scopes supported by target; other scopes reserved until specified. Host/device coherence and dispatch ordering are supplied by runtime/driver contracts. CPU system-scoped atomics do not imply host/device coherence automatically.
- Subgroups, ballot, shuffle, reductions, cooperative matrices, image/texture/sampler access, graphics stages, ray tracing and mesh shaders are versioned extensions. Subgroup size and active-lane semantics must be explicit; do not assume NVIDIA warp width. SIMT invocation IDs are distinct from CPU vector lanes.
- Baseline GPU output target is SPIR-V compute; MSL, PTX and WGSL are planned. GPU targets may lack precise FP, integer widths, recursion or general traps. Reject unsupported semantics or use proven equivalent lowering; no implicit fast-math, NaN policy changes or dropped traps. Native driver/toolchain translation after Hadron output is a platform requirement, not evidence that Hadron itself emits vendor machine code. Validate each output with the relevant environment's rules and actual device tests when available.

## 11. Observable semantics across engines

For a defined execution with the same target, inputs, foreign/runtime contracts and permitted scheduling, HIR's observations include result bits, externally visible memory effects, volatile/atomic interactions, I/O, defined traps and termination/unwinding. Internal storage addresses and scheduling can differ within the model; raw numeric addresses, external nondeterminism and relaxed FP require an oracle that accounts for allowed outcomes. Do not use byte-for-byte output comparison for nondeterministic addresses or concurrent programs without controlling them.

AOT, JIT and NFE consume the same verified semantics. NFE has no HIR opcode that exposes fragment boundaries or permits weaker behavior. Internal lowering may split/fuse/reorder operations only within this contract. Interpreter must model target width and endianness; it is an executable specification for its supported subset, not an independent guarantee of correctness. Differential tests must include independent expected results, known encoding/ABI references and negative verifier cases to avoid shared bugs.

For optimizers: constant folding, DCE, CSE/GVN, alias analysis, inlining, LICM, SLP and loop vectorization all obey these rules. In particular, strict FP reduction reassociation is prohibited without permission; speculative loads need a valid memory access on all newly executed paths; trapping integer ops cannot be hoisted across observable effects without proof; calls with possible divergence or unknown effects cannot be discarded. Analysis facts are invalidated after relevant mutations. No algorithm or pass ordering is normative here; see ARCHITECTURE.md.

## 12. Agent-native schema, diagnostics and serialization

- One authoritative declarative opcode schema under `schemas/` defines stable numeric opcode IDs, canonical mnemonic, operands/results, type constraints, modifiers, effect/trap classification, domain/extension requirements, examples and verifier hooks. Never reuse a retired opcode ID for new semantics. Semantic algorithms remain explicit code with tests. Generate grammar constraints, builder metadata and compact opcode help from the schema; no second manually maintained instruction catalog. If schema and this specification disagree, block the change and reconcile the normative contract.
- Public CLI and C API use the same parser, builder and verifier; textual and native-builder HIR cannot diverge in semantics. Planned CLI surface: `hadron verify`, `format`, `run`, `build`, `optimize`, `inspect`, `explain`, `compare`, `reduce`, `schema`. Exact options and available commands are implementation-versioned; inspect help rather than assuming all exist.
- Machine-readable diagnostics include stable code, severity, source span (byte offsets and line/column where available), module/function/block/value, expected/actual type or capability and actionable suggestions. No stack trace or ANSI color in JSON mode by default. Never auto-repair ambiguous signedness, FP flags, memory assumptions or ABI decisions.

```json
{
  "code": "HIR-E021",
  "severity": "error",
  "function": "sum",
  "block": "entry",
  "instruction": "%result",
  "message": "Operand type mismatch",
  "expected": "i32",
  "actual": "i64",
  "suggestions": ["Use an explicit sext, zext or trunc as appropriate"]
}
```

- Agent patch operations are typed and transactional: identify module revision/hash, function, block and stable in-memory or textual value ID; apply a bounded batch; verify the resulting module; reject stale revisions and invalid results without partial publication. Validation proves structure, not behavior. Semantic rewrite checking uses an explicit supported translation-validation domain and reports `proved`, `counterexample`, or `unknown`; timeout/unsupported is never success. Benchmarking cannot substitute for equivalence. Patch protocol details and CLI/API transport belong to ARCHITECTURE.md.
- Binary HIR is an optional versioned interchange/cache format, not object code or serialized Zig pointers. Include magic, format version, HIR semantic version, extension set, bounded section lengths, canonical symbol/type/value IDs and optional target constraints. Use explicit fixed byte order and size encoding. Reject invalid indices, lengths, duplicate definitions, unsupported required sections and unknown semantic versions before use. Unknown optional non-semantic sections may be skipped by length. Decode then verify. Deterministic serialization for equivalent canonical input/options; never depend on memory addresses or host layout. Exact wire layout and compatibility gates are deferred until binary-IR milestone, with no premature stable-format claim.
- Before HIR 1.0, breaking spec changes require explicit migration and version bump where incompatible. Stable versions must not silently reinterpret old HIR. Required extensions are explicit; unsupported target capabilities return errors separate from syntax errors. A recognized reserved extension must not emit runnable code until its semantics and gates are implemented.

## 13. Minimum semantic acceptance fixtures

These are specification-level gates, not a claim that tests exist or pass. Each implemented family requires positive, negative and boundary cases; ROADMAP.md tracks completion.

| Area | Required cases |
|---|---|
| Parser/SSA | Canonical round-trip, forward symbols, invalid type inference, duplicate names, invalid dominance, wrong edge arity, unreachable blocks, irreducible CPU CFG |
| Integer | Wrapping boundaries, signed/unsigned comparisons, checked/saturating/trapping overflow, MIN/-1, zero divisors, oversized shifts, rotates, zero clz/ctz |
| FP | Both signed zeros, quiet/signaling NaN inputs, canonical arithmetic NaN, subnormals, infinities, ties-to-even, fused vs unfused, conversion range boundaries |
| Memory | Target layouts, aliasing across numeric types, unaligned accesses, pointer tags, one-past bounds, invalid lifetimes, initialized bytes/padding, overlapping memmove, zero-length copies |
| Effects | Dead pure ops, observable volatile ops, trapping paths, nonterminating calls, unknown extern calls, invalid/unproved effect annotations |
| Atomics | Order legality, compare-exchange success/failure, RMW return value, release/acquire litmus tests, SC cases, unsupported scope/width |
| SIMD | Lane order, mask type, masked invalid addresses, odd widths and splitting, shuffle bounds, strict FP reductions, scatter overlap, scalar fallback equivalence |
| Calls | Direct/indirect signatures, calling-convention mismatch, multi-result return, invalid external ABI, stack alignment and foreign C interoperability |
| GPU | Invocation bounds, domain separation, address-space validation, barriers/uniformity, resource bindings, capability errors and device-reference comparison |
| Agent/format | Stable diagnostics, schema consistency, patch rollback, unknown version/extension, bounded decoding, deterministic output |

Keep fixtures small and targeted. For each miscompilation, preserve the minimized HIR and expected behavior. For unsupported capabilities, test the diagnostic rather than a fake successful lowering. Correctness and contract compatibility precede compile speed or generated-code performance.
