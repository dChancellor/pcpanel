const std = @import("std");
const pcpanel = @import("pcpanel.zig");

const c = @cImport({
    @cInclude("hidapi/hidapi.h");
});

const EventKind = enum {
    rotate,
    press,
};
const InputType = enum {
    knob,
    slider,
};

const InputEvent = struct {
    inputType: InputType,
    kind: EventKind,
    index: u8, // which knob - 0x00-0x08
    value: u8, // 0-255 for rotation, 0/1 for press
};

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

fn setVolumeForSink(sink: []const u8, value: u8) !void {
    const volume_f32: f32 = @as(f32, @floatFromInt(value)) / 255.0;

    var buf: [32]u8 = undefined;
    const vol_str = try std.fmt.bufPrint(&buf, "{d:.3}", .{volume_f32});

    std.log.info(
        "Calling wpctl: wpctl set-volume {s} {s}",
        .{ sink, vol_str },
    );

    var argv = [_][]const u8{
        "wpctl",
        "set-volume",
        sink,
        vol_str,
    };

    var child = std.process.Child.init(&argv, std.heap.page_allocator);
    child.stdin_behavior = .Ignore;
    child.stdout_behavior = .Ignore;
    child.stderr_behavior = .Ignore;

    const term = try child.spawnAndWait();
    if (term.Exited != 0) {
        std.log.err("wpctl exited with code {d}", .{term.Exited});
    }
}

fn decodeEvent(buf: []const u8) ?InputEvent {
    if (buf.len < 3) return null;

    const raw_kind = buf[0];
    const index = buf[1];
    const value = buf[2];

    const kind = switch (raw_kind) {
        0x01 => EventKind.rotate,
        0x02 => EventKind.press,
        else => {
            // Something wrong happened
            std.log.err("Unknown event type: {d}", .{raw_kind});
            return null;
        },
    };

    return InputEvent{
        .inputType = if (index <= 0x04) InputType.knob else InputType.slider,
        .kind = kind,
        .index = index,
        .value = value,
    };
}

pub fn setDefaultAudioOutput(sink_id: []const u8) !void {
    std.log.info(
        "Calling wpctl: wpctl set-default {s}",
        .{ sink_id, },
    );

    var argv = [_][]const u8{
        "wpctl",
        "set-default",
        sink_id,
    };

    var child = std.process.Child.init(&argv, std.heap.page_allocator);
    child.stdin_behavior = .Ignore;
    child.stdout_behavior = .Ignore;
    child.stderr_behavior = .Ignore;

    const term = try child.spawnAndWait();
    if (term.Exited != 0) {
        std.log.err("wpctl exited with code {d}", .{term.Exited});
    }
    return;
}

pub fn main() !void {
    try initialize_hidapi();
    defer _ = c.hid_exit();

    const vendor_id: u16 = 0x0483;
    const product_id: u16 = 0xA3C5;
    // const device = try openFirstInterfaceWithTest(vendor_id, product_id);
    const device = try open_device(vendor_id, product_id);
    defer c.hid_close(device);

    // logAllPcpanelInterfaces(vendor_id, product_id);
const red = pcpanel.LedColor{ .r = 0, .g = 255, .b = 0 };
try pcpanel.sendAllColorPro(device, red);

std.log.info("Sent ALL_COLOR packet", .{});

    var buf: [64]u8 = undefined;

    const headphone_sink_id = try lookupSinkIdByDescription(HEADPHONE_NAME);
    const external_speaker_sink_id = try lookupSinkIdByDescription(EXTERNAL_SPEAKER_NAME);

    while (true) {
        const res = c.hid_read(device, &buf, buf.len);
        if (res < 0) {
            std.log.err("hid_read error (res = {d}", .{res});
            break;
        }

        const count: usize = @intCast(res);
        const slice = buf[0..count];

        if (decodeEvent(slice)) |event| {
            switch (event.kind) {
                .rotate => {
                    switch (event.inputType) {
                        .knob => std.log.info("Knob {d} rotated, value = {d}", .{ event.index, event.value }),
                        .slider => std.log.info("Slider {d} pushed, value = {d}", .{ event.index, event.value }),
                    }
                    switch (event.index) {
                        0 => {
                            setVolumeForSink(external_speaker_sink_id, event.value) catch |err| {
                                std.log.err("Failed to set speaker volume: {any}", .{err});
                            };
                        },
                        1 => {
                            setVolumeForSink(headphone_sink_id, event.value) catch |err| {
                                std.log.err("Failed to set headphone volume: {any}", .{err});
                            };
                        },
                        else => {
                        },
                    }
                },
                .press => {
                    const state = if (event.value == 0x01) "pressed" else "released";
                    std.log.info("Knob {d} {s}", .{ event.index, state });
                    switch (event.index) {
                        0 => {
                            setDefaultAudioOutput(external_speaker_sink_id) catch |err| {
                                std.log.err("Failed to set default output: {any}", .{err});
                            };
                            try pcpanel.setKnobRingStatic(device, event.index, pcpanel.LedColor{ .r = 255, .g = 0, .b = 0});
                        },
                        1 => {
                            setDefaultAudioOutput(headphone_sink_id) catch |err| {
                                std.log.err("Failed to set default output: {any}", .{err});
                            };

                            try pcpanel.setKnobRingStatic(device, event.index, pcpanel.LedColor{ .r = 255, .g = 0, .b = 0});
                        },
                        else => {
                        }
                    }
                },
            }
        }
    }
}

