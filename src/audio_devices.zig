const AudioOutputInfo = struct {
    id: i64,
    desc: []const u8,
    device_class: []const u8,
    virtual: ?std.json.Value,
};

const EXTERNAL_SPEAKER_NAME = "External Speakers";
const HEADPHONE_NAME = "Headphones";

fn runPwDumpFiltered(allocator: std.mem.Allocator) ![]const u8 {
    // I hate this, but zig hated the json from pw-dump even more. It thought it wasn't valid json no matter what I tried
    const cmd =
        \\pw-dump -N | jq -c '.[]
        \\  | select(.type == "PipeWire:Interface:Node")
        \\  | select(.info.props["media.class"] == "Audio/Sink")
        \\  | select(.info.props["node.virtual"] == null)
        \\  | { id, desc: .info.props["node.description"], device_class: .info.props["device.class"], virtual: .info.props["node.virtual"] }'
    ;

    var argv = [_][]const u8{
        "sh",
        "-c",
        cmd,
    };

    const result = try std.process.Child.run(.{
        .argv = &argv,
        .allocator = allocator,
        .max_output_bytes = 10 * 1024 * 1024,
    });

    if (result.term != .Exited or result.term.Exited != 0) {
        std.log.err("Pipeline failed; stderr:\n{s}", .{result.stderr});
        return error.PipelineFailed;
    }

    return result.stdout;
}

pub fn lookupSinkIdByDescription(name: []const u8) ![]const u8 {
    const allocator = std.heap.page_allocator;

    const out = try runPwDumpFiltered(allocator);
    defer allocator.free(out);

    var lines = std.mem.splitScalar(u8, out, '\n');

    while (lines.next()) |line| {
        const trimmed = std.mem.trim(u8, line, " \r\n\t");
        if (trimmed.len == 0) continue;

        var parsed = try std.json.parseFromSlice(
            std.json.Value,
            allocator,
            trimmed,
            .{ .ignore_unknown_fields = true },
        );
        defer parsed.deinit();

        const root = parsed.value;
        if (root != .object) continue;
        const obj = root.object;

        const desc_val = obj.get("desc") orelse continue;
        if (desc_val != .string) continue;

        if (!std.mem.eql(u8, desc_val.string, name)) continue;

        const id_val = obj.get("id") orelse continue;
        if (id_val != .integer or id_val.integer < 0) continue;

        const buf = try allocator.alloc(u8, 16);
        const id_str = try std.fmt.bufPrint(buf, "{d}", .{id_val.integer});

        std.log.info("Matched sink \"{s}\" => id \"{s}\"", .{ name, id_str });
        return id_str;
    }

    std.log.err("No sink found with desc == \"{s}\"", .{name});
    return error.SinkNotFound;
}
