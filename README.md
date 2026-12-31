<div align="center">

# Hadron

**An independent, cross-platform, agent-native compiler infrastructure written in pure Zig.**

[![CI](https://github.com/mburakmmm/hadron/actions/workflows/ci.yml/badge.svg)](https://github.com/mburakmmm/hadron/actions/workflows/ci.yml)
[![License: Apache-2.0](https://img.shields.io/badge/License-Apache--2.0-blue.svg)](LICENSE)
[![Zig 0.17.1](https://img.shields.io/badge/Zig-0.17.1-f7a41d.svg)](https://ziglang.org)
[![C ABI 0.1](https://img.shields.io/badge/C%20ABI-0.1-4c1.svg)](include/hadron.h)

*Typed block-parameter SSA (`HIR`) • Zero mandatory LLVM/GCC/assembler dependency • Own binary encoding & Mach-O / ELF64 / PE-COFF object emission • Universal C11 SDK (`libhadron`)*

</div>

---

Hadron consumes **HIR** (Hadron Intermediate Representation) and compiles it directly into native relocatable objects without shelling out to external assemblers or wrapping LLVM/Cranelift. It exposes both the `hadron` CLI and a stable, versioned `libhadron` C11 library (`hc_*`), allowing programming languages implemented in C, C++, Rust, Python, Go, or Zig to embed codegen and verification without needing a Zig toolchain at consumer link time.

> [!NOTE]
> Hadron is under active milestone-driven development. Only capabilities listed as supported/verified in [`schemas/capabilities.json`](schemas/capabilities.json) and [`ROADMAP.md`](ROADMAP.md) are enabled today; unimplemented passes and execution engines (`O1+`, `JIT`, `NFE`, `GPU`) fail cleanly with explicit capability diagnostics.

---

## Architecture Pipeline

```mermaid
flowchart LR
    HIR["HIR Text / C Builder / Binary (planned)"] --> PV["Lexer, Parser & Verifier (Dominance, Types, Effects)"]
    PV --> Interp["Reference Interpreter (Checked Memory & Exact FP)"]
    PV --> FE["Target-Aware O0 Lowering & ABI Classifier"]
    FE --> ENC["Direct Binary Encoders (AArch64 / x86-64)"]
    ENC --> IMG["Shared EncodedImage & Relocations"]
    IMG --> MACHO["Mach-O 64 (ARM64 macOS)"]
    IMG --> ELF["ELF64 (ARM64 / x86-64 Linux)"]
    IMG --> COFF["PE/COFF (Win64 x86-64)"]
```

### Design Pillars
- **No external compiler core dependencies**: Direct binary machine-code encoders and native relocatable object writers (Mach-O 64, ELF64, PE/COFF) built in pure Zig (`0.17.1`).
- **Deterministic cross-host output**: Compiling the same HIR module yields **byte-for-byte identical** Mach-O, ELF64, and COFF object files regardless of whether the host is `aarch64-macos` or `x86_64-windows`.
- **Single semantic source of truth**: One machine-readable opcode schema ([`schemas/hir_opcodes.json`](schemas/hir_opcodes.json)) drives build-time parser/verifier/CLI schema metadata, paired with a differential reference interpreter.
- **Explicit semantics & honest rejection**: Checked/wrapping/trapping arithmetic, IEEE-754 strict NaN & signed-zero handling, guarded division/shift traps, and explicit CPU/feature validation (`--cpu`, `--features`).

---

## Target & Capability Matrix

As recorded in [`schemas/capabilities.json`](schemas/capabilities.json) and [`ROADMAP.md`](ROADMAP.md):

| Target Triple | Arch / ABI | Object Format | Interpreter | AOT (`-O0`) & PIC | Native Execution Verified |
|---|---|---|---|---|---|
| `aarch64-apple-darwin` | AArch64 / Apple ARM64 | Mach-O 64 | Verified | Supported | Yes (Apple Silicon macOS) |
| `aarch64-unknown-linux-gnu` | AArch64 / AAPCS64 | ELF64 | Verified | Supported | Yes (`linux/arm64`) |
| `x86_64-unknown-linux-gnu` | x86-64 / SysV AMD64 | ELF64 | Verified | Supported | Yes (`x86_64` GNU/Linux) |
| `x86_64-pc-windows-msvc` | x86-64 / Win64 | PE/COFF | Verified | Supported | Yes (`x86_64` Windows) |

### Milestone Roadmap
- **M01 — Foundation (`F01`–`F08`)**: `DONE` — Schema-driven HIR, dominance/CFG verifier, reference interpreter with checked memory, CLI, C11 ABI & fuzz/bench harnesses.
- **M02 — Native AOT Core (`N01`–`N06`)**: `DONE` — AArch64 encoder/selector, linear-scan regalloc, Mach-O 64 writer, differential execution & C interop.
- **M03 — P0 Portability (`P01`–`P05`)**: `DONE` — ELF64 (ARM64 + x86-64), x86-64 SysV & Win64 encoders/codegen, PE/COFF writer, cross-host determinism & SDK layout.
- **M04 — Optimizer (`O01`–`O06`)**: `NEXT` — Revision-aware analysis manager, SCCP/GVN/DCE, Memory SSA, LICM, bounded e-graph & scalar `O1`/`O2`.
- **M05–M07**: `PLANNED` — SIMD/Vector engine (NEON, SSE2/AVX2), JIT & experimental Native Fragment Execution (NFE), and explicit GPU compute kernels.

---

## Quick Start

### Prerequisites
- Pinned **Zig `0.17.1`** (`build.zig` enforces the exact pinned release).

### Build & Verify

```sh
zig build fmt-check
zig build
zig build test --summary all
```

### CLI Usage

```sh
# Inspect supported targets and capabilities
./zig-out/bin/hadron targets
./zig-out/bin/hadron target-info --target=x86_64-pc-windows-msvc --json

# Run a verified HIR function on the differential reference interpreter
./zig-out/bin/hadron run --func=sum --arg=i64:100 sum.hir

# Cross-emit relocatable objects with zero external toolchain invocation
./zig-out/bin/hadron build --emit=obj --target=aarch64-apple-darwin -o sum.macos.o sum.hir
./zig-out/bin/hadron build --emit=obj --target=x86_64-unknown-linux-gnu -o sum.linux.o sum.hir
./zig-out/bin/hadron build --emit=obj --target=x86_64-pc-windows-msvc -o sum.win64.obj sum.hir
./zig-out/bin/hadron build --pic --target=x86_64-unknown-linux-gnu -o sum.pic.o sum.hir   # for a Linux shared library
./zig-out/bin/hadron build --no-unwind-tables -o sum.small.o sum.hir                      # without tables for debuggers
./zig-out/bin/hadron build --no-line-tables -o sum.nolines.o sum.hir                      # without the source lines from `loc`
./zig-out/bin/hadron archive -o libsum.a sum.linux.o
./zig-out/bin/hadron link -o app start.o libsum.a   # static x86-64 Linux executable; start.o defines _start
```

---

## Embedding `libhadron` (C11 SDK)

Building produces a self-contained SDK in `zig-out/`:
- `bin/hadron` — Compiler & HIR inspector CLI
- `include/hadron.h` — Stable C11/C++ public API header
- `include/hadron_gcmap.h` — Reader of the stack maps, for runtimes with a garbage collector
- `lib/libhadron.{a,dylib,so,lib}` — Static and shared native libraries
- `share/hadron/schemas/{hir_opcodes.json,capabilities.json}` — Machine-readable opcode and capability manifests

```c
#include "hadron.h"
#include <stdio.h>
#include <string.h>

int main(void) {
    hc_context_t *ctx = NULL;
    hc_target_t *tgt = NULL;
    hc_module_t *mod = NULL;
    hc_buffer_t *obj = NULL;
    hc_diagnostics_t *diag = NULL;

    hc_context_create(NULL, &ctx);
    const char *triple = "x86_64-unknown-linux-gnu";
    hc_target_create(ctx, (const uint8_t *)triple, strlen(triple), &tgt);

    uint32_t caps = 0;
    hc_target_get_capabilities(tgt, &caps); /* HC_CAP_INTERPRETER | HC_CAP_AOT_O0 | HC_CAP_PIC_BASELINE */

    /* Parse, verify, and emit an ELF64 relocatable object cleanly in memory: */
    /* hc_module_parse(...) -> hc_module_verify(...) -> hc_emit_object(mod, tgt, HC_OPT_O0, &obj, &diag) */

    hc_target_destroy(tgt);
    hc_context_destroy(ctx);
    return 0;
}
```

Compile and link from any C toolchain without Zig:

```sh
cc -std=c11 -Izig-out/include app.c zig-out/lib/libhadron.a -o app
```

---

## Normative Specifications

| Document | Scope |
|---|---|
| [`HIR.md`](HIR.md) | HIR grammar, type system, scalar/memory/FP semantics, verifier & diagnostics contracts |
| [`ARCHITECTURE.md`](ARCHITECTURE.md) | Internal compiler architecture, ABI, encoders, object writers, C ABI & SDK layout |
| [`ROADMAP.md`](ROADMAP.md) | Milestone sequencing, acceptance gates & verified execution ledger |
| [`AGENTS.md`](AGENTS.md) | Contributor rules, toolchain pinning & testing gates |

## License

Licensed under the [Apache License, Version 2.0](LICENSE).
