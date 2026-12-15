//! Host test step for strict draft-vs-target metadata validation across backends.
const std = @import("std");

pub fn steps(b: *std.Build, test_step: *std.Build.Step) void {
    const suite = b.createModule(.{
        .root_source_file = b.path("zig/src/core/draft_metadata_test.zig"),
        .target = b.graph.host,
        .optimize = .debug,
    });
    const run = b.addRunArtifact(b.addTest(.{ .root_module = suite }));
    b.step("test-draft-metadata-host", "Strict draft-vs-target metadata validation corpus and planted faults").dependOn(&run.step);
    test_step.dependOn(&run.step);
}
