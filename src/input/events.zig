const std = @import("std");
const controls = @import("../controls/controls.zig");
const audio_devices = @import("../setup/audio_devices.zig");
const config = @import("../config/config.zig");
const led = @import("../output/led.zig");
const hid_bindings = @import("../setup/hid_bindings.zig");

const EventKind = enum {
    moved,
    pressed,
};
const InputType = enum {
    knob,
    slider,
};
const InputEvent = struct {
    inputType: InputType,
    kind: EventKind,
    index: u8, // which knob or slider is being used - 0x00-0x08
    value: u8, // 0-255 for rotation/slider height, 0/1 for press (only if knob)
};

pub fn decodeEvent(buf: []const u8) ?InputEvent {
    if (buf.len < 3) return null;
    const raw_kind = buf[0];
    const index = buf[1];
    const value = buf[2];
    const kind = switch (raw_kind) {
        0x01 => EventKind.moved,
        0x02 => EventKind.pressed,
        else => {
            std.log.err("Unknown event type: {d}", .{raw_kind});
            return null;
        },
    };
    var inputType: InputType = undefined;
    switch (config.PANEL_MODEL) {
        .pro => {
            inputType = if (index <= 0x04) InputType.knob else InputType.slider;
        },
        .mini => {
            inputType = InputType.knob;
        },
    }
    return InputEvent{
        .inputType = inputType,
        .kind = kind,
        .index = index,
        .value = value,
    };
}

// Called when either a knob is rotated or a slider is moved
pub fn inputMoved(event: InputEvent, _: ?*hid_bindings.c.struct_hid_device_) !void {
    if (config.DEBUG) {
        switch (event.inputType) {
            .knob => std.log.info("Knob {d} rotated, value = {d}", .{ event.index, event.value }),
            .slider => std.log.info("Slider {d} moved, value = {d}", .{ event.index, event.value }),
        }
    }
    const sink_id = audio_devices.getSinkIdFromKnob(event.index);
    if (sink_id) |id| {
        try controls.setVolumeForSink(id, event.value);
        // try led.setKnobBrightness(device, sink_id, event.value);
    }
}

// Called when a knob is pushed in
pub fn knobPushed(event: InputEvent, device: ?*hid_bindings.c.struct_hid_device_) !void {
    if (config.DEBUG) {
        std.log.info("Knob {d} pushed", .{event.index});
    }
    const sink_id = audio_devices.getSinkIdFromKnob(event.index);
    if (sink_id) |id| {
        try controls.setDefaultAudioOutput(id);
        try led.sendColorIsolateKnob(device, led.LedColor{ .r = 0, .g = 255, .b = 0 }, led.LedColor{ .r = 255, .g = 0, .b = 0 }, event.index);
    }
}
