const std = @import("std");

pub fn parse(allocator: std.mem.Allocator, bytes: []const u8) !std.json.Value {
    // Limit depth before parsing or serializing values returned by Rex.
    var depth: usize = 0;
    var quoted = false;
    var escaped = false;
    for (bytes) |byte| {
        if (quoted) {
            if (escaped) {
                escaped = false;
            } else if (byte == '\\') {
                escaped = true;
            } else if (byte == '"') {
                quoted = false;
            }
        } else switch (byte) {
            '"' => quoted = true,
            '{', '[' => {
                depth += 1;
                if (depth > 128) return error.JsonTooDeep;
            },
            '}', ']' => {
                if (depth == 0) return error.InvalidJson;
                depth -= 1;
            },
            else => {},
        }
    }
    return std.json.parseFromSliceLeaky(std.json.Value, allocator, bytes, .{ .max_value_len = bytes.len });
}
