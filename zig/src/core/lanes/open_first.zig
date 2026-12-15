//! Opt-in drafted admission commits and hands off its first token before preparing initial drafts.
const Engine = @import("engine.zig").Engine;
const be = @import("backend.zig");
const Stream = @import("stream.zig").Stream;
const open = @import("open.zig");
const ev = @import("events.zig");
const trail = @import("trail.zig");
const LogRow = @import("logprob.zig").Row;
const f = ev.f;
const str = trail.str;
const int = trail.int;

pub fn opened(e: *Engine, s: *Stream, reach: open.Reach, hook: ?be.Committed) !void {
    if (s.isCancelled()) {
        e.backend.release(s);
        return error.Cancelled;
    }
    try e.live.ensureUnusedCapacity(e.gpa, 1);
    s.context.shrinkRetainingCapacity(s.prompt_len);
    s.rows.clearRetainingCapacity();
    s.pending = null;
    s.cache_len = s.prompt_len;
    const position: u64 = s.prompt_len;
    const drawn = try e.drawFirst(s, position);
    var unread = true; // one read attempt consumes the draw whatever it returns, so it is never tried twice
    errdefer if (unread) {
        _ = e.backend.read(drawn) catch 0; // a failure before the read still gives the draw's ring slot back
    };
    const forced = try e.forcedNext(s);
    const depth = try open.firstDepth(e, s, reach);
    unread = false;
    const actual = try e.backend.read(drawn); // read forced or not, as land.zig reads a queued draw
    const value = forced orelse actual;
    if (e.log != null) {
        try trail.event(e, &.{ f("ev", str("first")), f("stream", str(s.id)), f("position", int(position)), f("drawn", int(actual)), f("token", int(value)) });
    }
    var row: [1]LogRow = undefined;
    if (s.logprobs != null) row[0] = (try e.backend.firstRow(s)).forToken(value);
    _ = try s.commit(e.gpa, &.{value}, if (s.logprobs != null) &row else &.{});
    s.pending = value;
    if (s.finished) {
        {
            // The host will not discard a finished stream if tracing fails.
            defer e.release(s);
            try trail.resolve(e);
            try trail.finish(e, s);
        }
        if (hook) |h| h.call(h.ptr);
        return;
    }
    try trail.resolve(e);
    if (hook) |h| h.call(h.ptr);
    if (s.isCancelled()) {
        e.release(s);
        return error.Cancelled;
    }
    const requests = try @import("root_copy.zig").prepare(e, &.{.{ .stream = s, .follow = &.{}, .first = .{ .value = value }, .rows = null, .start = s.prompt_len, .position = position + 1, .depth = depth }});
    e.backend.draftIn(e.arena.allocator(), requests) catch |err| {
        if (err == error.Cancelled) e.release(s);
        return err;
    };
    s.dropHeld(e.gpa);
    s.next = .{ .count = requests[0].heldDepth(e.backend) };
    if (requests[0].heldDepth(e.backend) > 0) if (e.backend.vtable.tree) |tree| if (try tree(e.backend.ptr, s, e.gpa)) |held| {
        s.next = held;
    };
    try trail.event(e, &.{ f("ev", str("draft")), f("stream", str(s.id)), f("depth", int(requests[0].depth)), f("position", int(position + 1)), f("follow", .{ .u32s = &.{value} }), f("rows", .null) });
    e.live.appendAssumeCapacity(s);
}
