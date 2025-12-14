const std = @import("std");

// Sets the volume for a given output device sink id
pub fn setVolumeForSink(sink: []const u8, value: u8) !void {
    var buf: [32]u8 = undefined;
    const volume_f32: f32 = @as(f32, @floatFromInt(value)) / 255.0;
    const vol_str = try std.fmt.bufPrint(&buf, "{d:.3}", .{volume_f32});
    try commandWpctl(sink, "set-volume", vol_str);
}

// Sets the default output device for the OS
pub fn setDefaultAudioOutput(sink_id: []const u8) !void {
    try commandWpctl(sink_id, "set-default", null);
}

fn commandWpctl(sink: []const u8, command: []const u8, value: ?[]const u8) !void {
    var argv: []const []const u8 = undefined;

    if (value) |val| {
        argv = &[_][]const u8{
            "wpctl",
            command,
            sink,
            val,
        };
    } else {
        argv = &[_][]const u8{
            "wpctl",
            command,
            sink,
        };
    }

    var child = std.process.Child.init(argv, std.heap.page_allocator);
    child.stdin_behavior = .Ignore;
    child.stdout_behavior = .Ignore;
    child.stderr_behavior = .Ignore;

    const term = try child.spawnAndWait();
    if (term.Exited != 0) {
        std.log.err("wpctl exited with code {d}", .{term.Exited});
    }
}
