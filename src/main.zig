const std = @import("std");
const mcp = @import("mcp.zig");
const Rex = @import("rex.zig").Rex;
const Io = std.Io;
const eql = std.mem.eql;

const request_limit = 16 * 1024;
const connection_limit = 8;
var stopping: std.atomic.Value(bool) = .init(false);

const Config = struct {
    address: Io.net.IpAddress,
    authority: []const u8,
    host: ?[]const u8,
    origin: ?[]const u8,
    rex: []const u8,
    allow_pane_input: bool,
};

const Server = struct {
    config: Config,
    rex: Rex,
    gpa: std.mem.Allocator,
    active: std.atomic.Value(u32) = .init(0),
    sending: std.atomic.Value(bool) = .init(false),

    fn connection(self: *Server, stream: Io.net.Stream) void {
        const io = self.rex.io;
        defer stream.close(io);
        defer _ = self.active.fetchSub(1, .monotonic);

        const Outcome = union(enum) { request: anyerror!void, deadline: Io.Cancelable!void };
        var queue: [2]Outcome = undefined;
        var select: Io.Select(Outcome) = .init(io, &queue);
        defer select.cancelDiscard();
        select.concurrent(.deadline, Io.sleep, .{ io, .fromSeconds(8), .awake }) catch return;
        select.concurrent(.request, serve, .{ self, stream }) catch return;
        _ = select.await() catch return;
    }

    fn serve(self: *Server, stream: Io.net.Stream) !void {
        const io = self.rex.io;
        var read_buffer: [8 * 1024]u8 = undefined;
        var write_buffer: [4096]u8 = undefined;
        var reader = stream.reader(io, &read_buffer);
        var writer = stream.writer(io, &write_buffer);
        var http = std.http.Server.init(&reader.interface, &writer.interface);
        var request = try http.receiveHead();

        if (request.head.expect != null) {
            request.head.expect = null;
            return respond(&request, .expectation_failed, "");
        }
        if (self.headerError(&request)) |status| return respond(&request, status, "");
        const is_mcp = eql(u8, request.head.target, "/mcp");
        if (eql(u8, request.head.target, "/healthz") and request.head.method == .GET)
            return respond(&request, .ok, "{\"status\":\"ok\"}");
        if (!is_mcp) return respond(&request, .not_found, "");
        if (request.head.method != .POST) {
            return request.respond("", .{
                .keep_alive = false,
                .status = .method_not_allowed,
                .extra_headers = &.{.{ .name = "allow", .value = "POST" }},
            });
        }

        const content_type = request.head.content_type orelse "";
        const media_type = std.mem.trim(u8, content_type[0 .. std.mem.indexOfScalar(u8, content_type, ';') orelse content_type.len], " \t");
        if (!std.ascii.eqlIgnoreCase(media_type, "application/json"))
            return respond(&request, .unsupported_media_type, "");
        if (request.head.transfer_compression != .identity)
            return respond(&request, .unsupported_media_type, "");
        if (request.head.content_length orelse 0 > request_limit)
            return respond(&request, .payload_too_large, "");

        var arena = std.heap.ArenaAllocator.init(self.gpa);
        defer arena.deinit();
        const allocator = arena.allocator();
        var body_buffer: [4096]u8 = undefined;
        const body_reader = request.readerExpectNone(&body_buffer);
        const body = body_reader.allocRemaining(allocator, .limited(request_limit)) catch |err| switch (err) {
            error.StreamTooLong => return respond(&request, .payload_too_large, ""),
            else => return err,
        };
        const input = if (self.config.allow_pane_input) &self.sending else null;
        const result = try mcp.handle(allocator, self.rex, input, body);
        try respond(&request, result.status, result.body);
    }

    fn headerError(self: *const Server, request: *const std.http.Server.Request) ?std.http.Status {
        var hosts: usize = 0;
        var origins: usize = 0;
        var versions: usize = 0;
        var unsupported_version = false;
        var headers = request.iterateHeaders();
        while (headers.next()) |header| {
            if (std.ascii.eqlIgnoreCase(header.name, "host")) {
                hosts += 1;
                const valid_host = std.ascii.eqlIgnoreCase(header.value, self.config.authority) or
                    if (self.config.host) |host| std.ascii.eqlIgnoreCase(header.value, host) else false;
                if (!valid_host) return .forbidden;
            }
            if (std.ascii.eqlIgnoreCase(header.name, "origin")) {
                origins += 1;
                if (!eql(u8, header.value, self.config.origin orelse return .forbidden)) return .forbidden;
            }
            if (std.ascii.eqlIgnoreCase(header.name, "mcp-protocol-version")) {
                versions += 1;
                unsupported_version = !mcp.supportedVersion(header.value);
            }
        }
        if (hosts != 1 or origins > 1) return .forbidden;
        if (versions > 1 or unsupported_version) return .bad_request;
        return null;
    }
};

fn respond(request: *std.http.Server.Request, status: std.http.Status, body: []const u8) !void {
    return request.respond(body, .{
        .keep_alive = false,
        .status = status,
        .extra_headers = &.{
            .{ .name = "content-type", .value = "application/json" },
            .{ .name = "cache-control", .value = "no-store" },
        },
    });
}

