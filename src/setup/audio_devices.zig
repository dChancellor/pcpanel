const std = @import("std");

const PwAudioOutputInfo = struct {
    id: i64,
    desc: []const u8,
    device_class: []const u8,
    virtual: ?std.json.Value,
};

pub const NameToKnobMap = std.StringHashMap(u8);
pub const KnobToSinkMap = std.AutoHashMap(u8, []const u8);

pub var name_to_knob_map: NameToKnobMap = undefined;
pub var knob_to_sink_map: KnobToSinkMap = undefined;

pub fn getSinkIdFromKnob(knob_id: u8) ?[]const u8 {
    return knob_to_sink_map.get(knob_id);
}
pub fn getKnobFromName(name: []const u8) ?u8 {
    return name_to_knob_map.get(name);
}
pub fn getKnobFromSinkId(_: []const u8) ?u8 {
    // TODO - actually fill this out
    return 1;
}
pub fn getNameFromKnob(_: u8) ?[]const u8 {
    // TODO - actually fill this out
    return "1";
}

pub fn setup() !void {
    const allocator = std.heap.page_allocator;

    knob_to_sink_map = KnobToSinkMap.init(allocator);
    name_to_knob_map = NameToKnobMap.init(allocator);
    // TODO - these will eventually come from some UI or something
    try name_to_knob_map.put("Headphones", 0);
    try name_to_knob_map.put("External Speakers", 1);

    const rawAudioOutputs = try runPwDumpFiltered(allocator);
    defer allocator.free(rawAudioOutputs);

    var lines = std.mem.splitScalar(u8, rawAudioOutputs, '\n');

    // TODO - maybe clean this up at some point cause its kinda gross
    while (lines.next()) |line| {
        const trimmed = std.mem.trim(u8, line, " \r\n\t");
        if (trimmed.len == 0) continue;

        var parsed = try parseJsonObject(allocator, trimmed);
        defer parsed.deinit();

        const obj = parsed.value.object;

        const desc = getDescriptionFromPwOutput(obj) catch continue;

        const knob = getKnobFromName(desc) orelse continue;

        const id_str = getIdFromPwOutput(allocator, obj) catch continue;

        try knob_to_sink_map.put(knob, id_str);
    }
}

fn parseJsonObject(allocator: std.mem.Allocator, line: []const u8) !std.json.Parsed(std.json.Value) {
    var parsed = try std.json.parseFromSlice(
        std.json.Value,
        allocator,
        line,
        .{ .ignore_unknown_fields = true },
    );

    if (parsed.value != .object) {
        parsed.deinit();
        return error.NotAnObject;
    }

    return parsed;
}

fn getIdFromPwOutput(allocator: std.mem.Allocator, obj: std.json.ObjectMap) ![]const u8 {
    const id_val = obj.get("id") orelse return error.MissingId;
    if (id_val != .integer or id_val.integer < 0) return error.InvalidId;
    const buf = try allocator.alloc(u8, 16);
    const id_str = try std.fmt.bufPrint(buf, "{d}", .{id_val.integer});
    return allocator.dupe(u8, id_str);
}

fn getDescriptionFromPwOutput(obj: std.json.ObjectMap) ![]const u8 {
    const desc_val = obj.get("desc") orelse return error.MissingDesc;
    if (desc_val != .string) return error.DescNotString;
    return desc_val.string;
}

fn runPwDumpFiltered(allocator: std.mem.Allocator) ![]u8 {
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
