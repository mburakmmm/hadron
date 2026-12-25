//! A fast hash for small fixed-size keys of compiler tables. Not for untrusted sizes of input: the
//! tables it serves are bounded by the work budgets.
const std = @import("std");

/// Folds `word` into `state`: the two halves of a 64 x 64 -> 128 bit product.
pub inline fn mix(state: u64, word: u64) u64 {
    const p = @as(u128, state ^ word ^ 0x9e3779b97f4a7c15) * 0xd6e8feb86659fd93;
    return @as(u64, @truncate(p)) ^ @as(u64, @truncate(p >> 64)) ^ std.math.rotl(u64, state, 23);
}

test "mix spreads small keys over the top and bottom bits" {
    var low: std.StaticBitSet(256) = .empty;
    var high: std.StaticBitSet(256) = .empty;
    for (0..1024) |i| {
        const h = mix(mix(0, i), 0);
        low.set(@as(u8, @truncate(h)));
        high.set(@as(u8, @truncate(h >> 56)));
    }
    try std.testing.expect(low.count() > 230 and high.count() > 230);
}
