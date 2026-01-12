const std = @import("std");
const hid = @import("../setup/hid_bindings.zig");
const protocol = @import("../protocols/protocol.zig");
const panel = @import("../setup/panel.zig");
const pro = @import("../protocols/pro.zig");

const c = hid.c;

pub const LedColor = struct {
    r: u8,
    g: u8,
    b: u8,
};

pub const LedError = error{
    HidWriteFailed,
    HidSendFailed,
    InvalidKnobIndex,
};

pub fn sendColorAll(device: hid.HidDevicePtr, color: LedColor) LedError!void {
    var instructions = switch (panel.PANEL_MODEL) {
        .pro => try pro.getColorAllReport(color),
        .mini => return,
    };
    try protocol.writeReport64(device, &instructions.report, instructions.context);
}

pub fn sendColorKnob(device: hid.HidDevicePtr, color: LedColor, buttonIndex: u8) LedError!void {
    var instructions = switch (panel.PANEL_MODEL) {
        .pro => try pro.getColorOneReport(buttonIndex, color),
        .mini => return,
    };
    try protocol.writeReport64(device, &instructions.report, instructions.context);
}

pub fn sendColorIsolateKnob(device: hid.HidDevicePtr, color: LedColor, restColor: LedColor, buttonIndex: u8) LedError!void {
    var instructions = switch (panel.PANEL_MODEL) {
        .pro => try pro.getColorIsolateOneReport(buttonIndex, color, restColor),
        .mini => return,
    };
    try protocol.writeReport64(device, &instructions.report, instructions.context);
}

pub fn testingReport(device: hid.HidDevicePtr) LedError!void {
    var instructions = try pro.testReport();
    try protocol.writeReport64(device, &instructions.report, instructions.context);
}
