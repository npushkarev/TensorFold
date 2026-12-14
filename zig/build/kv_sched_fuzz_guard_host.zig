//! Host tests for the paged KV schedule fuzzer and guard (TF_KV_SCHED_FUZZ_GUARD): the real pool, no GPU.
const std = @import("std");

pub fn steps(b: *std.Build, test_step: *std.Build.Step) void {
    const host = b.graph.host;
    const sys = b.createModule(.{ .root_source_file = b.path("zig/src/platform/sys.zig"), .target = host, .link_libc = true });
    const root = b.createModule(.{ .root_source_file = b.path("zig/src/kv_sched_fuzz_guard_host_test.zig"), .target = host, .optimize = .Debug, .link_libc = true });
    root.addImport("sys", sys);
    // only this feature's tests: the pool's own suites run under their own steps
    const filters: []const []const u8 = &.{"kv sched"};
    const run = b.addRunArtifact(b.addTest(.{ .root_module = root, .filters = filters }));
    run.has_side_effects = true;
    const cpu_engines = @import("cpu.zig").modules(b, host, .Debug).engines;
    const cpu_run = b.addRunArtifact(b.addTest(.{ .root_module = cpu_engines, .filters = filters }));
    cpu_run.has_side_effects = true;
    const step = b.step("test-kv-sched-fuzz-guard-host", "Paged KV schedule fuzzer and guard: 10k-step schedules, solo parity, faults, refusals");
    step.dependOn(&run.step);
    step.dependOn(&cpu_run.step);
    test_step.dependOn(step);
}
