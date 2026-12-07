const std = @import("std");
const Allocator = std.mem.Allocator;
const Value = std.json.Value;
const limits = @import("json.zig");
const eql = std.mem.eql;

pub const max_output = 256 * 1024;
pub const capture_bytes = 32 * 1024;
pub const message_limit = 2048;

pub const Rex = struct {
    io: std.Io,
    executable: []const u8,
    environment: *const std.process.Environ.Map,

    pub fn call(self: Rex, allocator: Allocator, endpoint: ?[]const u8, method: Method, args: anytype) !Value {
        const json = try std.json.Stringify.valueAlloc(allocator, args, .{});
        const base = [_][]const u8{ self.executable, "--autostart=false", "--timeout=2s", "--color=never" };
        const tail = [_][]const u8{ "api", "call", method.name(), json };
        var remote = base ++ .{ "-S", "" } ++ tail;
        const local = base ++ tail;
        const argv: []const []const u8 = if (endpoint) |address| blk: {
            remote[base.len + 1] = address;
            break :blk &remote;
        } else &local;
        const result = try std.process.run(allocator, self.io, .{
            .argv = argv,
            .environ_map = self.environment,
            .stdout_limit = .limited(max_output),
            .stderr_limit = .limited(16 * 1024),
            .timeout = (std.Io.Timeout{ .duration = .{ .raw = .fromSeconds(3), .clock = .awake } }).toDeadline(self.io),
        });
        switch (result.term) {
            .exited => |code| if (code != 0) return error.RexFailed,
            else => return error.RexFailed,
        }
        return limits.parse(allocator, result.stdout) catch return error.BadRexResponse;
    }

    pub fn hosts(self: Rex, allocator: Allocator) ![]const Value {
        const value = try self.call(allocator, null, .hosts, struct {}{});
        const hosts_value = field(value, "hosts") orelse return error.BadRexResponse;
        return switch (hosts_value) {
            .array => |array| array.items,
            .null => &.{},
            else => error.BadRexResponse,
        };
    }

    pub fn observe(self: Rex, allocator: Allocator, host: []const u8, method: Method, args: anytype) !Value {
        if (eql(u8, host, "@local")) return self.call(allocator, null, method, args);
        const endpoints = try self.remoteEndpoints(allocator, host);
        var last_error: anyerror = error.UnsupportedHost;
        for (endpoints) |candidate| {
            if (candidate != .string) continue;
            const endpoint = try directEndpoint(allocator, candidate.string) orelse continue;
            return self.call(allocator, endpoint, method, args) catch |err| switch (err) {
                error.RexFailed, error.Timeout => {
                    last_error = err;
                    continue;
                },
                else => return err,
            };
        }
        return last_error;
    }

    fn inputEndpoint(self: Rex, allocator: Allocator, host: []const u8) !?[]const u8 {
        if (eql(u8, host, "@local")) return null;
        for (try self.remoteEndpoints(allocator, host)) |candidate| {
            if (candidate == .string) {
                if (try directEndpoint(allocator, candidate.string)) |endpoint| return endpoint;
            }
        }
        return error.UnsupportedHost;
    }

    fn remoteEndpoints(self: Rex, allocator: Allocator, host: []const u8) ![]const Value {
        const remote_label = if (std.mem.startsWith(u8, host, "@@")) host[1..] else if (host[0] == '@')
            return error.UnknownHost
        else
            host;

        var found: ?Value = null;
        for (try self.hosts(allocator)) |entry| {
            if (stringField(entry, "label")) |label| {
                if (eql(u8, remote_label, label)) {
                    if (found != null) return error.UnknownHost;
                    found = entry;
                }
            }
        }
        const entry = found orelse return error.UnknownHost;
        const endpoints = field(entry, "endpoints") orelse return error.UnsupportedHost;
        if (endpoints != .array) return error.UnsupportedHost;
        return endpoints.array.items;
    }

    pub fn sendMessage(self: Rex, a: Allocator, host: []const u8, session: []const u8, block: []const u8, message: []const u8) !void {
        const endpoint = try self.inputEndpoint(a, host);
        const pane = try self.call(a, endpoint, .process, .{
            .session_id = session,
            .block_id = block,
            .args = struct {}{},
        });
        const last_exit = field(pane, "last_exit") orelse return error.BadRexResponse;
        if (last_exit != .null) return error.RexFailed;

        const Result = union(enum) { input: anyerror!void, timeout: std.Io.Cancelable!void };
        var buffer: [2]Result = undefined;
        var select = std.Io.Select(Result).init(self.io, &buffer);
        defer select.cancelDiscard();
        try select.concurrent(.timeout, std.Io.sleep, .{ self.io, .fromSeconds(3), .awake });
        try select.concurrent(.input, inputOnce, .{ self, endpoint, session, block, message });
        return switch (try select.await()) {
            .input => |outcome| outcome catch error.SendOutcomeUnknown,
            .timeout => error.SendOutcomeUnknown,
        };
    }

    fn inputOnce(self: Rex, endpoint: ?[]const u8, session: []const u8, block: []const u8, message: []const u8) !void {
        const base = [_][]const u8{ self.executable, "--autostart=false", "--timeout=2s", "--color=never" };
        const tail = [_][]const u8{ "send", "--submit", "-s", session, "-b", block };
        var remote = base ++ .{ "-S", "" } ++ tail;
        const local = base ++ tail;
        const argv: []const []const u8 = if (endpoint) |address| blk: {
            remote[base.len + 1] = address;
            break :blk &remote;
        } else &local;
        var child = try std.process.spawn(self.io, .{
            .argv = argv,
            .environ_map = self.environment,
            .stdin = .pipe,
            .stdout = .ignore,
            .stderr = .ignore,
        });
        defer child.kill(self.io);
        try child.stdin.?.writeStreamingAll(self.io, message);
        child.stdin.?.close(self.io);
        child.stdin = null;
        const term = try child.wait(self.io);
        if (term != .exited or term.exited != 0) return error.SendOutcomeUnknown;
    }
};