fn parseConfig(a: std.mem.Allocator, args: []const [:0]const u8) !Config {
    var bind: []const u8 = "127.0.0.1";
    var port: u16 = 8081;
    var host: ?[]const u8 = null;
    var origin: ?[]const u8 = null;
    var rex: []const u8 = "rex";
    var allow_pane_input = false;
    var i: usize = 0;
    while (i < args.len) {
        const name = args[i];
        if (eql(u8, name, "--allow-pane-input")) {
            allow_pane_input = true;
            i += 1;
            continue;
        }
        if (i + 1 >= args.len) return error.InvalidArguments;
        const value = args[i + 1];
        const invalid_chars = if (eql(u8, name, "--rex")) "\t\r\n" else " \t\r\n";
        if (value.len == 0 or std.mem.indexOfAny(u8, value, invalid_chars) != null)
            return error.InvalidArguments;
        if (eql(u8, name, "--bind")) {
            bind = value;
        } else if (eql(u8, name, "--port")) {
            port = std.fmt.parseInt(u16, value, 10) catch return error.InvalidArguments;
        } else if (eql(u8, name, "--host")) {
            host = value;
        } else if (eql(u8, name, "--origin")) {
            origin = value;
        } else if (eql(u8, name, "--rex")) {
            rex = value;
        } else {
            return error.InvalidArguments;
        }
        i += 2;
    }
    if (port == 0) return error.InvalidArguments;
    const address = Io.net.IpAddress.parse(bind, port) catch return error.InvalidBindAddress;
    const allowed = switch (address) {
        .ip4 => |ip| ip.bytes[0] == 127 or (ip.bytes[0] == 100 and ip.bytes[1] & 0xc0 == 0x40),
        .ip6 => |ip| eql(u8, &ip.bytes, &Io.net.Ip6Address.loopback(port).bytes) or
            eql(u8, ip.bytes[0..6], &.{ 0xfd, 0x7a, 0x11, 0x5c, 0xa1, 0xe0 }),
    };
    if (!allowed) return error.InvalidBindAddress;
    return .{
        .address = address,
        .authority = try std.fmt.allocPrint(a, "{f}", .{address}),
        .host = host,
        .origin = origin,
        .rex = rex,
        .allow_pane_input = allow_pane_input,
    };
}

fn stop(_: std.posix.SIG) callconv(.c) void {
    stopping.store(true, .monotonic);
}

pub fn main(init: std.process.Init) !void {
    const a = init.arena.allocator();
    const args = try init.minimal.args.toSlice(a);
    if (args.len == 2 and eql(u8, args[1], "--help")) {
        try Io.File.stdout().writeStreamingAll(init.io, "rex-mesh-mcp [--bind IP] [--port PORT] [--host HOST:PORT] [--origin ORIGIN] [--rex PATH] [--allow-pane-input]\n");
        return;
    }
    const config = parseConfig(a, args[1..]) catch |err| {
        std.log.err("invalid gateway configuration ({s})", .{@errorName(err)});
        std.process.exit(2);
    };
    var environment: std.process.Environ.Map = .init(a);
    var iterator = init.environ_map.iterator();
    while (iterator.next()) |entry| {
        if (!std.mem.startsWith(u8, entry.key_ptr.*, "REX_"))
            try environment.put(entry.key_ptr.*, entry.value_ptr.*);
    }
    var handler: Server = .{
        .config = config,
        .gpa = init.gpa,
        .rex = .{ .io = init.io, .executable = config.rex, .environment = &environment },
    };

    const action: std.posix.Sigaction = .{
        .handler = .{ .handler = stop },
        .mask = std.mem.zeroes(std.posix.sigset_t),
        .flags = 0,
    };
    std.posix.sigaction(.TERM, &action, null);
    std.posix.sigaction(.INT, &action, null);
    var listener = config.address.listen(init.io, .{ .reuse_address = true }) catch {
        std.log.err("gateway could not bind to the configured address and port", .{});
        std.process.exit(1);
    };
    defer listener.deinit(init.io);
    var connections: Io.Group = .init;
    defer connections.cancel(init.io);

    std.log.info("gateway listening in {s} mode", .{if (config.allow_pane_input) "pane input" else "read-only"});
    while (!stopping.load(.monotonic)) {
        var fds = [_]std.posix.pollfd{.{ .fd = listener.socket.handle, .events = std.posix.POLL.IN, .revents = 0 }};
        const ready = try std.posix.poll(&fds, 200);
        if (stopping.load(.monotonic)) break;
        if (ready == 0) continue;
        if (fds[0].revents & std.posix.POLL.IN == 0) return error.ListenerFailed;
        const stream = listener.accept(init.io) catch |err| switch (err) {
            error.ConnectionAborted, error.WouldBlock => continue,
            else => return err,
        };
        if (handler.active.load(.monotonic) >= connection_limit) {
            stream.close(init.io);
            continue;
        }
        _ = handler.active.fetchAdd(1, .monotonic);
        connections.concurrent(init.io, Server.connection, .{ &handler, stream }) catch {
            _ = handler.active.fetchSub(1, .monotonic);
            stream.close(init.io);
        };
    }
    std.log.info("gateway stopping", .{});
}
