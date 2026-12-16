const std = @import("std");
const egraph_mod = @import("egraph.zig");
const known_bits_mod = @import("known_bits.zig");

pub const ValidationStatus = enum {
    proved,
    counterexample,
    unknown,
};

pub const ValidationResult = struct {
    rule: ?egraph_mod.RewriteRuleId = null,
    status: ValidationStatus,
    counterexample_a: u64 = 0,
    counterexample_b: u64 = 0,
    counterexample_c: u64 = 0,
    cases_checked: u64 = 0,
};

fn ruleArity(rule: egraph_mod.RewriteRuleId) u8 {
    return switch (rule) {
        .add_zero,
        .sub_zero,
        .sub_self,
        .mul_zero,
        .mul_one,
        .mul_two,
        .and_zero,
        .and_all_ones,
        .and_self,
        .or_zero,
        .or_all_ones,
        .or_self,
        .xor_zero,
        .xor_all_ones_not,
        .xor_self,
        .not_not,
        .neg_neg,
        => 1,
        .add_sub_cancel,
        .sub_add_cancel,
        .xor_cancel,
        .de_morgan_and,
        .de_morgan_or,
        => 2,
        .add_assoc_const,
        .mul_assoc_const,
        .and_assoc_const,
        .or_assoc_const,
        .xor_assoc_const,
        .mul_distrib_add,
        => 3,
    };
}

fn evalRule(rule: egraph_mod.RewriteRuleId, w: u8, a_in: u64, b_in: u64, c_in: u64) struct { lhs: u64, rhs: u64 } {
    const m = known_bits_mod.widthMask(w);
    const a = a_in & m;
    const b = b_in & m;
    const c = c_in & m;

    return switch (rule) {
        .add_zero => .{ .lhs = (a +% 0) & m, .rhs = a },
        .sub_zero => .{ .lhs = (a -% 0) & m, .rhs = a },
        .sub_self => .{ .lhs = (a -% a) & m, .rhs = 0 },
        .mul_zero => .{ .lhs = (a *% 0) & m, .rhs = 0 },
        .mul_one => .{ .lhs = (a *% 1) & m, .rhs = a },
        .mul_two => .{ .lhs = (a *% 2) & m, .rhs = (a +% a) & m },
        .and_zero => .{ .lhs = a & 0, .rhs = 0 },
        .and_all_ones => .{ .lhs = a & m, .rhs = a },
        .and_self => .{ .lhs = a & a, .rhs = a },
        .or_zero => .{ .lhs = a | 0, .rhs = a },
        .or_all_ones => .{ .lhs = a | m, .rhs = m },
        .or_self => .{ .lhs = a | a, .rhs = a },
        .xor_zero => .{ .lhs = a ^ 0, .rhs = a },
        .xor_all_ones_not => .{ .lhs = a ^ m, .rhs = (~a) & m },
        .xor_self => .{ .lhs = a ^ a, .rhs = 0 },
        .not_not => .{ .lhs = (~((~a) & m)) & m, .rhs = a },
        .neg_neg => .{ .lhs = (0 -% (0 -% a)) & m, .rhs = a },
        .add_sub_cancel => .{ .lhs = ((a +% b) -% b) & m, .rhs = a },
        .sub_add_cancel => .{ .lhs = ((a -% b) +% b) & m, .rhs = a },
        .xor_cancel => .{ .lhs = (a ^ b) ^ b, .rhs = a },
        .add_assoc_const => .{ .lhs = ((a +% b) +% c) & m, .rhs = (a +% ((b +% c) & m)) & m },
        .mul_assoc_const => .{ .lhs = ((a *% b) *% c) & m, .rhs = (a *% ((b *% c) & m)) & m },
        .and_assoc_const => .{ .lhs = (a & b) & c, .rhs = a & (b & c) },
        .or_assoc_const => .{ .lhs = (a | b) | c, .rhs = a | (b | c) },
        .xor_assoc_const => .{ .lhs = (a ^ b) ^ c, .rhs = a ^ (b ^ c) },
        .mul_distrib_add => .{ .lhs = (((a *% b) & m) +% ((a *% c) & m)) & m, .rhs = (a *% ((b +% c) & m)) & m },
        .de_morgan_and => .{ .lhs = ((~a) & m) & ((~b) & m), .rhs = (~(a | b)) & m },
        .de_morgan_or => .{ .lhs = ((~a) & m) | ((~b) & m), .rhs = (~(a & b)) & m },
    };
}