pub fn remoteSelector(allocator: Allocator, label: []const u8) ![]const u8 {
    return if (std.mem.startsWith(u8, label, "@"))
        std.fmt.allocPrint(allocator, "@{s}", .{label})
    else
        label;
}

pub const Method = enum {
    hosts,
    sessions,
    session,
    capture,
    process,

    fn name(self: Method) []const u8 {
        return switch (self) {
            .hosts => "hosts.list",
            .sessions => "session.list",
            .session => "session.view",
            .capture => "com.superlogical.terminal.format",
            .process => "com.superlogical.terminal.process",
        };
    }
};

pub fn field(value: Value, key: []const u8) ?Value {
    return if (value == .object) value.object.get(key) else null;
}

pub fn stringField(value: Value, key: []const u8) ?[]const u8 {
    const v = field(value, key) orelse return null;
    return if (v == .string) v.string else null;
}

fn directEndpoint(allocator: Allocator, endpoint: []const u8) !?[]const u8 {
    // An explicit URL avoids Rex's label lookup and environment fallback.
    if (std.mem.startsWith(u8, endpoint, "https://")) {
        const uri = std.Uri.parse(endpoint) catch return null;
        if (uri.host == null or uri.user != null or uri.password != null or uri.query != null or uri.fragment != null) return null;
        return endpoint;
    }
    if (std.mem.startsWith(u8, endpoint, "unix:///") and endpoint.len > "unix:///".len) return endpoint;
    // Rex accepts MagicDNS names without a scheme.
    if (std.ascii.endsWithIgnoreCase(endpoint, ".ts.net") and
        std.mem.indexOfNone(u8, endpoint, "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-") == null)
    {
        return try std.fmt.allocPrint(allocator, "https://{s}", .{endpoint});
    }
    // Rex's SSH transport can start a remote server as a side effect.
    return null;
}

pub fn supported(entry: Value) bool {
    const endpoints = field(entry, "endpoints") orelse return false;
    if (endpoints != .array) return false;
    var scratch: [512]u8 = undefined;
    var allocator = std.heap.FixedBufferAllocator.init(&scratch);
    for (endpoints.array.items) |endpoint| {
        if (endpoint == .string and (directEndpoint(allocator.allocator(), endpoint.string) catch null) != null)
            return true;
    }
    return false;
}
