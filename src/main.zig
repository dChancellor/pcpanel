const std = @import("std");
const panel = @import("setup/panel.zig");
const audio_devices = @import("setup/audio_devices.zig");
const controls = @import("controls/controls.zig");
const events = @import("input/events.zig");
const led = @import("output/led.zig");
const hid = @import("setup/hid_bindings.zig");

const c = hid.c;

pub fn main() !void {
    try panel.initialize_hidapi();
    defer _ = c.hid_exit();

    const device = try panel.open_device();
    defer c.hid_close(device);

    var buf: [64]u8 = undefined;

    // TODO - remove this line or make it a cool intro
    // try led.sendColorAll(device, led.LedColor{ .r = 0, .g = 255, .b = 255 });
    try led.testingReport(device);

    try audio_devices.setup();

    while (true) {
        const res = c.hid_read(device, &buf, buf.len);
        if (res < 0) {
            std.log.err("hid_read error (res = {d}", .{res});
            break;
        }

        const count: usize = @intCast(res);
        const slice = buf[0..count];

        if (events.decodeEvent(slice)) |event| {
            switch (event.kind) {
                .moved => {
                    try events.inputMoved(event, device);
                },
                .pressed => {
                    try events.knobPushed(event, device);
                },
            }
        }
    }
}
