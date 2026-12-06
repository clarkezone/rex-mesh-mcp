const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const module = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
        .link_libc = target.result.os.tag == .macos,
    });
    const exe = b.addExecutable(.{ .name = "rex-mesh-mcp", .root_module = module });
    b.installArtifact(exe);
    const integration = b.addSystemCommand(&.{ "python3", "tests/integration.py" });
    integration.addArtifactArg(exe);
    b.step("test", "Run HTTP integration tests against a synthetic Rex CLI").dependOn(&integration.step);
}
