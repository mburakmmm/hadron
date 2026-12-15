const std = @import("std");
const builtin = @import("builtin");

pub const Arch = enum {
    aarch64,
    x86_64,
};

pub const Os = enum {
    macos,
    linux,
    windows,
};

pub const Abi = enum {
    apple_arm64,
    aapcs64,
    sysv,
    win64,
};

pub const ObjectFormat = enum {
    macho,
    elf,
    coff,
};

pub const Endian = std.builtin.Endian;

/// Immutable, fully resolved target configuration.
pub const Target = struct {
    arch: Arch,
    os: Os,
    abi: Abi,
    object_format: ObjectFormat,
    endian: Endian,
    pointer_bits: u16,
    pointer_align: u32,
    canonical_triple: []const u8,

    pub const aarch64_macos: Target = .{
        .arch = .aarch64,
        .os = .macos,
        .abi = .apple_arm64,
        .object_format = .macho,
        .endian = .little,
        .pointer_bits = 64,
        .pointer_align = 8,
        .canonical_triple = "aarch64-apple-darwin",
    };

    pub const aarch64_linux: Target = .{
        .arch = .aarch64,
        .os = .linux,
        .abi = .aapcs64,
        .object_format = .elf,
        .endian = .little,
        .pointer_bits = 64,
        .pointer_align = 8,
        .canonical_triple = "aarch64-unknown-linux-gnu",
    };

    pub const x86_64_linux: Target = .{
        .arch = .x86_64,
        .os = .linux,
        .abi = .sysv,
        .object_format = .elf,
        .endian = .little,
        .pointer_bits = 64,
        .pointer_align = 8,
        .canonical_triple = "x86_64-unknown-linux-gnu",
    };

    pub const x86_64_windows: Target = .{
        .arch = .x86_64,
        .os = .windows,
        .abi = .win64,
        .object_format = .coff,
        .endian = .little,
        .pointer_bits = 64,
        .pointer_align = 8,
        .canonical_triple = "x86_64-pc-windows-msvc",
    };

    pub fn pointerBytes(self: Target) u32 {
        return @divExact(self.pointer_bits, 8);
    }

    pub fn native() error{UnsupportedTarget}!Target {
        return switch (builtin.cpu.arch) {
            .aarch64 => switch (builtin.os.tag) {
                .macos => aarch64_macos,
                .linux => aarch64_linux,
                else => error.UnsupportedTarget,
            },
            .x86_64 => switch (builtin.os.tag) {
                .linux => x86_64_linux,
                .windows => x86_64_windows,
                else => error.UnsupportedTarget,
            },
            else => error.UnsupportedTarget,
        };
    }

    pub fn fromTriple(triple: []const u8) error{UnsupportedTarget}!Target {
        if (std.mem.eql(u8, triple, "native")) return native();

        if (std.mem.eql(u8, triple, "aarch64-apple-darwin") or
            std.mem.eql(u8, triple, "arm64-apple-darwin") or
            std.mem.eql(u8, triple, "aarch64-apple-macos") or
            std.mem.eql(u8, triple, "arm64-apple-macos"))
        {
            return aarch64_macos;
        }

        if (std.mem.eql(u8, triple, "aarch64-unknown-linux-gnu") or
            std.mem.eql(u8, triple, "aarch64-linux-gnu") or
            std.mem.eql(u8, triple, "arm64-linux-gnu"))
        {
            return aarch64_linux;
        }

        if (std.mem.eql(u8, triple, "x86_64-unknown-linux-gnu") or
            std.mem.eql(u8, triple, "x86_64-linux-gnu") or
            std.mem.eql(u8, triple, "amd64-linux-gnu"))
        {
            return x86_64_linux;
        }

        if (std.mem.eql(u8, triple, "x86_64-pc-windows-msvc") or
            std.mem.eql(u8, triple, "x86_64-windows-msvc") or
            std.mem.eql(u8, triple, "x86_64-pc-windows-gnu") or
            std.mem.eql(u8, triple, "x86_64-windows-gnu"))
        {
            return x86_64_windows;
        }

        return error.UnsupportedTarget;
    }
};

test "target triple normalization and unsupported rejection" {
    const mac = try Target.fromTriple("arm64-apple-darwin");
    try std.testing.expectEqualStrings("aarch64-apple-darwin", mac.canonical_triple);
    try std.testing.expectEqual(ObjectFormat.macho, mac.object_format);
    try std.testing.expectEqual(@as(u16, 64), mac.pointer_bits);

    const lin_x64 = try Target.fromTriple("x86_64-linux-gnu");
    try std.testing.expectEqual(Abi.sysv, lin_x64.abi);
    try std.testing.expectEqual(ObjectFormat.elf, lin_x64.object_format);

    const win_x64 = try Target.fromTriple("x86_64-windows-msvc");
    try std.testing.expectEqual(Abi.win64, win_x64.abi);
    try std.testing.expectEqual(ObjectFormat.coff, win_x64.object_format);

    const nat = try Target.fromTriple("native");
    try std.testing.expect(nat.pointer_bits == 64);

    try std.testing.expectError(error.UnsupportedTarget, Target.fromTriple("mips-unknown-elf"));
    try std.testing.expectError(error.UnsupportedTarget, Target.fromTriple(""));
}