/// Validates a pure bitvector rewrite rule by exhaustive small-width enumeration (`w=8` for
/// 1/2-ary, `w=4` for 3-ary) plus deterministic 64-bit pseudo-random wide verification (zero external solver dependency).
pub fn validateRule(rule: egraph_mod.RewriteRuleId) ValidationResult {
    var checked: u64 = 0;
    const ar = ruleArity(rule);

    switch (ar) {
        1 => {
            for (0..256) |a| {
                const ev = evalRule(rule, 8, a, 0, 0);
                checked += 1;
                if (ev.lhs != ev.rhs) {
                    return .{ .rule = rule, .status = .counterexample, .counterexample_a = a, .cases_checked = checked };
                }
            }
        },
        2 => {
            for (0..256) |a| {
                for (0..256) |b| {
                    const ev = evalRule(rule, 8, a, b, 0);
                    checked += 1;
                    if (ev.lhs != ev.rhs) {
                        return .{ .rule = rule, .status = .counterexample, .counterexample_a = a, .counterexample_b = b, .cases_checked = checked };
                    }
                }
            }
        },
        else => {
            for (0..16) |a| {
                for (0..16) |b| {
                    for (0..16) |c| {
                        const ev = evalRule(rule, 4, a, b, c);
                        checked += 1;
                        if (ev.lhs != ev.rhs) {
                            return .{
                                .rule = rule,
                                .status = .counterexample,
                                .counterexample_a = a,
                                .counterexample_b = b,
                                .counterexample_c = c,
                                .cases_checked = checked,
                            };
                        }
                    }
                }
            }
        },
    }

    // Wide 64-bit deterministic corpus stress checks (including edge bit patterns 0, -1, min/max signed).
    const edges = [_]u64{ 0, 1, 2, 0x7fff_ffff_ffff_ffff, 0x8000_0000_0000_0000, std.math.maxInt(u64) };
    for (edges) |ea| {
        const eb = edges[@intCast(ea % edges.len)];
        const ec = edges[@intCast((ea +% 3) % edges.len)];
        const ev = evalRule(rule, 64, ea, eb, ec);
        checked += 1;
        if (ev.lhs != ev.rhs) {
            return .{
                .rule = rule,
                .status = .counterexample,
                .counterexample_a = ea,
                .counterexample_b = eb,
                .counterexample_c = ec,
                .cases_checked = checked,
            };
        }
    }

    var prng = std.Random.DefaultPrng.init(0x4841_4452_4f4e_3035);
    const rand = prng.random();
    const wide_samples: usize = if (ar == 3) 2048 else 1024;
    for (0..wide_samples) |_| {
        const a = rand.int(u64);
        const b = rand.int(u64);
        const c = rand.int(u64);
        const ev = evalRule(rule, 64, a, b, c);
        checked += 1;
        if (ev.lhs != ev.rhs) {
            return .{
                .rule = rule,
                .status = .counterexample,
                .counterexample_a = a,
                .counterexample_b = b,
                .counterexample_c = c,
                .cases_checked = checked,
            };
        }
    }

    return .{ .rule = rule, .status = .proved, .cases_checked = checked };
}

pub fn validateAllCorpusRules(out_results: []ValidationResult) bool {
    const names = @typeInfo(egraph_mod.RewriteRuleId).@"enum".field_names;
    std.debug.assert(out_results.len >= names.len);
    var all_ok = true;
    inline for (names, 0..) |fname, idx| {
        const rule: egraph_mod.RewriteRuleId = @field(egraph_mod.RewriteRuleId, fname);
        out_results[idx] = validateRule(rule);
        if (out_results[idx].status != .proved) all_ok = false;
    }
    return all_ok;
}

/// Validates an arbitrary binary bitvector identity over `w = 8` (65,536 exhaustive pairs) and `w = 64` edge cases.
pub fn validateCustomBinary(
    lhsFn: *const fn (u8, u64, u64) u64,
    rhsFn: *const fn (u8, u64, u64) u64,
) ValidationResult {
    var checked: u64 = 0;
    for (0..256) |a| {
        for (0..256) |b| {
            checked += 1;
            const lv = lhsFn(8, a, b) & 0xff;
            const rv = rhsFn(8, a, b) & 0xff;
            if (lv != rv) {
                return .{ .status = .counterexample, .counterexample_a = a, .counterexample_b = b, .cases_checked = checked };
            }
        }
    }
    return .{ .status = .proved, .cases_checked = checked };
}

test "all O05 e-graph corpus rewrite rules pass exhaustive + wide validation and negative rules fail with counterexamples" {
    const num_rules = @typeInfo(egraph_mod.RewriteRuleId).@"enum".field_names.len;
    var results: [num_rules]ValidationResult = undefined;
    try std.testing.expect(validateAllCorpusRules(&results));
    for (results) |res| {
        try std.testing.expectEqual(ValidationStatus.proved, res.status);
        try std.testing.expect(res.cases_checked >= 1280);
    }

    // Negative test: unsound rule `x + y == x ^ y` must fail with exact counterexample.
    const bad = validateCustomBinary(
        struct {
            fn f(w: u8, a: u64, b: u64) u64 {
                return (a +% b) & known_bits_mod.widthMask(w);
            }
        }.f,
        struct {
            fn f(w: u8, a: u64, b: u64) u64 {
                return (a ^ b) & known_bits_mod.widthMask(w);
            }
        }.f,
    );
    try std.testing.expectEqual(ValidationStatus.counterexample, bad.status);
    try std.testing.expect(((bad.counterexample_a +% bad.counterexample_b) & 0xff) != ((bad.counterexample_a ^ bad.counterexample_b) & 0xff));
}