pub fn initialize_hidapi() !void {
    std.log.info("Initializing hidapi", .{});
    const result = c.hid_init();
    if (result != 0) {
        std.log.debug("hid_init failed with code {d}\n", .{result});
        return;
    }
    std.log.info("Hidapi initialized", .{});
}

pub fn open_device(vendor_id: u16, product_id: u16) !*c.hid_device {
    const device = c.hid_open(vendor_id, product_id, null);
    if (device == null) {
        std.log.err(
            "Could not open device (VID=0x{x}, PID=0x{x})\n",
            .{ vendor_id, product_id },
        );
        return error.OpenFailed;
    }

    std.log.info("Succesfully opened the PCPanel device", .{});
    return device.?;
}


fn openFirstInterfaceWithTest(
    vendor_id: u16,
    product_id: u16,
) !pcpanel.HidDevice {
    const info = c.hid_enumerate(vendor_id, product_id);
    if (info == null) return error.NoDevice;
    defer c.hid_free_enumeration(info);

    var cur = info;
    var idx: usize = 0;
    while (cur != null) : (cur = cur.*.next) {
        const path = cur.*.path;
        std.log.info("Trying iface {d} (path={s})", .{ idx, std.mem.span(path) });

        const dev_ptr = c.hid_open_path(path);
        if (dev_ptr == null) {
            std.log.err("  -> hid_open_path failed", .{});
        } else {
            const dev: pcpanel.HidDevice = @ptrCast(dev_ptr);

            // Try a test LED here:
            const color = pcpanel.LedColor{ .r = 0, .g = 0, .b = 255 };
            const res = pcpanel.setKnobLed(dev, 0, color, 255);
            if (res) |_| {
                std.log.info("  -> LED command succeeded on iface {d}", .{idx});
            } else |err| {
                std.log.err("  -> LED command failed on iface {d}: {any}", .{ idx, err });
            }

            // Keep device open only if you want to use this iface in main loop:
            // For now, close and try the next one:
            c.hid_close(dev_ptr);
        }

        idx += 1;
    }

    return error.NoWorkingInterface;
}
fn logAllPcpanelInterfaces(vendor_id: u16, product_id: u16) void {
    const info = c.hid_enumerate(vendor_id, product_id);
    if (info == null) {
        std.log.err("No devices found for VID=0x{x}, PID=0x{x}", .{ vendor_id, product_id });
        return;
    }
    defer c.hid_free_enumeration(info);

    var cur = info;
    var idx: usize = 0;
    while (cur != null) : (cur = cur.*.next) {
        const path = std.mem.span(cur.*.path);
        std.log.info(
            "HID iface {d}: path={s}, usage_page=0x{x}, usage=0x{x}",
            .{ idx, path, cur.*.usage_page, cur.*.usage },
        );

        // ❌ REMOVE or comment out any manufacturer/product logging like this:
        // const manufacturer = cur.*.manufacturer_string;
        // const product = cur.*.product_string;
        // std.log.info(
        //     "           manufacturer={?s}, product={?s}",
        //     .{ manufacturer, product },
        // );

        idx += 1;
    }
}
